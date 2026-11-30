// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_detail.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_row_mark.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

import '../../../../../ocpt_result_expectations.dart';
import '../../widgets/ocpt_conflicts_test_doubles.dart';
import 'budget_mode_scenarios_test_doubles.dart';

/// Run the tests of what the budget shows of the conflicts.
void main() {
  final harness = BudgetScenarioHarness();
  late StubConflictsBloc conflicts;

  setUpAll(harness.setUpAll);
  setUp(() async {
    await harness.setUp();
    conflicts = StubConflictsBloc();
  });
  tearDown(() async {
    await conflicts.close();
    await harness.tearDown();
  });

  /// Build the places of the poste [accountId] and of its line [lineId].
  Map<String, OcptObjectPlace> placesOf(
    String accountId,
    String lineId, {
    bool isLineDeleted = false,
  }) {
    final poste = OcptPlaceStep(tableName: 'budget_postes', rowId: accountId, text: '1');

    return {
      'budget_lines/$lineId': OcptObjectPlace(
        tableName: 'budget_lines',
        rowId: lineId,
        steps: [
          poste,
          OcptPlaceStep(tableName: 'budget_lines', rowId: lineId, isDeleted: isLineDeleted),
        ],
      ),
    };
  }

  /// Build the open conflict about the notes of the line [lineId].
  OcptConflictsState notesConflict(
    String accountId,
    String lineId, {
    bool isReadOnly = false,
    bool isLineDeleted = false,
  }) => testConflictsState(
    isReadOnly: isReadOnly,
    places: placesOf(accountId, lineId, isLineDeleted: isLineDeleted),
    fieldRows: [
      testFieldRow(
        table: 'budget_lines',
        rowId: lineId,
        column: isLineDeleted ? '' : 'notes',
        kind: isLineDeleted
            ? OcptSyncConflictKind.editVersusDelete
            : OcptSyncConflictKind.fieldOverwritten,
        mode: OcptWorkspaceMode.budget,
      ),
    ],
  );

  /// Build a request to bring the line [lineId] of the poste [accountId] into view.
  OcptObjectRevealRequest request(String accountId, String lineId, {bool isLineDeleted = false}) =>
      OcptObjectRevealRequest(
        request: OcptConflictGoToRequest(
          tableName: 'budget_lines',
          rowId: lineId,
          conflictId: 'c1',
          mode: OcptWorkspaceMode.budget,
          steps: placesOf(
            accountId,
            lineId,
            isLineDeleted: isLineDeleted,
          )['budget_lines/$lineId']!.steps,
        ),
      );

  /// Mount the mode over the conflicts of the test.
  Future<void> mount(
    WidgetTester tester, {
    OcptObjectRevealRequest? reveal,
    Size size = const Size(1750, 1000),
  }) => harness.mount(
    tester,
    size: size,
    mode: BlocProvider<OcptConflictsBloc>.value(
      value: conflicts,
      child: OcptBudgetMode(objectRevealRequest: reveal),
    ),
  );

  /// Let the real event loop run until [work] is done, then settle the frames.
  Future<void> settle(WidgetTester tester, Future<Object?> work) async {
    var isDone = false;
    unawaited(work.whenComplete(() => isDone = true));
    await harness.pumpUntil(tester, () => isDone);
  }

  /// Count the dots of the open conflicts on screen.
  int dots() => find
      .descendant(of: find.byType(OcptConflictRowMark), matching: find.byType(Tooltip))
      .evaluate()
      .length;

  testWidgets('a conflict about a line marks its poste and the line in the quote', (tester) async {
    final accountId = await harness.seedAccount('Camera');
    await harness.seedAccount('Sound');
    final lineId = await harness.seedLine(accountId, 'Body');
    conflicts.seed(notesConflict(accountId, lineId));
    await mount(tester, reveal: request(accountId, lineId));

    // The poste, and the line once its poste is open on the selected line.
    expect(dots(), greaterThanOrEqualTo(1));
  });

  testWidgets('going to a line selects it, shows its group and tints its notes', (tester) async {
    final accountId = await harness.seedAccount('Camera');
    final lineId = await harness.seedLine(accountId, 'Body');
    conflicts.seed(notesConflict(accountId, lineId));
    await mount(tester, reveal: request(accountId, lineId));
    final tr = harness.trOf(tester);

    expect(find.byType(OcptBudgetDetail), findsOneWidget);
    expect(find.text('1 conflict on this object'), findsOneWidget);
    final notes = harness.fieldLabelled(tr.budgetLineNotesFieldLabel);
    final context = tester.element(notes);
    expect(
      Theme.of(context).inputDecorationTheme.enabledBorder?.borderSide.color,
      ocptWarningColor(context),
    );
    expect(harness.workspaceBlocOf(tester).state.revealRequest, isNull);
  });

  testWidgets('a deleted line is reached through its poste, and its card stays out of the group', (
    tester,
  ) async {
    final accountId = await harness.seedAccount('Camera');
    conflicts.seed(notesConflict(accountId, 'gone', isLineDeleted: true));
    await mount(tester, reveal: request(accountId, 'gone', isLineDeleted: true));

    expect(find.byType(OcptBudgetDetail), findsOneWidget);
    expect(find.textContaining('conflict on this object'), findsNothing);
    expect(dots(), greaterThanOrEqualTo(1));
  });

  testWidgets('an object nobody holds is ignored', (tester) async {
    await mount(tester, reveal: request('none', 'gone'));

    expect(tester.takeException(), isNull);
  });

  testWidgets('a read-only preview keeps the group and withholds the actions', (tester) async {
    final accountId = await harness.seedAccount('Camera');
    final lineId = await harness.seedLine(accountId, 'Body');
    conflicts.seed(notesConflict(accountId, lineId, isReadOnly: true));
    await mount(tester, reveal: request(accountId, lineId));

    expect(find.text('1 conflict on this object'), findsOneWidget);
    expect(find.text('Keep'), findsNothing);
  });

  testWidgets('a decision waits for what was typed, then the field shows the decided value', (
    tester,
  ) async {
    final accountId = await harness.seedAccount('Camera');
    final lineId = await harness.seedLine(accountId, 'Body');
    conflicts.seed(notesConflict(accountId, lineId));
    await mount(tester, reveal: request(accountId, lineId));
    final tr = harness.trOf(tester);
    final notes = harness.fieldLabelled(tr.budgetLineNotesFieldLabel);

    Future<String> storedNotes() async => (await harness.readAccounts())
        .expand((account) => account.lines)
        .singleWhere((line) => line.id == lineId)
        .notes;

    await tester.enterText(notes, 'Typed just now');
    await tester.pump(const Duration(milliseconds: 300));
    expect(await storedNotes(), isEmpty);

    await settle(tester, conflicts.flushPendingEdits());

    expect(await storedNotes(), 'Typed just now');

    await harness.projectsManager.budgetQuoteService
        .updateLine(database: harness.database, lineId: lineId, notes: const Value('Decided notes'))
        .okOrFail;
    final bloc = tester.element(find.byType(OcptBudgetDetail)).read<OcptBudgetBloc>();
    await settle(tester, bloc.reload({OcptBudgetReloadScope.snapshot}));

    expect(tester.widget<TextField>(notes).controller!.text, 'Decided notes');

    await tester.pump(const Duration(seconds: 3));
    expect(await storedNotes(), 'Decided notes');
  });

  testWidgets('narrow, nothing overflows with a conflict on screen', (tester) async {
    final accountId = await harness.seedAccount('Camera');
    final lineId = await harness.seedLine(accountId, 'Body');
    conflicts.seed(notesConflict(accountId, lineId));
    await mount(tester, size: const Size(700, 1000), reveal: request(accountId, lineId));

    expect(tester.takeException(), isNull);
  });
}
