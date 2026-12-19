// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_name_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_restore_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the scenarios of the name of a project renamed by devices that share it.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_project_name_sync_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  /// Build the name service one replica writes through.
  OcptProjectNameService serviceOf(OcptSyncReplica replica) =>
      OcptProjectNameService(logger: const SilentLogger(), deviceId: () async => replica.deviceId);

  /// Rename the project on [replica].
  Future<void> rename(OcptSyncReplica replica, String name) =>
      serviceOf(replica).rename(database: replica.database, name: name).okOrFail;

  /// Get the name [replica] goes by.
  Future<String?> nameOf(OcptSyncReplica replica) =>
      serviceOf(replica).loadName(database: replica.database).maybeValueOrFail;

  /// Settle every replica of [all] on the relay, round after round.
  Future<void> settle(List<OcptSyncReplica> all) async {
    for (var round = 0; round < 4; round++) {
      for (final replica in all) {
        await replica.sync(relay);
      }
    }
  }

  /// Two replicas of a project created as "Movie".
  Future<(OcptSyncReplica, OcptSyncReplica)> shared() async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertProjectInfo();
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);

    return (a, b);
  }

  test('a rename made on one device reaches the other', () async {
    final (a, b) = await shared();
    expect(await nameOf(b), 'Movie');

    await rename(a, 'Les Vagues');
    await settle([a, b]);

    expect(await nameOf(a), 'Les Vagues');
    expect(await nameOf(b), 'Les Vagues');
    expect(await b.conflicts(), isEmpty);
  });

  test('a later rename wins on both devices, with no conflict', () async {
    final (a, b) = await shared();

    await rename(a, 'Les Vagues');
    await settle([a, b]);
    await rename(b, 'Les Marées');
    await settle([a, b]);

    expect(await nameOf(a), 'Les Marées');
    expect(await nameOf(b), 'Les Marées');
    expect(await a.conflicts(), isEmpty);
  });

  test('two renames made apart converge on one name, told in the journal and taken back', () async {
    final (a, b) = await shared();

    await rename(a, 'Les Vagues');
    await rename(b, 'Les Marées');
    await settle([a, b]);

    final kept = await nameOf(a);
    expect(kept, anyOf('Les Vagues', 'Les Marées'));
    expect(await nameOf(b), kept);
    for (final replica in [a, b]) {
      final rows = await replica.database.select(replica.database.ocptProjectNamesTable).get();
      expect(rows.map((row) => row.id), [OcptProjectNameService.rowId()]);
    }
    expect(await a.conflictsOf(OcptSyncConflictKind.fieldOverwritten), isEmpty);
    await expectSameConflicts([a, b]);

    // A short value is the last writer's, and what it overwrote is in the journal, which a
    // table no mode edits still lists, with no mode to go to.
    final entry = (await a.fieldConflicts()).journal.single;
    expect(entry.tableName, 'project_names');
    expect(entry.mode, isNull);

    await a.decide(entry.id, OcptConflictChoice.takeOther);
    await settle([a, b]);

    final other = kept == 'Les Vagues' ? 'Les Marées' : 'Les Vagues';
    expect(await nameOf(a), other);
    expect(await nameOf(b), other);
  });

  test('restoring an older version on one device leaves the name on both', () async {
    final (a, b) = await shared();
    final version = await a.createVersion('v1');

    await rename(a, 'Les Vagues');
    await settle([a, b]);
    expect(await a.restoreVersion(version), OcptProjectRestoreStatus.ok);
    await settle([a, b]);

    expect(await nameOf(a), 'Les Vagues');
    expect(await nameOf(b), 'Les Vagues');
  });
}
