// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_conflict_cards.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the tests of the decisions about a card that holds several rows.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_card_restore_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  /// Two replicas holding the same shot.
  Future<(OcptSyncReplica, OcptSyncReplica)> shared() async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertShot('shot-1');
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);

    return (a, b);
  }

  /// A deleted a shot that B edited twice without knowing it, so A's card has two rows.
  Future<(OcptSyncReplica, OcptSyncReplica)> twoEditsAgainstADelete() async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertShot('shot-1');
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);
    await a.deleteRow('shots', 'shot-1');
    await a.sync(relay);
    for (final text in ['first edit of B', 'second edit of B']) {
      await b.setColumns('shots', 'shot-1', {'framing': text});
      final pushed = await b.changesetService.pushLocalEdits(
        database: b.database,
        storage: relay,
        relayId: 'relay-1',
        deviceId: b.deviceId,
      );
      expect(pushed.status.isSuccess, isTrue);
    }
    await a.sync(relay);

    return (a, b);
  }

  test('restoring a card of several rows leaves the newest edit in place', () async {
    final (a, _) = await twoEditsAgainstADelete();
    final fields = await a.fieldConflicts();
    final cards = ocptFieldConflictCards(fields.conflicts);
    expect(cards.where((card) => card.kind == OcptSyncConflictKind.editVersusDelete), hasLength(1));
    final card = cards.single;

    final outcome = await a.conflictService
        .resolveFieldCard(database: a.database, card: card, choice: OcptConflictChoice.restore)
        .valueOrFail;

    expect(outcome, OcptConflictResolveOutcome.resolved);
    expect(await a.read('shots', 'shot-1', 'is_deleted'), 0);
    expect(await a.read('shots', 'shot-1', 'framing'), 'second edit of B');
    final after = ocptFieldConflictCards((await a.fieldConflicts()).conflicts);
    expect(after.where((c) => c.isOpen), isEmpty);
  });

  /// Two replicas holding a person with a position.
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

  test('taking back a journal value takes back the columns coupled with it', () async {
    final (a, b) = await sharedPosition();
    await a.setColumns('person_positions', 'pp-1', {'position_id': 'gaffer', 'custom_label': 'AX'});
    await b.setColumns('person_positions', 'pp-1', {'position_id': 'dop', 'custom_label': 'BX'});
    for (var round = 0; round < 3; round++) {
      await a.sync(relay);
      await b.sync(relay);
    }
    final journal = (await a.fieldConflicts()).journal;
    expect(journal.map((entry) => entry.columnName), containsAll(['positionId', 'customLabel']));
    final entry = journal.firstWhere((entry) => entry.columnName == 'positionId');
    final other = journal.firstWhere((entry) => entry.columnName == 'customLabel');

    final outcome = await a.decide(entry.id, OcptConflictChoice.takeOther);

    expect(outcome, OcptConflictResolveOutcome.resolved);
    expect(await a.read('person_positions', 'pp-1', 'position_id'), entry.loserValue);
    expect(await a.read('person_positions', 'pp-1', 'custom_label'), other.loserValue);
  });

  test('taking back a value of a deleted row writes nothing and says so', () async {
    final (a, b) = await shared();
    await a.setColumns('shots', 'shot-1', {'shot_size': 'WS'});
    await b.setColumns('shots', 'shot-1', {'shot_size': 'CU'});
    for (var round = 0; round < 3; round++) {
      await a.sync(relay);
      await b.sync(relay);
    }
    final entry = (await a.fieldConflicts()).journal.single;
    await a.setColumns('shots', 'shot-1', {'is_deleted': 1});
    final before = await a.read('shots', 'shot-1', 'shot_size');

    final outcome = await a.decide(entry.id, OcptConflictChoice.takeOther);

    expect(outcome, OcptConflictResolveOutcome.rowDeleted);
    expect(await a.read('shots', 'shot-1', 'shot_size'), before);
  });

  /// Two replicas that wrote the framing of a shot apart, settled.
  Future<(OcptSyncReplica, OcptSyncReplica)> sharedLongTextConflict() async {
    final (a, b) = await shared();
    await a.setColumns('shots', 'shot-1', {'framing': 'wide from A, long enough'});
    await b.setColumns('shots', 'shot-1', {'framing': 'close from B, long enough'});
    for (var round = 0; round < 3; round++) {
      await a.sync(relay);
      await b.sync(relay);
    }

    return (a, b);
  }

  test('a decision made on a card shown before the value moved is refused as changed', () async {
    final (a, _) = await sharedLongTextConflict();
    final card = ocptFieldConflictCards((await a.fieldConflicts()).conflicts).single;
    await a.setColumns('shots', 'shot-1', {'framing': 'typed later on A'});

    final outcome = await a.conflictService
        .resolveFieldCard(database: a.database, card: card, choice: OcptConflictChoice.keep)
        .valueOrFail;

    expect(outcome, OcptConflictResolveOutcome.changed);
    expect(await a.read('shots', 'shot-1', 'framing'), 'typed later on A');
    expect((await a.fieldConflicts()).conflicts.single.isOpen, isTrue);
  });

  test('the kept version is credited to whoever wrote the value in place', () async {
    final (a, _) = await sharedLongTextConflict();
    final before = ocptFieldConflictCards((await a.fieldConflicts()).conflicts).single;
    await a.setColumns('shots', 'shot-1', {'framing': 'typed later on A'});

    final after = ocptFieldConflictCards((await a.fieldConflicts()).conflicts).single;

    expect(after.kept.deviceId, a.deviceId);
    expect(before.kept.deviceId, isNotEmpty);
  });
}
