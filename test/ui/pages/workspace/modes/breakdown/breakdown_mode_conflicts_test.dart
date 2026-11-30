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
import 'package:open_cine_prod_tools/types/ocpt_breakdown_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/breakdown_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/breakdown_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_scene_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_row_mark.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

import '../../../../../ocpt_result_expectations.dart';
import '../../widgets/ocpt_conflicts_test_doubles.dart';
import 'breakdown_mode_scenarios_test_doubles.dart';

/// Run the tests of what the breakdown shows of the conflicts.
void main() {
  final harness = BreakdownScenarioHarness();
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

  /// Build the place of the row `sb-1` of the breakdown of the scene [sceneId].
  Map<String, OcptObjectPlace> placesOf(String sceneId, {bool isSceneDeleted = false}) => {
    'scene_breakdowns/sb-1': OcptObjectPlace(
      tableName: 'scene_breakdowns',
      rowId: 'sb-1',
      steps: [
        OcptPlaceStep(tableName: 'scenes', rowId: sceneId, text: '1', isDeleted: isSceneDeleted),
        const OcptPlaceStep(tableName: 'scene_breakdowns', rowId: 'sb-1'),
      ],
    ),
  };

  /// Build the open conflict about the notes of the breakdown of the scene.
  OcptConflictsState notesConflict(String sceneId, {bool isReadOnly = false}) => testConflictsState(
    isReadOnly: isReadOnly,
    places: placesOf(sceneId),
    fieldRows: [
      testFieldRow(
        table: 'scene_breakdowns',
        rowId: 'sb-1',
        column: 'notes',
        mode: OcptWorkspaceMode.breakdown,
      ),
    ],
  );

  /// Build a request to bring the scene [sceneId] into view, through its breakdown row.
  OcptObjectRevealRequest request(String sceneId, {bool isSceneDeleted = false}) =>
      OcptObjectRevealRequest(
        request: OcptConflictGoToRequest(
          tableName: 'scene_breakdowns',
          rowId: 'sb-1',
          conflictId: 'c1',
          mode: OcptWorkspaceMode.breakdown,
          steps: placesOf(sceneId, isSceneDeleted: isSceneDeleted)['scene_breakdowns/sb-1']!.steps,
        ),
      );

  /// Mount the mode over the conflicts of the test.
  Future<void> mount(
    WidgetTester tester, {
    OcptObjectRevealRequest? reveal,
    Size size = const Size(1800, 1400),
  }) => harness.mount(
    tester,
    size: size,
    mode: BlocProvider<OcptConflictsBloc>.value(
      value: conflicts,
      child: OcptBreakdownMode(objectRevealRequest: reveal),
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

  testWidgets('a conflict about what a scene holds marks the scene of the list and its heading', (
    tester,
  ) async {
    await harness.seedElement('Ladder');
    final sceneId = (await harness.readScenes()).first.id;
    conflicts.seed(notesConflict(sceneId));
    await mount(tester);

    expect(dots(), 2);
  });

  testWidgets('going to a scene selects it, shows its group and tints its notes', (tester) async {
    final sceneId = (await harness.readScenes()).first.id;
    conflicts.seed(notesConflict(sceneId));
    await mount(tester, reveal: request(sceneId));
    final tr = harness.trOf(tester);
    final notes = harness.fieldLabelled(tr.breakdownSceneNotesLabel);

    expect(find.text('1 conflict on this object or what it holds'), findsOneWidget);
    final context = tester.element(notes);
    expect(Theme.of(context).inputDecorationTheme.labelStyle?.color, ocptWarningColor(context));
    expect(harness.workspaceBlocOf(tester).state.revealRequest, isNull);
  });

  testWidgets('a scene nobody holds is ignored', (tester) async {
    await mount(tester, reveal: request('gone', isSceneDeleted: true));

    expect(tester.takeException(), isNull);
    expect(find.byType(OcptBreakdownMode), findsOneWidget);
  });

  testWidgets('a deleted breakdown row marks the scene, and stays out of its group', (
    tester,
  ) async {
    final sceneId = (await harness.readScenes()).first.id;
    conflicts.seed(
      testConflictsState(
        places: placesOf(sceneId),
        fieldRows: [
          testFieldRow(
            table: 'scene_breakdowns',
            rowId: 'sb-1',
            kind: OcptSyncConflictKind.editVersusDelete,
            mode: OcptWorkspaceMode.breakdown,
          ),
        ],
      ),
    );
    await mount(tester, reveal: request(sceneId));

    expect(dots(), 2);
    expect(find.textContaining('conflict on this object'), findsNothing);
  });

  testWidgets('a read-only preview keeps the group and withholds the actions', (tester) async {
    final sceneId = (await harness.readScenes()).first.id;
    conflicts.seed(notesConflict(sceneId, isReadOnly: true));
    await mount(tester, reveal: request(sceneId));

    expect(find.text('1 conflict on this object or what it holds'), findsOneWidget);
    expect(find.text('Keep'), findsNothing);
  });

  testWidgets('a decision waits for what was typed, then the field shows the decided value', (
    tester,
  ) async {
    final sceneId = (await harness.readScenes()).first.id;
    conflicts.seed(notesConflict(sceneId));
    await mount(tester, reveal: request(sceneId));
    final tr = harness.trOf(tester);
    final notes = harness.fieldLabelled(tr.breakdownSceneNotesLabel);

    await tester.enterText(notes, 'Typed just now');
    await tester.pump(const Duration(milliseconds: 300));
    expect(await harness.readSceneNotes(0), isEmpty);

    await settle(tester, conflicts.flushPendingEdits());

    expect(await harness.readSceneNotes(0), 'Typed just now');

    await harness.projectsManager.breakdownService
        .updateSceneBreakdown(
          database: harness.database,
          sceneId: sceneId,
          notes: const Value('Decided notes'),
        )
        .okOrFail;
    final bloc = tester.element(find.byType(OcptBreakdownScenePanel)).read<OcptBreakdownBloc>();
    await settle(tester, bloc.reload({OcptBreakdownReloadScope.snapshot}));

    expect(tester.widget<TextField>(notes).controller!.text, 'Decided notes');

    await tester.pump(const Duration(seconds: 3));
    expect(await harness.readSceneNotes(0), 'Decided notes');
  });

  testWidgets('narrow, the group still shows and nothing overflows', (tester) async {
    final sceneId = (await harness.readScenes()).first.id;
    conflicts.seed(notesConflict(sceneId));
    await mount(tester, size: const Size(700, 1200), reveal: request(sceneId));

    expect(tester.takeException(), isNull);
  });
}
