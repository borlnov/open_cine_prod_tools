// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_role_id.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// A text that introduces one character.
const _text = 'INT. HOUSE - DAY\n\nANNE\nHello.\n';

/// Run the scenarios of the roles two replicas derive from the same screenplay text.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_role_convergence_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  Future<void> settle(List<OcptSyncReplica> all) async {
    for (var round = 0; round < 4; round++) {
      for (final replica in all) {
        await replica.sync(relay);
      }
    }
  }

  Future<List<OcptSyncReplica>> shared() async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.sync(relay);
    final copy = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(copy);
    await copy.sync(relay);

    return [a, copy];
  }

  Future<List<OcptRoleRow>> liveRoles(OcptSyncReplica replica) =>
      (replica.database.select(replica.database.ocptRolesTable)
            ..where((table) => table.isDeleted.equals(false))
            ..orderBy([(table) => OrderingTerm.asc(table.id)]))
          .get();

  Future<List<OcptRoleEpisodeRow>> liveLinks(OcptSyncReplica replica) =>
      (replica.database.select(replica.database.ocptRoleEpisodesTable)
            ..where((table) => table.isDeleted.equals(false))
            ..orderBy([(table) => OrderingTerm.asc(table.id)]))
          .get();

  test('a character both replicas wrote is one role with one link', () async {
    final all = await shared();
    await all[0].save(_text);
    await all[1].save(_text);
    await settle(all);

    for (final replica in all) {
      final roles = await liveRoles(replica);
      expect([for (final role in roles) role.name], ['ANNE']);
      expect(roles.single.id, ocptDeterministicScreenplayRoleId('ANNE'));
      expect(await liveLinks(replica), hasLength(1));
    }
    expect(await all[0].conflicts(), isEmpty);
    expect(await all[1].conflicts(), isEmpty);
  });

  test('a live role of that name under another id is matched, nothing is minted', () async {
    final all = await shared();
    await all[0].insertRow(
      all[0].database.ocptRolesTable,
      'old-random-id',
      OcptRolesTableCompanion.insert(
        id: 'old-random-id',
        name: 'ANNE',
        kind: OcptRoleKind.speaking,
        isFromScreenplay: const Value(true),
      ),
    );
    await all[0].save(_text);

    expect([for (final role in await liveRoles(all[0])) role.id], ['old-random-id']);
    expect(await liveLinks(all[0]), hasLength(1));
  });

  test(
    'a deleted role is not resurrected: its cue coming back gets the next deterministic id',
    () async {
      final all = await shared();
      await all[0].save(_text);
      final id = ocptDeterministicScreenplayRoleId('ANNE');
      await all[0].save('INT. HOUSE - DAY\n\nAction.\n');
      await all[0].deleteRow('roles', id);
      await all[0].save(_text);

      final roles = await liveRoles(all[0]);
      expect(
        [for (final role in roles) role.id],
        [ocptDeterministicScreenplayRoleId('ANNE', generation: 1)],
      );
      expect(await all[0].read('roles', id, 'is_deleted'), 1);
      expect(await liveLinks(all[0]), hasLength(1));
    },
  );

  test('an id taken by a renamed role passes the cue to the next deterministic id', () async {
    final all = await shared();
    await all[0].insertRow(
      all[0].database.ocptRolesTable,
      ocptDeterministicScreenplayRoleId('ANNE'),
      OcptRolesTableCompanion.insert(
        id: ocptDeterministicScreenplayRoleId('ANNE'),
        name: 'ZOE',
        kind: OcptRoleKind.silent,
        isFromScreenplay: const Value(true),
      ),
    );
    await all[0].save(_text);

    final roles = await liveRoles(all[0]);
    expect({for (final role in roles) role.name}, {'ANNE', 'ZOE'});
    expect(
      roles.where((role) => role.name == 'ANNE').single.id,
      ocptDeterministicScreenplayRoleId('ANNE', generation: 1),
    );
  });

  test('a character removed and added back keeps its one role and its casting', () async {
    final all = await shared();
    await all[0].save(_text);
    final id = ocptDeterministicScreenplayRoleId('ANNE');
    await all[0].setColumns('roles', id, {'casting_notes': 'Julie'});
    await all[0].save('INT. HOUSE - DAY\n\nAction.\n');
    await all[0].save(_text);

    final roles = await liveRoles(all[0]);
    expect([for (final role in roles) role.id], [id]);
    expect(roles.single.castingNotes, 'Julie');
    expect(roles.single.orphanedName, isNull);
    expect(await liveLinks(all[0]), hasLength(1));
  });

  test('a hand-made role of that name is left alone and the cue gets its own', () async {
    final all = await shared();
    await all[0].insertRow(
      all[0].database.ocptRolesTable,
      'hand',
      OcptRolesTableCompanion.insert(id: 'hand', name: 'ANNE', kind: OcptRoleKind.silent),
    );
    await all[0].save(_text);

    final roles = await liveRoles(all[0]);
    expect(
      {for (final role in roles) role.id},
      {'hand', ocptDeterministicScreenplayRoleId('ANNE')},
    );
  });

  test('two links of one pair, from an older build, are read once and dropped together', () async {
    final all = await shared();
    await all[0].save(_text);
    final roleId = ocptDeterministicScreenplayRoleId('ANNE');
    await all[0].insertRow(
      all[0].database.ocptRoleEpisodesTable,
      'twin-link',
      OcptRoleEpisodesTableCompanion.insert(
        id: 'twin-link',
        roleId: roleId,
        screenplayId: ocptSyncReplicaScreenplayId,
      ),
    );
    await all[0].save('INT. HOUSE - DAY\n\nAction.\n');

    expect(await liveLinks(all[0]), isEmpty);
    await all[0].save(_text);
    expect(await liveLinks(all[0]), hasLength(1));
  });
}
