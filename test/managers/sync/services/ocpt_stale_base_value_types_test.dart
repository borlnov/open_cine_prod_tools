// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:ui';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_raw_row_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_format.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_stored_day.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_conflict_value_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_resources_labels.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// One value type to run through the whole life of a save from a stale base.
class _Case {
  /// What the case is called.
  final String name;

  /// The SQL name of the table.
  final String table;

  /// The id of the row.
  final String rowId;

  /// The SQL name of the column.
  final String column;

  /// The raw value the other device wrote.
  final Object? peer;

  /// The raw value the person saved.
  final Object? typed;

  /// What a panel shows for [peer], in English.
  final String shownPeer;

  /// Insert the row the case is about, with the rows it needs.
  final Future<void> Function(OcptSyncReplica replica) seed;

  /// Class constructor
  const _Case({
    required this.name,
    required this.table,
    required this.rowId,
    required this.column,
    required this.peer,
    required this.typed,
    required this.shownPeer,
    required this.seed,
  });
}

/// Get [date] as the text the project file stores a day as.
String _stored(DateTime date) => ocptStoredTextOfDay(date);

/// Run the tests of a save started from a stale base, for every type of value a column holds.
void main() {
  setUpAll(() async {
    OcptGlobalManager.instance;
    await initializeDateFormatting('en');
  });

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_value_types_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  final cases = <_Case>[
    _Case(
      name: 'a short text',
      table: 'shots',
      rowId: 'row',
      column: 'shot_size',
      peer: 'CU',
      typed: 'WS',
      shownPeer: 'CU',
      seed: (replica) => replica.insertShot('row'),
    ),
    _Case(
      name: 'an enumeration of several values (shot status)',
      table: 'shots',
      rowId: 'row',
      column: 'status',
      peer: 'retake',
      typed: 'shot',
      shownPeer: 'Retake',
      seed: (replica) => replica.insertShot('row'),
    ),
    const _Case(
      name: 'an enumeration of four values (commitment status)',
      table: 'budget_commitments',
      rowId: 'row',
      column: 'status',
      peer: 'invoiceReceived',
      typed: 'declared',
      shownPeer: 'Invoice received',
      seed: _seedCommitment,
    ),
    const _Case(
      name: 'a slot of the day (unavailability slot)',
      table: 'person_unavailabilities',
      rowId: 'row',
      column: 'slot',
      peer: 'afternoon',
      typed: 'morning',
      shownPeer: 'Afternoon',
      seed: _seedUnavailability,
    ),
    _Case(
      name: 'an unavailability start date',
      table: 'person_unavailabilities',
      rowId: 'row',
      column: 'start_date',
      peer: _stored(DateTime.utc(2026, 3, 4)),
      typed: _stored(DateTime.utc(2026, 3, 9)),
      shownPeer: 'Mar 4, 2026',
      seed: _seedUnavailability,
    ),
    _Case(
      name: 'an unavailability end date',
      table: 'person_unavailabilities',
      rowId: 'row',
      column: 'end_date',
      peer: _stored(DateTime.utc(2026, 3, 6)),
      typed: _stored(DateTime.utc(2026, 3, 12)),
      shownPeer: 'Mar 6, 2026',
      seed: _seedUnavailability,
    ),
    _Case(
      name: 'the date of a journal entry',
      table: 'budget_entries',
      rowId: 'row',
      column: 'date',
      peer: _stored(DateTime.utc(2026, 5, 20)),
      typed: _stored(DateTime.utc(2026, 5, 22)),
      shownPeer: 'May 20, 2026',
      seed: _seedEntry,
    ),
    _Case(
      name: 'a shooting day date',
      table: 'shooting_days',
      rowId: 'row',
      column: 'date',
      peer: _stored(DateTime.utc(2026, 6, 2)),
      typed: _stored(DateTime.utc(2026, 6, 9)),
      shownPeer: 'Jun 2, 2026',
      seed: (replica) => replica.insertDay('row'),
    ),
    const _Case(
      name: 'an amount of money',
      table: 'budget_resources',
      rowId: 'row',
      column: 'amount_cents',
      peer: 123450,
      typed: 500,
      shownPeer: r'$1,234.50',
      seed: _seedResource,
    ),
    const _Case(
      name: 'a reference',
      table: 'budget_resources',
      rowId: 'row',
      column: 'person_id',
      peer: 'person-2',
      typed: 'person-3',
      shownPeer: 'person-2',
      seed: _seedResource,
    ),
    _Case(
      name: 'a date a person cleared over a peer one (nullable to null)',
      table: 'budget_commitments',
      rowId: 'row',
      column: 'due_date',
      peer: _stored(DateTime.utc(2026, 7)),
      typed: null,
      shownPeer: 'Jul 1, 2026',
      seed: _seedCommitment,
    ),
    _Case(
      name: 'a date a person set over a cleared one (null to a value)',
      table: 'budget_commitments',
      rowId: 'row',
      column: 'due_date',
      peer: null,
      typed: _stored(DateTime.utc(2026, 8)),
      shownPeer: ocptResourcesEmptyValue,
      seed: _seedCommitment,
    ),
  ];

  test('a boolean saved to what a peer already wrote records nothing and reads on both', () async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await _seedResource(a);
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);
    await b.setColumns('budget_resources', 'row', {'is_reimbursable': 1});
    await b.sync(relay);
    await a.sync(relay);
    final table = a.database.ocptBudgetResourcesTable;
    await a.database.transaction(() async {
      final current = await (a.database.select(table)).getSingle();
      final stamps = await OcptRowStampService.seed(database: a.database, deviceId: 'device-a');
      await OcptRowStampService.writeAndStamp(
        database: a.database,
        table: table,
        rowId: 'row',
        current: current,
        next: current.copyWith(isReimbursable: true),
        stamps: stamps,
        bases: {'isReimbursable': false},
      );
      await stamps.flush(a.database);
    });

    expect(await a.conflicts(), isEmpty);
    for (final replica in [a, b]) {
      final row = await (replica.database.select(table)).getSingle();
      expect(row.isReimbursable, isTrue, reason: replica.deviceId);
    }
  });

  for (final testCase in cases) {
    test('${testCase.name}: recorded, shown, taken back and synced', () async {
      final tr = await Tr.load(const Locale('en'));
      final labels = ocptFieldValueLabelsOf(tr, 'en');
      final a = await OcptSyncReplica.first('device-a');
      replicas.add(a);
      await testCase.seed(a);
      await a.sync(relay);
      final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
      replicas.add(b);
      await b.sync(relay);
      final dart = ocptDartFieldName(testCase.column);
      final table = a.database.allTables.firstWhere(
        (t) => t.actualTableName == testCase.table,
      ) as TableInfo<Table, DataClass>;

      // The person opens the row on A; B writes the column; A receives it; the person saves.
      final shown = await table.map((await _raw(a, table, testCase.rowId))!);
      final base = shown.toJson()[dart];
      await b.setColumns(testCase.table, testCase.rowId, {testCase.column: testCase.peer});
      await b.sync(relay);
      await a.sync(relay);
      await a.database.transaction(() async {
        final raw = (await _raw(a, table, testCase.rowId))!;
        final stamps = await OcptRowStampService.seed(database: a.database, deviceId: 'device-a');
        await OcptRowStampService.writeAndStamp(
          database: a.database,
          table: table,
          rowId: testCase.rowId,
          current: await table.map(raw),
          next: await table.map({...raw, testCase.column: testCase.typed}),
          stamps: stamps,
          bases: {dart: base},
        );
        await stamps.flush(a.database);
      });

      // Recorded, with the value that was replaced and the one that replaced it.
      final fields = await a.fieldConflicts();
      final entry = [...fields.journal, ...fields.conflicts].singleWhere(
        (conflict) => conflict.tableName == testCase.table && conflict.columnName == dart,
      );
      expect(ocptSameFieldValue(entry.loserValue, testCase.peer), isTrue, reason: 'loser');
      expect(ocptSameFieldValue(entry.winnerValue, testCase.typed), isTrue, reason: 'winner');

      // Shown by the panel's formatter as a person reads it.
      final text = ocptFormatFieldValue(
        tableName: testCase.table,
        dartColumnName: dart,
        value: entry.loserValue,
        labels: labels,
        referenceName: (table, id) => (name: id, isDeleted: false),
        currencyCode: 'USD',
      );
      expect(text, testCase.shownPeer);

      // Taken back.
      expect(
        await a.decide(entry.id, OcptConflictChoice.takeOther),
        OcptConflictResolveOutcome.resolved,
      );
      expect(
        ocptSameFieldValue(
          await a.read(testCase.table, testCase.rowId, testCase.column),
          testCase.peer,
        ),
        isTrue,
        reason: 'the peer value is back on A',
      );

      // Synced: both replicas hold it, and read every row of the table with its types.
      for (var round = 0; round < 3; round++) {
        await a.sync(relay);
        await b.sync(relay);
      }
      for (final replica in [a, b]) {
        final rows = await replica.database.select(table).get();
        expect(rows, isNotEmpty);
        expect(
          ocptSameFieldValue(
            await replica.read(testCase.table, testCase.rowId, testCase.column),
            testCase.peer,
          ),
          isTrue,
          reason: '${replica.deviceId} holds the taken-back value',
        );
      }
      await expectSameConflicts([a, b]);
    });
  }
}

/// Read the raw row [rowId] of [table] of [replica].
Future<Map<String, Object?>?> _raw(
  OcptSyncReplica replica,
  TableInfo<Table, Object?> table,
  String rowId,
) => OcptRawRowOps.read(database: replica.database, table: table, rowId: rowId);

/// Insert the people and a financing resource of the references case.
Future<void> _seedResource(OcptSyncReplica replica) async {
  for (final id in ['person-1', 'person-2', 'person-3']) {
    await replica.insertPerson(id);
  }
  await replica.insertRow(
    replica.database.ocptBudgetResourcesTable,
    'row',
    OcptBudgetResourcesTableCompanion.insert(id: 'row', label: 'Loan'),
  );
}

/// Insert a poste and a commitment on it.
Future<void> _seedCommitment(OcptSyncReplica replica) async {
  await replica.insertRow(
    replica.database.ocptBudgetAccountsTable,
    'poste',
    OcptBudgetAccountsTableCompanion.insert(id: 'poste', code: const Value('1'), label: 'Poste'),
  );
  await replica.insertRow(
    replica.database.ocptBudgetCommitmentsTable,
    'row',
    OcptBudgetCommitmentsTableCompanion.insert(
      id: 'row',
      label: 'Quote',
      accountId: 'poste',
      dueDate: Value(DateTime.utc(2026, 6)),
    ),
  );
}

/// Insert a journal entry.
Future<void> _seedEntry(OcptSyncReplica replica) => replica.insertRow(
  replica.database.ocptBudgetEntriesTable,
  'row',
  OcptBudgetEntriesTableCompanion.insert(id: 'row', date: DateTime.utc(2026, 5), label: 'Rent'),
);

/// Insert a person and an unavailability of theirs.
Future<void> _seedUnavailability(OcptSyncReplica replica) async {
  await replica.insertPerson('person-1');
  await replica.insertRow(
    replica.database.ocptPersonUnavailabilitiesTable,
    'row',
    OcptPersonUnavailabilitiesTableCompanion.insert(
      id: 'row',
      personId: 'person-1',
      startDate: DateTime.utc(2026, 3),
      endDate: DateTime.utc(2026, 3, 2),
    ),
  );
}
