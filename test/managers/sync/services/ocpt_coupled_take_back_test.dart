// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the tests of taking back a value whose columns are coupled with others.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_coupled_take_back_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  Future<(OcptSyncReplica, OcptSyncReplica)> sharedPosition() async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertPerson('person-1');
    await a.insertRow(
      a.database.ocptPersonPositionsTable,
      'pp-1',
      OcptPersonPositionsTableCompanion.insert(
        id: 'pp-1',
        personId: 'person-1',
        positionId: const Value('director'),
      ),
    );
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);

    return (a, b);
  }

  Future<void> settle(OcptSyncReplica a, OcptSyncReplica b) async {
    for (var round = 0; round < 3; round++) {
      await a.sync(relay);
      await b.sync(relay);
    }
  }

  test('only the columns of the same overwrite are taken back with a value', () async {
    final (a, b) = await sharedPosition();
    await a.setColumns('person_positions', 'pp-1', {'position_id': 'gaffer', 'custom_label': 'AX'});
    await b.setColumns('person_positions', 'pp-1', {'position_id': 'dop', 'custom_label': 'BX'});
    await settle(a, b);
    // Much later, the label alone is overwritten again.
    await a.setColumns('person_positions', 'pp-1', {'custom_label': 'A later'});
    await b.setColumns('person_positions', 'pp-1', {'custom_label': 'B later'});
    await settle(a, b);

    final journal = (await a.fieldConflicts()).journal;
    final entry = journal.firstWhere((entry) => entry.columnName == 'positionId');
    final labels = journal.where((entry) => entry.columnName == 'customLabel').toList();
    expect(labels.length, greaterThanOrEqualTo(2), reason: 'two overwrites of the label');

    final before = await a.read('person_positions', 'pp-1', 'custom_label');
    final outcome = await a.decide(entry.id, OcptConflictChoice.takeOther);

    expect(outcome, OcptConflictResolveOutcome.resolved);
    expect(await a.read('person_positions', 'pp-1', 'position_id'), entry.loserValue);
    final sameOverwrite = [
      for (final label in labels)
        if (label.loserVersion == entry.loserVersion && label.loserDeviceId == entry.loserDeviceId)
          label,
    ];
    expect(sameOverwrite, hasLength(1));
    expect(
      await a.read('person_positions', 'pp-1', 'custom_label'),
      sameOverwrite.single.loserValue,
    );
    expect(before, isNot(sameOverwrite.single.loserValue));
  });
}
