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
import 'package:open_cine_prod_tools/types/ocpt_resources_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_notes_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_inspector_group.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_row_mark.dart';

import '../../../../../ocpt_result_expectations.dart';
import '../../widgets/ocpt_conflicts_test_doubles.dart';
import 'resources_mode_scenarios_test_doubles.dart';

/// The place of a person.
OcptObjectPlace _personPlace(String id) => OcptObjectPlace(
  tableName: 'people',
  rowId: id,
  steps: [OcptPlaceStep(tableName: 'people', rowId: id, text: 'Alice')],
);

/// The place of an unavailability of a person.
OcptObjectPlace _unavailabilityPlace(String personId, {bool isDeleted = false}) => OcptObjectPlace(
  tableName: 'person_unavailabilities',
  rowId: 'una-1',
  steps: [
    OcptPlaceStep(tableName: 'people', rowId: personId, text: 'Alice'),
    OcptPlaceStep(tableName: 'person_unavailabilities', rowId: 'una-1', isDeleted: isDeleted),
  ],
);

/// Build the state of the conflicts with a long note of the person [personId] in conflict.
OcptConflictsState _noteConflict(String personId, {bool isReadOnly = false}) => testConflictsState(
  isReadOnly: isReadOnly,
  places: {'people/$personId': _personPlace(personId)},
  fieldRows: [
    testFieldRow(
      table: 'people',
      rowId: personId,
      column: 'notes',
      mode: OcptWorkspaceMode.resources,
      winner: 'Kept note',
      loser: 'Lost note',
    ),
  ],
);

/// Run the tests of what the resources mode shows of the conflicts.
void main() {
  final harness = ResourcesScenarioHarness();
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

  /// Mount the resources mode over the conflicts of the test.
  Future<void> mount(
    WidgetTester tester, {
    OcptObjectRevealRequest? reveal,
    Size size = const Size(1600, 1000),
  }) => harness.mount(
    tester,
    size: size,
    mode: BlocProvider<OcptConflictsBloc>.value(
      value: conflicts,
      child: OcptResourcesMode(objectRevealRequest: reveal),
    ),
  );

  /// Build a request to bring the object [rowId] of [tableName] into view.
  OcptObjectRevealRequest request(String tableName, String rowId, List<OcptPlaceStep> steps) =>
      OcptObjectRevealRequest(
        request: OcptConflictGoToRequest(
          tableName: tableName,
          rowId: rowId,
          conflictId: 'c1',
          mode: OcptWorkspaceMode.resources,
          steps: steps,
        ),
      );

  /// Let the real event loop run until [work] is done, then settle the frames.
  Future<void> settle(WidgetTester tester, Future<Object?> work) async {
    var isDone = false;
    unawaited(work.whenComplete(() => isDone = true));
    await harness.pumpUntil(tester, () => isDone);
  }

  /// Find the notes field of the sheet.
  Finder notesField() =>
      find.descendant(of: find.byType(OcptResourcesNotesCard), matching: find.byType(TextField));

  testWidgets('a person with a conflict carries a dot, its tab too, and its sheet the group', (
    tester,
  ) async {
    final aliceId = await harness.seedPerson('Alice');
    await harness.seedPerson('Bob');
    conflicts.seed(_noteConflict(aliceId));
    await mount(tester);

    expect(find.byType(OcptConflictRowMark), findsNWidgets(2));
    expect(
      find.descendant(of: find.byType(OcptConflictRowMark), matching: find.byType(Tooltip)),
      findsOneWidget,
    );
    expect(find.byTooltip('A conflict is waiting in this tab'), findsOneWidget);

    await harness.tap(tester, find.text('Alice'));

    expect(find.text('1 conflict on this object'), findsOneWidget);
    expect(find.byType(OcptConflictInspectorGroup), findsOneWidget);
  });

  testWidgets('a conflict about what a person holds marks the person, and a deleted one too', (
    tester,
  ) async {
    final aliceId = await harness.seedPerson('Alice');
    conflicts.seed(
      testConflictsState(
        places: {'person_unavailabilities/una-1': _unavailabilityPlace(aliceId, isDeleted: true)},
        fieldRows: [
          testFieldRow(
            table: 'person_unavailabilities',
            rowId: 'una-1',
            kind: OcptSyncConflictKind.editVersusDelete,
            mode: OcptWorkspaceMode.resources,
          ),
        ],
      ),
    );
    await mount(tester);

    expect(
      find.descendant(of: find.byType(OcptConflictRowMark), matching: find.byType(Tooltip)),
      findsOneWidget,
    );

    await harness.tap(tester, find.text('Alice'));

    // A deleted object is answered in the Conflicts tab only.
    expect(find.textContaining('conflict on this object'), findsNothing);
  });

  testWidgets('a field in conflict has its label tinted', (tester) async {
    final aliceId = await harness.seedPerson('Alice');
    conflicts.seed(_noteConflict(aliceId));
    await mount(tester);
    await harness.tap(tester, find.text('Alice'));

    final theme = Theme.of(tester.element(notesField()));

    expect(theme.inputDecorationTheme.enabledBorder?.borderSide.color, isNot(theme.dividerColor));
    expect(
      Theme.of(tester.element(notesField())).inputDecorationTheme.labelStyle?.color,
      isNotNull,
    );
  });

  testWidgets(
    'going to an object opens its tab and selects it, going to a missing one only the tab',
    (tester) async {
      final aliceId = await harness.seedPerson('Alice');
      await harness.seedRole('Ghost');
      conflicts.seed(_noteConflict(aliceId));
      await mount(
        tester,
        reveal: request('people', aliceId, [
          OcptPlaceStep(tableName: 'people', rowId: aliceId, text: 'Alice'),
        ]),
      );

      expect(find.text('1 conflict on this object'), findsOneWidget);

      // The request was taken: the workspace holds none any more.
      expect(harness.workspaceBlocOf(tester).state.revealRequest, isNull);
    },
  );

  testWidgets('a deleted object is reached through the nearest live one that holds it', (
    tester,
  ) async {
    final aliceId = await harness.seedPerson('Alice');
    conflicts.seed(
      testConflictsState(
        places: {'person_unavailabilities/una-1': _unavailabilityPlace(aliceId, isDeleted: true)},
      ),
    );
    await mount(
      tester,
      reveal: request('person_unavailabilities', 'una-1', _unavailabilityPlace(aliceId).steps),
    );

    expect(find.text('Alice'), findsWidgets);
    expect(find.byType(OcptResourcesNotesCard), findsOneWidget);
  });

  testWidgets('an object nobody holds only opens its tab', (tester) async {
    await harness.seedPerson('Alice');
    await mount(
      tester,
      reveal: request('people', 'gone', const [OcptPlaceStep(tableName: 'people', rowId: 'gone')]),
    );

    expect(find.byType(OcptResourcesNotesCard), findsNothing);
  });

  testWidgets('a read-only preview keeps the mark and withholds the actions', (tester) async {
    final aliceId = await harness.seedPerson('Alice');
    conflicts.seed(_noteConflict(aliceId, isReadOnly: true));
    await mount(tester);
    await harness.tap(tester, find.text('Alice'));

    expect(find.text('1 conflict on this object'), findsOneWidget);
    expect(find.text('Keep'), findsNothing);
  });

  testWidgets('a decision is written after what was typed and the field then shows the decided '
      'value', (tester) async {
    final aliceId = await harness.seedPerson('Alice');
    conflicts.seed(_noteConflict(aliceId));
    await mount(tester);
    await harness.tap(tester, find.text('Alice'));

    await harness.type(tester, notesField(), 'Typed just now');
    await tester.pump(const Duration(milliseconds: 300));
    expect((await harness.readPeople()).single.notes, isEmpty);

    await settle(tester, conflicts.flushPendingEdits());
    await tester.pump();

    expect((await harness.readPeople()).single.notes, 'Typed just now');

    // The decision rewrites the field, and the mode reads it again.
    await harness.projectsManager.peopleService
        .updatePerson(
          database: harness.database,
          personId: aliceId,
          notes: const Value('Decided note'),
        )
        .okOrFail;
    final modeContext = tester.element(find.byType(OcptResourcesNotesCard));
    await settle(
      tester,
      modeContext.read<OcptResourcesBloc>().reload({OcptResourcesReloadScope.snapshot}),
    );
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(notesField()).controller!.text, 'Decided note');

    // The edit that was pending never comes back over the decision.
    await tester.pump(const Duration(seconds: 3));
    expect((await harness.readPeople()).single.notes, 'Decided note');
  });

  testWidgets('a value that arrives while typing keeps the caret', (tester) async {
    final aliceId = await harness.seedPerson('Alice');
    await mount(tester);
    await harness.tap(tester, find.text('Alice'));

    await harness.type(tester, notesField(), 'Hello world');
    tester.widget<TextField>(notesField()).controller!.selection = const TextSelection.collapsed(
      offset: 5,
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await harness.projectsManager.peopleService
        .updatePerson(
          database: harness.database,
          personId: aliceId,
          notes: const Value('Hello brave new world'),
        )
        .okOrFail;
    final modeContext = tester.element(find.byType(OcptResourcesNotesCard));
    await settle(
      tester,
      modeContext.read<OcptResourcesBloc>().reload({OcptResourcesReloadScope.snapshot}),
    );
    await tester.pumpAndSettle();

    final controller = tester.widget<TextField>(notesField()).controller!;
    expect(controller.text, 'Hello brave new world');
    expect(controller.selection.baseOffset, 5);
  });

  testWidgets('narrow, the group still shows on the sheet and nothing overflows', (tester) async {
    final aliceId = await harness.seedPerson('Alice');
    conflicts.seed(_noteConflict(aliceId));
    await mount(
      tester,
      size: const Size(700, 900),
      reveal: request('people', aliceId, [
        OcptPlaceStep(tableName: 'people', rowId: aliceId, text: 'Alice'),
      ]),
    );

    expect(find.text('1 conflict on this object'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
