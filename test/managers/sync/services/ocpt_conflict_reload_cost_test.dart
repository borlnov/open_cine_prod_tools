// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_sync_replica_test_doubles.dart';

/// The number of entries of the journal of the project the read is timed on.
const _journalCount = 1000;

/// The number of open conflicts of the project the read is timed on.
const _openCount = 50;

/// Fill the project of [replica] with [_journalCount] entries of the journal, spread over shots,
/// and [_openCount] open conflicts about the notes of other shots.
Future<void> _fill(OcptSyncReplica replica) async {
  final database = replica.database;
  await database.batch((batch) {
    for (var index = 0; index < 600; index++) {
      batch.insert(
        database.ocptShotsTable,
        OcptShotsTableCompanion.insert(
          id: 'shot-$index',
          screenplayId: ocptSyncReplicaScreenplayId,
          position: index,
        ),
      );
    }
    for (var index = 0; index < _journalCount; index++) {
      batch.insert(
        database.ocptSyncConflictsTable,
        OcptSyncConflictsTableCompanion.insert(
          id: 'journal-$index',
          kind: OcptSyncConflictKind.fieldJournal,
          targetTableName: 'shots',
          rowId: 'shot-${index % 500}',
          columnName: const Value('shotSize'),
          winnerText: Value(ocptEncodeFieldValue('WS $index')),
          loserText: Value(ocptEncodeFieldValue('CU $index')),
          winnerDeviceId: const Value('device-b'),
          loserDeviceId: const Value('device-a'),
          detectedAt: DateTime.now().subtract(Duration(minutes: index % 600)),
        ),
      );
    }
    for (var index = 0; index < _openCount; index++) {
      batch.insert(
        database.ocptSyncConflictsTable,
        OcptSyncConflictsTableCompanion.insert(
          id: 'open-$index',
          kind: OcptSyncConflictKind.fieldOverwritten,
          targetTableName: 'shots',
          rowId: 'shot-${500 + index}',
          columnName: const Value('notes'),
          winnerText: Value(ocptEncodeFieldValue('Notes of B $index')),
          loserText: Value(ocptEncodeFieldValue('Notes of A $index')),
          winnerDeviceId: const Value('device-b'),
          loserDeviceId: const Value('device-a'),
          detectedAt: DateTime.now(),
        ),
      );
    }
  });
}

/// Run the read the conflicts bloc makes, as it makes it, and answer how long it took.
Future<Duration> _timedRead(OcptSyncReplica replica, {required bool withJournalPlaces}) async {
  final stopwatch = Stopwatch()..start();
  final fields = await replica.conflictService.loadFieldConflicts(fileDatabase: replica.database);
  final context = await replica.conflictService.loadFieldContext(
    fileDatabase: replica.database,
    conflicts: OcptFieldConflicts(
      conflicts: fields.value!.conflicts,
      journal: withJournalPlaces ? fields.value!.journal : const [],
    ),
  );
  stopwatch.stop();
  expect(context.isError, isFalse);

  return stopwatch.elapsed;
}

/// Answer how long the comparison that decides whether a read is worth making took.
Future<Duration> _timedFingerprint(OcptSyncReplica replica) async {
  final stopwatch = Stopwatch()..start();
  final fingerprint = await replica.conflictService.loadFingerprint(fileDatabase: replica.database);
  stopwatch.stop();
  expect(fingerprint.isError, isFalse);

  return stopwatch.elapsed;
}

/// Run the tests of what reading the conflicts costs.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late OcptSyncReplica replica;

  setUp(() async {
    replica = await OcptSyncReplica.first('device-a');
    await _fill(replica);
  });

  tearDown(() => replica.close());

  test('a read of 1000 journal entries and 50 open cards', () async {
    for (final withJournalPlaces in [true, false]) {
      await _timedRead(replica, withJournalPlaces: withJournalPlaces);
      final times = [
        for (var run = 0; run < 5; run++)
          await _timedRead(replica, withJournalPlaces: withJournalPlaces),
      ];
      final average = times.fold<int>(0, (sum, time) => sum + time.inMilliseconds) ~/ times.length;
      // The measure is what the test is for: it is read from the output of the run.
      // ignore: avoid_print
      print('RELOAD_MS journalPlaces=$withJournalPlaces average=$average');

      expect(average, lessThan(5000));
    }
  });

  test('the comparison deciding whether to read costs a few queries', () async {
    await _timedFingerprint(replica);
    final times = [for (var run = 0; run < 5; run++) await _timedFingerprint(replica)];
    final average = times.fold<int>(0, (sum, time) => sum + time.inMilliseconds) ~/ times.length;
    // The measure is what the test is for: it is read from the output of the run.
    // ignore: avoid_print
    print('RELOAD_MS fingerprint average=$average');

    expect(average, lessThan(1000));
  });
}
