// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// The heading of the scene the replicas write.
const _house = 'INT. HOUSE - DAY';

/// Run the scenarios of what an ordinary save of the text writes, which is never work.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_derived_work_');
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

  test('a cue naming a role deleted elsewhere raises no card on the role', () async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.save('$_house\n\nFirst.\n');
    await a.insertRow(
      a.database.ocptRolesTable,
      'role-anne',
      OcptRolesTableCompanion.insert(
        id: 'role-anne',
        name: 'ANNE',
        kind: OcptRoleKind.speaking,
        isFromScreenplay: const Value(true),
      ),
    );
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);

    // A deletes the role while B writes a cue that names it: the link the save derives sits inside
    // a deleted role, which the text's own matter tells and no card.
    await a.deleteRow('roles', 'role-anne');
    await b.save('$_house\n\nFirst.\n\nANNE\nHello.\n');
    await settle([a, b]);

    for (final replica in [a, b]) {
      expect(
        await replica.conflictsOf(OcptSyncConflictKind.editVersusDelete),
        isEmpty,
        reason: replica.deviceId,
      );
    }
  });

  test('a link a person writes under a deleted owner still raises its card', () async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertRow(
      a.database.ocptElementsTable,
      'el-1',
      OcptElementsTableCompanion.insert(
        id: 'el-1',
        category: OcptElementCategory.prop,
        name: 'Door',
        sourceKind: OcptElementSourceKind.owned,
      ),
    );
    await a.insertRow(
      a.database.ocptRolesTable,
      'role-1',
      OcptRolesTableCompanion.insert(id: 'role-1', name: 'ANNE', kind: OcptRoleKind.speaking),
    );
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);

    await a.deleteRow('roles', 'role-1');
    await b.insertRow(
      b.database.ocptRoleElementsTable,
      'link-1',
      OcptRoleElementsTableCompanion.insert(id: 'link-1', roleId: 'role-1', elementId: 'el-1'),
    );
    await settle([a, b]);

    expect(await a.conflictsOf(OcptSyncConflictKind.editVersusDelete), hasLength(1));
  });
}
