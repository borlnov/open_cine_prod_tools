// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_account_seed.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_expenses_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'budget_expenses_bloc_test_doubles.dart';

/// Run the tests of the budget's edits meeting another replica's write.
void main() {
  late OcptPropertiesManager propertiesManager;

  late OcptProjectsManager projectsManager;

  late Directory tempDir;

  setUpAll(() async {
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp("ocpt_budget_expenses_bloc_test_test_");
    projectsManager = OcptProjectsManager(
      propertiesManager: propertiesManager,
      appLanguageCode: () => "en",
    );
    await projectsManager.initLifeCycle();

    final result = await projectsManager.createProject(
      name: "My Movie",
      filePath: p.join(tempDir.path, "movie.ocpt"),
    );
    expect(result.status.isSuccess, isTrue);
  });

  tearDown(() async {
    await projectsManager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  /// Builds the mode bloc wired to the test project, seeded with [seed] (defaulting to
  /// [smallSeed]).
  OcptBudgetBloc buildBloc({List<OcptBudgetAccountSeed> seed = smallSeed}) => OcptBudgetBloc(
    seed: seed,
    projectsManager: projectsManager,
    propertiesManager: propertiesManager,
    routerManager: RecordingRouterManager(),
    exportManager: OcptExportManager(fileSelectorManager: const FileSelectorManager()),
  );

  /// Builds the expenses bloc of [modeBloc], with a fast field-edit debounce so tests don't have to
  /// wait out the real 2 s one.
  OcptBudgetExpensesBloc buildExpenses(
    OcptBudgetBloc modeBloc, {
    Duration fieldEditDebounce = const Duration(milliseconds: 10),
  }) {
    final bloc = OcptBudgetExpensesBloc(
      modeBloc: modeBloc,
      projectsManager: projectsManager,
      fieldEditDebounce: fieldEditDebounce,
    );
    addTearDown(bloc.close);
    return bloc;
  }

  /// Waits for the first state of [bloc] matching [predicate] (the current one included).
  Future<S> waitForState<S>(BlocBase<S> bloc, bool Function(S state) predicate) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  /// Open a line on the first poste and answer its id and its poste's.
  Future<(String accountId, String lineId)> openLine(
    OcptBudgetBloc bloc,
    OcptBudgetExpensesBloc expensesBloc,
  ) async {
    final loaded = await waitForState(bloc, (state) => !state.isLoading);
    final accountId = loaded.accounts.first.id;
    expensesBloc.add(OcptBudgetLineCreatedEvent(accountId: accountId));
    final withLine = await waitForState(
      bloc,
      (state) => state.accounts.firstWhere((account) => account.id == accountId).lines.isNotEmpty,
    );
    final lineId = withLine.accounts
        .firstWhere((account) => account.id == accountId)
        .lines
        .single
        .id;

    return (accountId, lineId);
  }

  /// Write [column] of [table] row [rowId] as a peer would have, stamped by it.
  Future<void> peerWrites(
    String table,
    String rowId,
    String column,
    String dartColumn,
    String value,
  ) async {
    final database = projectsManager.currentProject!.database;
    await database.customStatement('UPDATE $table SET $column = ? WHERE id = ?', [value, rowId]);
    await database.customStatement(
      'INSERT OR REPLACE INTO row_field_versions '
      '(table_name, row_id, column_name, version, device_id) VALUES (?, ?, ?, ?, ?)',
      [table, rowId, dartColumn, 1000000 + DateTime.now().microsecondsSinceEpoch % 100000, 'peer'],
    );
  }

  /// Get the conflict rows of [kind] the project holds.
  Future<List<OcptSyncConflictRow>> conflictsOf(OcptSyncConflictKind kind) async {
    final database = projectsManager.currentProject!.database;

    return (await database.select(database.ocptSyncConflictsTable).get())
        .where((row) => row.kind == kind)
        .toList();
  }

  /// Type [field] of the line while a peer writes [column] before the flush.
  Future<void> typeWhilePeerWrites({
    required OcptBudgetField field,
    required String column,
    required String? peerValue,
    required void Function(List<OcptSyncConflictRow> long, List<OcptSyncConflictRow> journal) check,
  }) async {
    final bloc = buildBloc();
    addTearDown(bloc.close);
    final expensesBloc = buildExpenses(bloc, fieldEditDebounce: const Duration(days: 1));
    final (_, lineId) = await openLine(bloc, expensesBloc);

    expensesBloc.add(
      OcptBudgetFieldChangedEvent(targetId: lineId, field: field, rawValue: 'typed'),
    );
    await waitForState(expensesBloc, (state) => state.pendingFieldEdits.isNotEmpty);
    if (peerValue != null) {
      await peerWrites('budget_lines', lineId, column, column, peerValue);
      await bloc.reload({OcptBudgetReloadScope.snapshot});
    }
    expensesBloc.add(
      OcptBudgetFieldChangedEvent(targetId: lineId, field: field, rawValue: 'typed more'),
    );
    await waitForState(
      expensesBloc,
      (state) => state.pendingFieldEdits.values.contains('typed more'),
    );

    expect(await bloc.flushAllPendingWrites(), isTrue);

    check(
      await conflictsOf(OcptSyncConflictKind.fieldOverwritten),
      await conflictsOf(OcptSyncConflictKind.fieldJournal),
    );
  }

  test('a long text typed on while a peer wrote it keeps both texts', () async {
    await typeWhilePeerWrites(
      field: OcptBudgetField.lineNotes,
      column: 'notes',
      peerValue: 'the peer notes',
      check: (long, journal) {
        expect(long, hasLength(1));
        expect(long.single.loserText, contains('the peer notes'));
        expect(journal, isEmpty);
      },
    );
  });

  test('a short value typed on while a peer wrote it is told in the journal', () async {
    await typeWhilePeerWrites(
      field: OcptBudgetField.lineUnit,
      column: 'unit',
      peerValue: 'day',
      check: (long, journal) {
        expect(journal, hasLength(1));
        expect(journal.single.loserText, contains('day'));
        expect(long, isEmpty);
      },
    );
  });

  test('a quantity typed on while a peer wrote one is told in the journal', () async {
    final bloc = buildBloc();
    addTearDown(bloc.close);
    final expensesBloc = buildExpenses(bloc, fieldEditDebounce: const Duration(days: 1));
    final (_, lineId) = await openLine(bloc, expensesBloc);

    expensesBloc.add(
      OcptBudgetFieldChangedEvent(
        targetId: lineId,
        field: OcptBudgetField.lineQuantity,
        rawValue: '3',
      ),
    );
    await waitForState(expensesBloc, (state) => state.pendingFieldEdits.isNotEmpty);
    await peerWrites('budget_lines', lineId, 'quantity_milli', 'quantityMilli', '5000');
    await bloc.reload({OcptBudgetReloadScope.snapshot});

    expect(await bloc.flushAllPendingWrites(), isTrue);

    expect(bloc.state.accounts.expand((account) => account.lines).single.quantityMilli, 3000);
    final journal = await conflictsOf(OcptSyncConflictKind.fieldJournal);
    expect(journal, hasLength(1));
    expect(journal.single.columnName, 'quantityMilli');
    expect(journal.single.loserText, contains('5000'));
  });

  test('a unit price typed on while a peer wrote one is told in the journal', () async {
    final bloc = buildBloc();
    addTearDown(bloc.close);
    final expensesBloc = buildExpenses(bloc, fieldEditDebounce: const Duration(days: 1));
    final (_, lineId) = await openLine(bloc, expensesBloc);

    expensesBloc.add(
      OcptBudgetFieldChangedEvent(
        targetId: lineId,
        field: OcptBudgetField.lineUnitAmount,
        rawValue: '12',
      ),
    );
    await waitForState(expensesBloc, (state) => state.pendingFieldEdits.isNotEmpty);
    await peerWrites('budget_lines', lineId, 'unit_amount_cents', 'unitAmountCents', '700');
    await bloc.reload({OcptBudgetReloadScope.snapshot});

    expect(await bloc.flushAllPendingWrites(), isTrue);

    final journal = await conflictsOf(OcptSyncConflictKind.fieldJournal);
    expect(journal, hasLength(1));
    expect(journal.single.columnName, 'unitAmountCents');
    expect(journal.single.loserText, contains('700'));
  });

  test('a project nobody else writes to never raises anything', () async {
    await typeWhilePeerWrites(
      field: OcptBudgetField.lineNotes,
      column: 'notes',
      peerValue: null,
      check: (long, journal) {
        expect(long, isEmpty);
        expect(journal, isEmpty);
      },
    );
  });

  test('fifty peer writes while typing leave one conflict and every keystroke', () async {
    final bloc = buildBloc();
    addTearDown(bloc.close);
    final expensesBloc = buildExpenses(bloc, fieldEditDebounce: const Duration(days: 1));
    final (_, lineId) = await openLine(bloc, expensesBloc);

    var typed = '';
    for (var i = 0; i < 50; i++) {
      typed += 'k';
      expensesBloc.add(
        OcptBudgetFieldChangedEvent(
          targetId: lineId,
          field: OcptBudgetField.lineNotes,
          rawValue: typed,
        ),
      );
      await peerWrites('budget_lines', lineId, 'notes', 'notes', 'peer $i');
      await bloc.reload({OcptBudgetReloadScope.snapshot});
    }
    await waitForState(expensesBloc, (state) => state.pendingFieldEdits.values.contains(typed));

    expect(await bloc.flushAllPendingWrites(), isTrue);

    final long = await conflictsOf(OcptSyncConflictKind.fieldOverwritten);
    expect(long, hasLength(1));
    expect(long.single.loserText, contains('peer 49'));
    final stored = bloc.state.accounts.expand((account) => account.lines).single.notes;
    expect(stored, typed);
  });

  test('a flush that fails keeps the typed text pending', () async {
    final bloc = buildBloc();
    addTearDown(bloc.close);
    final expensesBloc = buildExpenses(bloc, fieldEditDebounce: const Duration(days: 1));
    final (_, lineId) = await openLine(bloc, expensesBloc);
    expensesBloc.add(
      OcptBudgetFieldChangedEvent(
        targetId: lineId,
        field: OcptBudgetField.lineNotes,
        rawValue: 'typed',
      ),
    );
    await waitForState(expensesBloc, (state) => state.pendingFieldEdits.isNotEmpty);
    final database = projectsManager.currentProject!.database;
    await database.customStatement('ALTER TABLE budget_lines RENAME TO budget_lines_gone');

    expect(await bloc.flushAllPendingWrites(), isFalse);
    expect(expensesBloc.state.pendingFieldEdits.values, contains('typed'));

    await database.customStatement('ALTER TABLE budget_lines_gone RENAME TO budget_lines');
  });

  test('a flush that failed half way does not write the keys before the failure again', () async {
    final bloc = buildBloc();
    addTearDown(bloc.close);
    final expensesBloc = buildExpenses(bloc, fieldEditDebounce: const Duration(days: 1));
    final (accountId, lineId) = await openLine(bloc, expensesBloc);
    expensesBloc
      ..add(
        OcptBudgetFieldChangedEvent(
          targetId: accountId,
          field: OcptBudgetField.accountLabel,
          rawValue: 'typed label',
        ),
      )
      ..add(
        OcptBudgetFieldChangedEvent(
          targetId: lineId,
          field: OcptBudgetField.lineNotes,
          rawValue: 'typed notes',
        ),
      );
    await waitForState(expensesBloc, (state) => state.pendingFieldEdits.length == 2);
    final database = projectsManager.currentProject!.database;
    await database.customStatement(
      "CREATE TRIGGER refuse_lines BEFORE UPDATE ON budget_lines "
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );

    expect(await bloc.flushAllPendingWrites(), isFalse);

    // The account label landed; a peer then wrote it, and the refusal is lifted.
    await peerWrites('budget_postes', accountId, 'label', 'label', 'the peer label');
    await database.customStatement('DROP TRIGGER refuse_lines');
    expect(await bloc.flushAllPendingWrites(), isTrue);

    final account = bloc.state.accounts.firstWhere((account) => account.id == accountId);
    expect(account.label, 'the peer label', reason: 'the label was written once, not again');
    expect(account.lines.single.notes, 'typed notes');
  });

  test('a flush whose reload failed does not write the keys again', () async {
    final bloc = buildBloc();
    addTearDown(bloc.close);
    final expensesBloc = buildExpenses(bloc, fieldEditDebounce: const Duration(days: 1));
    final (_, lineId) = await openLine(bloc, expensesBloc);
    expensesBloc.add(
      OcptBudgetFieldChangedEvent(
        targetId: lineId,
        field: OcptBudgetField.lineNotes,
        rawValue: 'typed notes',
      ),
    );
    await waitForState(expensesBloc, (state) => state.pendingFieldEdits.isNotEmpty);
    final database = projectsManager.currentProject!.database;
    // The write lands, then the reload meets a table it cannot read.
    await database.customStatement('ALTER TABLE budget_entries RENAME TO budget_entries_gone');

    expect(await bloc.flushAllPendingWrites(), isFalse);

    await database.customStatement('ALTER TABLE budget_entries_gone RENAME TO budget_entries');
    await peerWrites('budget_lines', lineId, 'notes', 'notes', 'the peer notes');
    expect(await bloc.flushAllPendingWrites(), isTrue);

    final notes = bloc.state.accounts.expand((account) => account.lines).single.notes;
    expect(notes, 'the peer notes', reason: 'the notes were written once, not again');
    expect(await conflictsOf(OcptSyncConflictKind.fieldOverwritten), isEmpty);
  });
}
