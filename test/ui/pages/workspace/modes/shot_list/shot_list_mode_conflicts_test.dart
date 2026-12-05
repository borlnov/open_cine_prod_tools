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
import 'package:open_cine_prod_tools/types/ocpt_shot_list_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_sequence_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_row_mark.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';

import '../../../../../ocpt_result_expectations.dart';
import '../../widgets/ocpt_conflicts_test_doubles.dart';
import 'shot_list_mode_scenarios_test_doubles.dart';

/// Run the tests of what the shot list shows of the conflicts.
void main() {
  final harness = ShotListScenarioHarness();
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

  /// Build the places of the shot [shotId] of the scene [sceneId], and of a panel of that shot.
  Map<String, OcptObjectPlace> placesOf(
    String sceneId,
    String shotId, {
    bool isShotDeleted = false,
  }) {
    final steps = [
      OcptPlaceStep(tableName: 'scenes', rowId: sceneId, text: '1'),
      OcptPlaceStep(tableName: 'shots', rowId: shotId, text: '1/1', isDeleted: isShotDeleted),
    ];

    return {
      'shots/$shotId': OcptObjectPlace(tableName: 'shots', rowId: shotId, steps: steps),
      'storyboard_panels/panel-1': OcptObjectPlace(
        tableName: 'storyboard_panels',
        rowId: 'panel-1',
        steps: [
          ...steps,
          const OcptPlaceStep(tableName: 'storyboard_panels', rowId: 'panel-1', number: 0),
        ],
      ),
    };
  }

  /// Mount the mode over the conflicts of the test.
  Future<void> mount(
    WidgetTester tester, {
    OcptObjectRevealRequest? reveal,
    Size size = const Size(1400, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      harness.wrap(
        BlocProvider<OcptConflictsBloc>.value(
          value: conflicts,
          child: OcptShotListMode(objectRevealRequest: reveal),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Build a request to bring the shot [shotId] of [sceneId] into view.
  OcptObjectRevealRequest request(String sceneId, String shotId, {bool isShotDeleted = false}) =>
      OcptObjectRevealRequest(
        request: OcptConflictGoToRequest(
          tableName: 'shots',
          rowId: shotId,
          conflictId: 'c1',
          mode: OcptWorkspaceMode.shotList,
          steps: placesOf(sceneId, shotId, isShotDeleted: isShotDeleted)['shots/$shotId']!.steps,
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

  testWidgets('a conflict about a shot marks its sequence and its row, and nothing else', (
    tester,
  ) async {
    final shotIds = await harness.seedShots(2);
    final sceneId = (await harness.sceneIds()).first;
    conflicts.seed(
      testConflictsState(
        places: placesOf(sceneId, shotIds.first),
        fieldRows: [testFieldRow(rowId: shotIds.first)],
      ),
    );
    await mount(tester);

    // The sequence and the shot of the tree, and the row of the table of the shot in conflict.
    expect(dots(), 3);
  });

  testWidgets('what a shot holds marks the shot and its sequence', (tester) async {
    final shotIds = await harness.seedShots(2);
    final sceneId = (await harness.sceneIds()).first;
    conflicts.seed(
      testConflictsState(
        places: placesOf(sceneId, shotIds.last),
        fieldRows: [testFieldRow(table: 'storyboard_panels', rowId: 'panel-1', column: 'comment')],
      ),
    );
    await mount(tester);

    expect(dots(), 3);
  });

  testWidgets('going to a shot selects it and shows its group and its tinted field', (
    tester,
  ) async {
    final shotIds = await harness.seedShots(2);
    final sceneId = (await harness.sceneIds()).first;
    conflicts.seed(
      testConflictsState(
        places: placesOf(sceneId, shotIds.last),
        fieldRows: [testFieldRow(rowId: shotIds.last)],
      ),
    );
    await mount(tester, reveal: request(sceneId, shotIds.last));
    final tr = harness.trOf(tester);

    expect(harness.inspectorHeader(tr, '1/2'), findsOneWidget);
    expect(find.text('1 conflict on this object'), findsOneWidget);
    expect(
      tester.element(find.byType(Scaffold)).read<OcptWorkspaceBloc>().state.revealRequest,
      isNull,
    );
  });

  testWidgets('a deleted shot is reached through its sequence', (tester) async {
    await harness.seedShots(1);
    await harness.seedShots(1, sceneIndex: 1);
    final sceneId = (await harness.sceneIds())[1];
    conflicts.seed(testConflictsState(places: placesOf(sceneId, 'gone', isShotDeleted: true)));
    await mount(tester, reveal: request(sceneId, 'gone', isShotDeleted: true));

    expect(tester.takeException(), isNull);
    expect(find.byType(OcptShotListMode), findsOneWidget);
  });

  testWidgets('a read-only preview keeps the group and withholds the actions', (tester) async {
    final shotIds = await harness.seedShots(1);
    final sceneId = (await harness.sceneIds()).first;
    conflicts.seed(
      testConflictsState(
        isReadOnly: true,
        places: placesOf(sceneId, shotIds.first),
        fieldRows: [testFieldRow(rowId: shotIds.first)],
      ),
    );
    await mount(tester, reveal: request(sceneId, shotIds.first));

    expect(find.text('1 conflict on this object'), findsOneWidget);
    expect(find.text('Keep'), findsNothing);
  });

  testWidgets('a decision waits for what was typed, then the field shows the decided value', (
    tester,
  ) async {
    final shotIds = await harness.seedShots(1);
    final sceneId = (await harness.sceneIds()).first;
    conflicts.seed(
      testConflictsState(
        places: placesOf(sceneId, shotIds.first),
        fieldRows: [testFieldRow(rowId: shotIds.first)],
      ),
    );
    await mount(tester, reveal: request(sceneId, shotIds.first));
    final tr = harness.trOf(tester);
    final field = harness.inspectorField(tr.shotListColumnFraming);

    await tester.enterText(field, 'Typed just now');
    await tester.pump(const Duration(milliseconds: 300));
    expect((await harness.readShotList()).sequences.first.shots.first.framing, isEmpty);

    await settle(tester, conflicts.flushPendingEdits());

    expect((await harness.readShotList()).sequences.first.shots.first.framing, 'Typed just now');

    await harness.projectsManager.shotListService
        .updateShot(
          database: harness.database,
          shotId: shotIds.first,
          framing: const Value('Decided framing'),
        )
        .okOrFail;
    final bloc = tester.element(find.byType(OcptShotListSequencePanel)).read<OcptShotListBloc>();
    await settle(tester, bloc.reload({OcptShotListReloadScope.snapshot}));

    expect(tester.widget<TextField>(field).controller!.text, 'Decided framing');

    await tester.pump(const Duration(seconds: 3));
    expect((await harness.readShotList()).sequences.first.shots.first.framing, 'Decided framing');
  });

  testWidgets('narrow, a conflict still shows and nothing overflows', (tester) async {
    final shotIds = await harness.seedShots(1);
    final sceneId = (await harness.sceneIds()).first;
    conflicts.seed(
      testConflictsState(
        places: placesOf(sceneId, shotIds.first),
        fieldRows: [testFieldRow(rowId: shotIds.first)],
      ),
    );
    await mount(tester, size: const Size(700, 900), reveal: request(sceneId, shotIds.first));

    expect(tester.takeException(), isNull);
    expect(find.text('1 conflict on this object'), findsOneWidget);
  });

  testWidgets('a conflict about a deleted panel marks the shot', (tester) async {
    final shotIds = await harness.seedShots(1);
    final sceneId = (await harness.sceneIds()).first;
    final places = placesOf(sceneId, shotIds.first);
    conflicts.seed(
      testConflictsState(
        places: {
          'storyboard_panels/panel-1': OcptObjectPlace(
            tableName: 'storyboard_panels',
            rowId: 'panel-1',
            steps: [
              ...places['shots/${shotIds.first}']!.steps,
              const OcptPlaceStep(
                tableName: 'storyboard_panels',
                rowId: 'panel-1',
                isDeleted: true,
              ),
            ],
          ),
        },
        fieldRows: [
          testFieldRow(
            table: 'storyboard_panels',
            rowId: 'panel-1',
            kind: OcptSyncConflictKind.editVersusDelete,
          ),
        ],
      ),
    );
    await mount(tester);

    expect(dots(), 3);
  });
}
