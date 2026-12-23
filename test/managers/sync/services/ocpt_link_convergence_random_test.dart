// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_role_link_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_scene_link_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_locations_set_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_convocations_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_link_id.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// How many seeds the randomised test runs: the repository keeps a few, a hunt for a rare
/// divergence passes a larger number as the environment variable `OCPT_SEEDS=200`.
final _seedCount = int.tryParse(Platform.environment['OCPT_SEEDS'] ?? '') ?? 8;

/// The texts the replicas save: the same headings and cues, written differently.
const _texts = [
  'INT. HOUSE - DAY\n\nANNE\nHello.\n\nINT. GARDEN - DAY\n\nBOB\nHi.\n',
  'INT. HOUSE - DAY\n\nAction one.\n\nINT. GARDEN - DAY\n\nANNE\nBye.\n',
  'INT. HOUSE - DAY\n\nANNE\nHello again.\n',
  'INT. HOUSE - DAY\n\nAction two.\n\nINT. GARDEN - DAY\n\nAction.\n\n'
      'EXT. STREET - NIGHT\n\nBOB\nGo.\n',
];

/// Run the randomised convergence test of link rows, derived roles, scene folds and work inside
/// deleted rows: replicas make random edits in random order, then settle. Besides the values, it
/// checks that no text anybody wrote is lost: each is in place, in a conflict or in a decision.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  Future<String> dumpOf(OcptSyncReplica replica, {bool withConflicts = true}) async {
    final lines = <String>[];
    final tables = [
      for (final row
          in await replica.database
              .customSelect(
                "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' "
                "AND name NOT IN ('row_field_versions', 'sync_device_knowledge', "
                "'sync_quiet_ticks', 'fold_typists', 'screenplay_snapshots', "
                "'screenplay_text_checkpoints', "
                "'screenplay_sync_heads', "
                "'sync_parked_changesets', 'sync_relay_cursors', 'project_versions', "
                "'local_erasures', 'sync_pairings', 'asset_blob_transfers') ORDER BY name",
              )
              .get())
        row.read<String>('name'),
    ];
    for (final table in tables) {
      if (!withConflicts && table.startsWith('sync_conflict')) {
        continue;
      }
      final rows = await replica.database.customSelect('SELECT * FROM "$table"').get();
      // The geometry of a scene in the text is local to each replica.
      final texts = [
        for (final row in rows)
          '$table ${row.data}'.replaceAll(RegExp(r'char_(start|end): \d+'), 'char: local'),
      ]..sort();
      lines.addAll(texts);
    }

    return lines.join('\n');
  }

  for (final seed in List.generate(_seedCount, (i) => i + 1)) {
    test('links, roles, folds and work in deleted rows (seed $seed): converge, quiet, and lose '
        'no text', () async {
      final random = Random(seed);
      final tempDir = await createRelayDirectory('ocpt_link_random_');
      final relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/r')..createSync());
      final a = await OcptSyncReplica.first('device-a');
      final all = [a];
      addTearDown(() async {
        for (final replica in all) {
          await replica.close();
        }
        await tempDir.delete(recursive: true);
      });

      for (final id in ['person-1', 'person-2']) {
        await a.insertPerson(id);
      }
      await a.insertLocation('loc-1');
      for (final id in ['set-1', 'set-2']) {
        await a.insertRow(
          a.database.ocptSetsTable,
          id,
          OcptSetsTableCompanion.insert(id: id, locationId: 'loc-1', name: id),
        );
      }
      for (final id in ['el-1', 'el-2']) {
        await a.insertRow(
          a.database.ocptElementsTable,
          id,
          OcptElementsTableCompanion.insert(
            id: id,
            category: OcptElementCategory.prop,
            name: id,
            sourceKind: OcptElementSourceKind.owned,
          ),
        );
      }
      for (final id in ['role-1', 'role-2']) {
        await a.insertRow(
          a.database.ocptRolesTable,
          id,
          OcptRolesTableCompanion.insert(id: id, name: id, kind: OcptRoleKind.silent),
        );
      }
      await a.insertDay('day-1');
      await a.insertSlot('slot-1', 'day-1');
      await a.save(_texts[0]);
      await a.sync(relay);
      for (final id in ['device-b', 'device-c']) {
        final copy = await a.copyTo(id, File('${tempDir.path}/$id.ocpt'));
        all.add(copy);
        await copy.sync(relay);
      }

      final tokens = <String>[];
      final visibleTokens = <String>[];
      var counter = 0;

      Future<bool> hasPair(OcptSyncReplica replica, String table, String one, String two) async {
        final columns = switch (table) {
          'scene_elements' => ('scene_id', 'element_id'),
          'scene_sets' => ('scene_id', 'set_id'),
          'role_elements' => ('role_id', 'element_id'),
          _ => ('slot_id', 'role_id'),
        };

        return (await replica.database
                .customSelect(
                  'SELECT 1 FROM $table WHERE ${columns.$1} = ? AND ${columns.$2} = ?',
                  variables: [Variable<String>(one), Variable<String>(two)],
                )
                .get())
            .isNotEmpty;
      }

      Future<void> sync(OcptSyncReplica replica) => replica.sync(relay);

      for (var step = 0; step < 60; step++) {
        final replica = all[random.nextInt(all.length)];
        Future<String> deviceId() async => replica.deviceId;
        switch (random.nextInt(15)) {
          case 0 || 1:
            final scenes = (await replica.liveSceneIds()).values.toList();
            if (scenes.isNotEmpty) {
              final scene = scenes[random.nextInt(scenes.length)];
              final element = 'el-${1 + random.nextInt(2)}';
              if (!await hasPair(replica, 'scene_elements', scene, element)) {
                final token = 'se-note-${counter++}';
                tokens.add(token);
                await OcptElementsSceneLinkOps.addSceneElement(
                  deviceId: deviceId,
                  database: replica.database,
                  sceneId: scene,
                  elementId: element,
                  notes: token,
                );
              }
            }
          case 2:
            final scenes = (await replica.liveSceneIds()).values.toList();
            if (scenes.isNotEmpty) {
              await OcptLocationsSetOps.assignSceneToSet(
                deviceId: deviceId,
                database: replica.database,
                sceneId: scenes[random.nextInt(scenes.length)],
                setId: 'set-${1 + random.nextInt(2)}',
              );
            }
          case 3:
            final role = 'role-${1 + random.nextInt(2)}';
            final element = 'el-${1 + random.nextInt(2)}';
            if (!await hasPair(replica, 'role_elements', role, element)) {
              final token = 're-note-${counter++}';
              tokens.add(token);
              await OcptElementsRoleLinkOps.addRoleElement(
                deviceId: deviceId,
                database: replica.database,
                roleId: role,
                elementId: element,
                notes: token,
              );
            }
          case 4:
            final role = 'role-${1 + random.nextInt(2)}';
            if (!await hasPair(replica, 'shooting_slot_cast', 'slot-1', role)) {
              final token = 'cast-note-${counter++}';
              tokens.add(token);
              await OcptScheduleConvocationsOps.addSlotCastRole(
                deviceId: deviceId,
                database: replica.database,
                slotId: 'slot-1',
                roleId: role,
                notes: token,
              );
            }
          case 5:
            await replica.save(_texts[random.nextInt(_texts.length)]);
          case 6:
            final scenes = (await replica.liveSceneIds()).values.toList();
            if (scenes.isNotEmpty) {
              final id = 'shot-${counter++}';
              await replica.insertRow(
                replica.database.ocptShotsTable,
                id,
                OcptShotsTableCompanion.insert(
                  id: id,
                  screenplayId: ocptSyncReplicaScreenplayId,
                  position: 0,
                  sceneId: Value(scenes[random.nextInt(scenes.length)]),
                ),
              );
            }
          case 7:
            final person = 'person-${1 + random.nextInt(2)}';
            if (await replica.read('people', person, 'is_deleted') == 0) {
              final token = 'pos-label-${counter++}';
              tokens.add(token);
              final id = 'pos-${counter++}';
              await replica.insertRow(
                replica.database.ocptPersonPositionsTable,
                id,
                OcptPersonPositionsTableCompanion.insert(
                  id: id,
                  personId: person,
                  customLabel: Value(token),
                ),
              );
            }
          case 8:
            final owner = [
              ('people', 'person-1'),
              ('people', 'person-2'),
              ('locations', 'loc-1'),
            ][random.nextInt(3)];
            if (random.nextInt(3) == 0 &&
                await replica.read(owner.$1, owner.$2, 'is_deleted') == 0) {
              await replica.deleteRow(owner.$1, owner.$2);
            }
          case 9:
            final cards = [
              for (final row in await replica.conflicts())
                if (!row.isDeleted && row.kind == OcptSyncConflictKind.editVersusDelete) row,
            ];
            if (cards.isNotEmpty) {
              await replica.decide(
                cards[random.nextInt(cards.length)].id,
                random.nextBool() ? OcptConflictChoice.restore : OcptConflictChoice.leaveDeleted,
              );
            }
          case 10 || 11:
            // A note on the breakdown of a scene, written only where there is none yet: what is
            // typed there is never replaced on purpose, so it has to stay visible whatever folds
            // of scenes happen meanwhile.
            final scenes = (await replica.liveSceneIds()).values.toList();
            if (scenes.isNotEmpty) {
              final scene = scenes[random.nextInt(scenes.length)];
              final existing = await replica.database
                  .customSelect(
                    'SELECT id, notes FROM scene_breakdowns WHERE scene_id = ? AND is_deleted = 0',
                    variables: [Variable<String>(scene)],
                  )
                  .get();
              final token = 'bd-note-${counter++}';
              if (existing.isEmpty) {
                final id = ocptDeterministicLinkId(
                  tableName: 'scene_breakdowns',
                  parentIds: [scene],
                );
                final held = await replica.database
                    .customSelect(
                      'SELECT 1 FROM scene_breakdowns WHERE id = ?',
                      variables: [Variable<String>(id)],
                    )
                    .get();
                if (held.isEmpty) {
                  visibleTokens.add(token);
                  await replica.insertRow(
                    replica.database.ocptSceneBreakdownsTable,
                    id,
                    OcptSceneBreakdownsTableCompanion.insert(
                      id: id,
                      sceneId: scene,
                      notes: Value(token),
                    ),
                  );
                }
              } else if (existing.first.read<String>('notes').isEmpty) {
                visibleTokens.add(token);
                await replica.setColumns('scene_breakdowns', existing.first.read<String>('id'), {
                  'notes': token,
                });
              }
            }
          default:
            await sync(replica);
        }
      }

      for (var round = 0; round < 8; round++) {
        for (final replica in all) {
          await replica.sync(relay);
        }
      }
      final count = await relayChangesetCount(relay);
      for (final replica in all) {
        await replica.sync(relay);
      }

      final first = await dumpOf(all.first);
      for (final replica in all.skip(1)) {
        expect(await dumpOf(replica), first, reason: replica.deviceId);
      }
      expect(await relayChangesetCount(relay), count, reason: 'no further changeset once settled');

      for (final replica in all) {
        final dump = await dumpOf(replica);
        for (final token in tokens) {
          expect(dump, contains(token), reason: '${replica.deviceId} lost the text $token');
        }

        // What was typed on a breakdown stays visible: in a live row, or told in a conflict.
        final visible = [
          for (final row
              in await replica.database
                  .customSelect('SELECT notes FROM scene_breakdowns WHERE is_deleted = 0')
                  .get())
            row.read<String>('notes'),
          for (final row in await replica.conflicts()) '${row.winnerText} ${row.loserText}',
        ].join('\n');
        for (final token in visibleTokens) {
          expect(visible, contains(token), reason: '${replica.deviceId} hid the note $token');
        }

        // One live row per pair, for the links this build creates.
        for (final (table, columns) in const [
          ('scene_elements', 'scene_id, element_id'),
          ('scene_sets', 'scene_id, set_id'),
          ('role_elements', 'role_id, element_id'),
          ('shooting_slot_cast', 'slot_id, role_id'),
          ('role_episodes', 'role_id, screenplay_id'),
        ]) {
          final doubled = await replica.database
              .customSelect(
                'SELECT COUNT(*) AS n FROM $table WHERE is_deleted = 0 '
                'GROUP BY $columns HAVING n > 1',
              )
              .get();
          expect(
            doubled,
            isEmpty,
            reason: '${replica.deviceId}: two live rows of one pair in $table',
          );
        }

        // A role of the text is one per name.
        final doubledRoles = await replica.database
            .customSelect(
              'SELECT COUNT(*) AS n FROM roles WHERE is_deleted = 0 AND is_from_screenplay = 1 '
              'GROUP BY name HAVING n > 1',
            )
            .get();
        expect(doubledRoles, isEmpty, reason: '${replica.deviceId}: a character made two roles');

        // No live shot hangs from a scene that was folded away.
        final lost = await replica.database
            .customSelect(
              'SELECT s.id FROM shots s JOIN scenes c ON c.id = s.scene_id '
              'WHERE s.is_deleted = 0 AND c.is_deleted = 1',
            )
            .get();
        expect(lost, isEmpty, reason: '${replica.deviceId}: a shot under a scene that is gone');
      }
    });
  }
}
