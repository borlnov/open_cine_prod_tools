// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_decisions.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// The day of the tests, as this build stores it.
const _day = '2026-05-03T00:00:00.000Z';

/// The same day as a build writing its local midnight wrote it, far east of UTC.
const _dayFromTheEast = '2026-05-03T00:00:00.000 +14:00';

/// The same day as such a build wrote it far west of UTC.
const _dayFromTheWest = '2026-05-03T00:00:00.000 -11:00';

/// Another day, as an earlier build wrote it.
const _otherDayFromTheEast = '2026-05-09T00:00:00.000 +14:00';

/// Run the tests of merging the calendar days of changesets and of the conflicts holding them.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_day_merge_');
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

  /// Get two replicas holding the shooting day `day-1`.
  Future<List<OcptSyncReplica>> shared() async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertDay('day-1');
    await a.setColumns('shooting_days', 'day-1', {'date': _day});
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);

    return [a, b];
  }

  Future<Object?> dateOf(OcptSyncReplica replica) => replica.read('shooting_days', 'day-1', 'date');

  /// Write [text] as the date of `day-1` without stamping it: what a file of the same build cycle
  /// not rewritten holds, under the stamp the others hold too.
  Future<void> writeUnstamped(OcptSyncReplica replica, String text) => replica.database
      .customStatement("UPDATE shooting_days SET date = ? WHERE id = 'day-1'", [text]);

  Future<List<Map<String, Object?>>> stamps(OcptSyncReplica replica) async => [
    for (final row
        in await (replica.database.select(replica.database.ocptRowFieldVersionsTable)..orderBy([
              (table) => OrderingTerm.asc(table.targetTableName),
              (table) => OrderingTerm.asc(table.rowId),
              (table) => OrderingTerm.asc(table.columnName),
            ]))
            .get())
      row.toJson(),
  ];

  test('a day sent with a zone is stored as the day it names', () async {
    final all = await shared();
    await all[0].setColumns('shooting_days', 'day-1', {'date': _otherDayFromTheEast});

    await settle(all);

    expect(await dateOf(all[1]), '2026-05-09T00:00:00.000Z');
    expect(await all[1].conflicts(), isEmpty);
  });

  test('the same day written apart in two zones makes no conflict', () async {
    final all = await shared();
    await all[0].setColumns('shooting_days', 'day-1', {'date': _dayFromTheEast});
    await all[1].setColumns('shooting_days', 'day-1', {'date': _dayFromTheWest});

    await settle(all);

    // The replica that wrote its own zone keeps its text until the other's wins: what matters is
    // that nothing tells them apart.
    for (final replica in all) {
      expect(await replica.conflicts(), isEmpty, reason: replica.deviceId);
      expect('${await dateOf(replica)}'.substring(0, 10), '2026-05-03');
    }
  });

  test('a day written apart from another day is told in the canonical form', () async {
    final all = await shared();
    await all[0].setColumns('shooting_days', 'day-1', {'date': _otherDayFromTheEast});
    await all[1].setColumns('shooting_days', 'day-1', {'date': _dayFromTheWest});

    await settle(all);

    for (final replica in all) {
      final entry = (await replica.fieldConflicts()).journal.single;
      expect(
        {entry.winnerValue, entry.loserValue},
        {'2026-05-09T00:00:00.000Z', _day},
        reason: replica.deviceId,
      );
    }
  });

  test('a text differing under one stamp makes no conflict, no rewrite and no push', () async {
    final all = await shared();
    // One replica's file holds the old form of the value the other holds in the new one.
    await writeUnstamped(all[0], _dayFromTheEast);
    final before = await stamps(all[1]);
    // It sends every stamp it has written again, the date among them.
    await all[0].changesetService.forgetRelay(database: all[0].database, relayId: 'relay-1');

    await settle(all);

    expect(await dateOf(all[1]), _day);
    expect(await stamps(all[1]), before);
    for (final replica in all) {
      expect(await replica.conflicts(), isEmpty, reason: replica.deviceId);
      expect(
        await replica.changesetService.countUnpushedEdits(
          database: replica.database,
          relayId: 'relay-1',
          deviceId: replica.deviceId,
        ),
        0,
        reason: replica.deviceId,
      );
    }
  });

  group('a value a conflict already holds in the old form', () {
    /// Get two replicas with one journal entry about the date of `day-1`, its two texts in the old
    /// form: [winner] stayed and [loser] was set aside.
    Future<(List<OcptSyncReplica>, String)> toldWith(String winner, String loser) async {
      final all = await shared();
      await all[0].setColumns('shooting_days', 'day-1', {'date': '2026-05-09T00:00:00.000Z'});
      await all[1].setColumns('shooting_days', 'day-1', {'date': _day});
      await settle(all);
      final row = (await all[0].conflictsOf(OcptSyncConflictKind.fieldJournal)).single;
      await all[0].database.customStatement(
        'UPDATE sync_conflicts SET winner_text = ?, loser_text = ? WHERE id = ?',
        [ocptEncodeFieldValue(winner), ocptEncodeFieldValue(loser), row.id],
      );
      await writeUnstamped(all[0], '2026-05-09T00:00:00.000Z');

      return (all, row.id);
    }

    test('is shown as the day it names', () async {
      final (all, _) = await toldWith(_otherDayFromTheEast, _dayFromTheWest);

      final entry = (await all[0].fieldConflicts()).journal.single;

      expect(entry.winnerValue, '2026-05-09T00:00:00.000Z');
      expect(entry.loserValue, _day);
    });

    test('is not told at all when both texts name one day', () async {
      final (all, _) = await toldWith(_dayFromTheEast, _dayFromTheWest);

      expect((await all[0].fieldConflicts()).journal, isEmpty);
    });

    test('writes the day it names when taken back', () async {
      final (all, id) = await toldWith(_otherDayFromTheEast, _dayFromTheWest);

      expect(
        await all[0].decide(id, OcptConflictChoice.takeOther),
        OcptConflictResolveOutcome.resolved,
      );

      expect(await dateOf(all[0]), _day);
    });

    test('keeps two decisions on one day agreeing, one made in the old form', () async {
      final (all, id) = await toldWith(_otherDayFromTheEast, _dayFromTheWest);
      await all[0].decide(id, OcptConflictChoice.keep);
      // The same decision, made apart on a build that wrote the day with its zone.
      await all[0].database.customStatement(
        'INSERT INTO sync_conflict_decisions (id, conflict_id, choice, outcome_text, '
        'outcome_digest, discarded_text, device_id, decided_at, revision_id, replaced_ids, '
        'write_device_id, write_version, is_deleted) '
        "SELECT 'apart', conflict_id, choice, ?, 'digest of the old form', discarded_text, "
        "'device-b', decided_at, revision_id, replaced_ids, write_device_id, write_version, "
        'is_deleted FROM sync_conflict_decisions',
        [ocptEncodeFieldValue(_otherDayFromTheEast)],
      );

      final entry = (await all[0].fieldConflicts()).journal.single;

      expect(entry.decisions, hasLength(2));
      expect(entry.verdict.phase, OcptConflictPhase.resolved);
    });
  });
}
