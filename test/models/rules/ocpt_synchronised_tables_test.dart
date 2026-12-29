// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_versions_payload_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_synchronised_tables.dart';

/// Run the tests of the synchronised tables.
void main() {
  late OcptProjectDatabase database;

  setUp(() {
    database = OcptProjectDatabase.memory();
  });

  tearDown(() async {
    await database.close();
  });

  /// Every synchronised table `docs/adr/0010-sync-ready-data-model-prerequisites.md` puts an
  /// `isDeleted` column on — the whole schema on the day this test was written, kept as a literal
  /// list so this test actually pins the rule's *result* rather than merely re-running the same
  /// column check under test.
  const expectedSynchronisedTableNames = {
    'screenplays',
    'screenplay_revisions',
    'sync_conflicts',
    'sync_conflict_decisions',
    'sync_devices',
    'person_erasures',
    'scene_folds',
    'dismissed_alerts',
    'active_shots',
    'takes',
    'recording_devices',
    'recording_inputs',
    'media_cards',
    'on_set_settings',
    'media_loads',
    'take_media',
    'take_scenes',
    'take_tags',
    'on_set_notes',
    'milestones',
    'tasks',
    'task_assignees',
    'scenes',
    'shots',
    'shot_characters',
    'shot_coverages',
    'people',
    'person_positions',
    'person_skills',
    'person_unavailabilities',
    'roles',
    'role_episodes',
    'locations',
    'location_availabilities',
    'sets',
    'scene_sets',
    'elements',
    'scene_elements',
    'role_elements',
    'role_candidates',
    'assets',
    'breakdown_tags',
    'scene_breakdowns',
    'shooting_days',
    'shooting_slots',
    'shooting_slot_crew',
    'shooting_slot_cast',
    'shooting_day_blocks',
    'shooting_slot_guests',
    'shooting_block_candidates',
    'shooting_day_events',
    'project_dictionary_words',
    'project_names',
    'budget_postes',
    'budget_lines',
    'budget_entries',
    'budget_commitments',
    'budget_mileage_rates',
    'budget_resources',
    'budget_revenues',
    'budget_shares',
    'budget_allowances',
    'storyboard_panels',
    'storyboard_annotations',
    'floor_plan_sets',
    'floor_plan_symbols',
    'floor_plan_arrows',
  };

  test('equals the whole schema minus every local table', () {
    final names = ocptSynchronisedTables(database).map((table) => table.actualTableName).toSet();

    expect(names, expectedSynchronisedTableNames);
  });

  test('includes scenes, synchronised for its identity columns', () {
    final names = ocptSynchronisedTables(database).map((table) => table.actualTableName).toSet();

    expect(names, contains('scenes'));
  });

  test('excludes every local, never-synchronised table', () {
    final names = ocptSynchronisedTables(database).map((table) => table.actualTableName).toSet();
    const localTableNames = {
      'project_info',
      'row_field_versions',
      'project_versions',
      'local_erasures',
      'sync_relay_cursors',
      'sync_pairings',
      'sync_parked_changesets',
      'screenplay_sync_heads',
      'screenplay_snapshots',
      'sync_device_knowledge',
      'sync_quiet_ticks',
      'fold_typists',
      'asset_blob_transfers',
    };

    expect(names.intersection(localTableNames), isEmpty);
  });

  test('is carried, stamps included, by every version payload but the history tables', () {
    // `screenplay_revisions` and `sync_conflicts` record the history of the merges, and
    // `sync_devices` who each device is, rather than what the user edits: a restore that tombstoned
    // them would remove what the other replicas merge against. The screenplay snapshots are local
    // and were never in a version. `active_shots` is the living state of the shoot and
    // `project_names` the name a person gave the project: a restore must move neither the screen
    // of the crew nor the name of the project for the whole team.
    final expected = {...ocptSynchronisedTables(database).map((table) => table.actualTableName)}
      ..removeAll({
        'screenplay_revisions',
        'sync_conflicts',
        'sync_conflict_decisions',
        'sync_devices',
        'person_erasures',
        'scene_folds',
        'dismissed_alerts',
        'active_shots',
        'project_names',
      });

    expect(OcptProjectVersionsPayloadOps.payloadTableNames.toSet(), expected);
    expect(
      OcptProjectVersionsPayloadOps.payloadTableNames.length,
      OcptProjectVersionsPayloadOps.payloadTableNames.toSet().length,
    );
  });

  group('local columns', () {
    test('name a column of a synchronised table, spelt as the SQL column', () {
      final tables = {
        for (final table in ocptSynchronisedTables(database)) table.actualTableName: table,
      };

      expect(ocptSynchronisedLocalColumns.keys, everyElement(isIn(tables.keys)));
      for (final MapEntry(key: tableName, value: columns) in ocptSynchronisedLocalColumns.entries) {
        final sqlNames = tables[tableName]!.$columns.map((column) => column.name).toSet();

        expect(columns.keys, everyElement(isIn(sqlNames)), reason: tableName);
      }
    });

    test('are the range of a scene, the text of a screenplay and the state of a conflict', () {
      expect(ocptSynchronisedLocalColumns, {
        'scenes': {'char_start': 0, 'char_end': 0},
        'screenplays': {'fountain_text': ''},
      });
      expect(ocptIsLocalColumn('screenplays', 'fountainText'), isTrue);
      expect(ocptIsLocalColumn('screenplays', 'title'), isFalse);
      expect(ocptIsLocalColumn('scenes', 'charStart'), isTrue);
      expect(ocptIsLocalColumn('scenes', 'charEnd'), isTrue);
      expect(ocptIsLocalColumn('scenes', 'heading'), isFalse);
      expect(ocptIsLocalColumn('shots', 'charStart'), isFalse);
    });

    test('are never stamped by a write', () async {
      await database
          .into(database.ocptScreenplaysTable)
          .insert(
            OcptScreenplaysTableCompanion.insert(
              id: 'screenplay-1',
              title: 'Draft',
              updatedAt: DateTime.utc(2026),
            ),
          );
      final stamps = await OcptRowStampService.seed(database: database, deviceId: 'device-1');
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptScenesTable,
        rowId: 'scene-1',
        current: null,
        next: const OcptSceneRow(
          id: 'scene-1',
          screenplayId: 'screenplay-1',
          position: 0,
          heading: 'INT. HOUSE - DAY',
          charStart: 0,
          charEnd: 12,
          isDeleted: false,
        ),
        stamps: stamps,
      );
      await stamps.flush(database);

      final stamped = (await database.select(database.ocptRowFieldVersionsTable).get())
          .where((row) => row.targetTableName == 'scenes')
          .map((row) => row.columnName);

      expect(
        stamped,
        unorderedEquals(['id', 'screenplayId', 'position', 'heading', 'sceneNumber', 'isDeleted']),
      );
    });
  });
}
