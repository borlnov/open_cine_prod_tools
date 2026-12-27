// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_layer.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_set_element_shape.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_centre_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_floor_plan_canvas_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_paint_layer.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_sequence_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_panel_strip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_shot_leader_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_viewer_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_pager.dart';

import '../../../../../asset_arrivals_test_doubles.dart';
import '../../../../../ocpt_result_expectations.dart';
import 'shot_list_mode_scenarios_test_doubles.dart';

/// Run the tests of the shot list mode when the files of its pictures arrive from another device.
void main() {
  final harness = ShotListScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  const wide = Size(1400, 900);
  const phone = Size(390, 844);

  /// Get the mode bloc of the mounted mode.
  OcptShotListBloc modeBlocOf(WidgetTester tester) =>
      tester.element(find.byType(OcptShotListSequenceBody)).read<OcptShotListBloc>();

  /// Say the files of [kinds] arrived, and let the mode read its data again.
  Future<void> arrive(
    WidgetTester tester,
    ArrivalsSyncManager sync,
    Set<OcptAssetKind> kinds,
  ) async {
    final before = modeBlocOf(tester).state.reloadEpoch;
    sync.arrivals.add(kinds);
    await harness.pumpUntil(tester, () => modeBlocOf(tester).state.reloadEpoch > before);
    expect(modeBlocOf(tester).state.reloadEpoch, greaterThan(before));
  }

  /// Add to [shotId] a panel holding a picture of its own.
  Future<void> seedPanel(WidgetTester tester, String shotId, {int size = 32}) async {
    await tester.runAsync(
      () => harness.projectsManager.storyboardService
          .addPanelWithImage(
            database: harness.database,
            shotId: shotId,
            projectFilePath: harness.projectsManager.currentProject!.path,
            image: testOwnedImage(size: size),
            label: 'frame',
          )
          .valueOrFail,
    );
  }

  /// Seed a shot and a set holding one piece of furniture over an underlay.
  Future<void> seedPlan(WidgetTester tester) async {
    await tester.runAsync(() async {
      await harness.seedShots(1);
      final setId = await harness.seedLinkedSet('KITCHEN');
      await harness.projectsManager.floorPlanService
          .placeSymbol(
            database: harness.database,
            setId: setId,
            sceneId: null,
            shotId: null,
            layer: OcptFloorPlanLayer.set,
            setElementShape: OcptFloorPlanSetElementShape.furniture,
            xM: 0,
            yM: 0,
          )
          .valueOrFail;
      await harness.projectsManager.floorPlanService
          .setSetUnderlay(
            database: harness.database,
            setId: setId,
            projectFilePath: harness.projectsManager.currentProject!.path,
            image: testOwnedImage(),
            label: 'plan',
            xM: 0,
            yM: 0,
            widthM: 6,
            heightM: 4,
          )
          .valueOrFail;
    });
  }

  /// Get the plan as it is drawn.
  OcptFloorPlanPaintLayer drawn(WidgetTester tester) =>
      tester.widget<OcptFloorPlanPaintLayer>(find.byType(OcptFloorPlanPaintLayer));

  /// Tell whether the underlay of the set shown is on this device.
  bool hasUnderlayFile(WidgetTester tester) =>
      modeBlocOf(tester)
          .state
          .floorPlanSnapshot!
          .setsById
          .values
          .single
          .underlayFiles!
          .isImageOnDevice;

  /// Mount the mode on the board, with the shot at [index] picked.
  Future<void> mountBoardOn(WidgetTester tester, int index) async {
    await harness.propertiesManager.shotListLastCentreView.store(OcptShotListCentreView.board);
    await harness.mount(tester);
    await tester.tap(find.byType(OcptStoryboardShotLeaderCard).at(index));
    await tester.pumpAndSettle();
  }

  for (final size in [wide, phone]) {
    final width = size.width.toInt();

    testWidgets('at $width px an arriving underlay keeps the zoom, the pan and the pick', (
      tester,
    ) async {
      final sync = registerArrivalsSyncManager();
      await seedPlan(tester);
      hideOwnedFiles(harness.tempDir);
      await harness.propertiesManager.shotListLastCentreView.store(
        OcptShotListCentreView.floorPlans,
      );
      await harness.mount(tester, size: size);
      expect(hasUnderlayFile(tester), isFalse);

      final centre = tester.getCenter(find.byType(OcptFloorPlanPaintLayer));
      final pointer = TestPointer(1, PointerDeviceKind.mouse)..hover(centre);
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
      await tester.pumpAndSettle();
      if (size == wide) {
        await tester.tapAt(centre);
        await tester.pumpAndSettle();
      }
      final canvas = tester
          .element(find.byType(OcptFloorPlanPaintLayer))
          .read<OcptShotListFloorPlanCanvasBloc>();
      final before = (
        zoom: drawn(tester).zoom,
        pan: drawn(tester).pan,
        setId: modeBlocOf(tester).state.selectedSetId,
        symbolId: canvas.state.selectedFloorPlanSymbolId,
      );
      if (size == wide) {
        expect(before.symbolId, isNotNull);
      }

      restoreOwnedFiles(harness.tempDir);
      await arrive(tester, sync, {OcptAssetKind.floorPlanUnderlay});

      expect(hasUnderlayFile(tester), isTrue);
      expect(drawn(tester).zoom, before.zoom);
      expect(drawn(tester).pan, before.pan);
      expect(modeBlocOf(tester).state.selectedSetId, before.setId);
      expect(canvas.state.selectedFloorPlanSymbolId, before.symbolId);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('an arriving frame keeps the shot, the text being typed and the focus', (
    tester,
  ) async {
    final sync = registerArrivalsSyncManager();
    await tester.runAsync(() async => harness.seedShots(2));
    final shots = (await tester.runAsync(harness.readShotList))!.sequences.first.shots;
    await seedPanel(tester, shots.last.id);
    hideOwnedFiles(harness.tempDir);
    await mountBoardOn(tester, 1);
    await tester.tap(harness.panelCommentField());
    await tester.enterText(harness.panelCommentField(), 'half a sent');
    await tester.pump();
    final shotId = modeBlocOf(tester).state.selectedShotId;

    restoreOwnedFiles(harness.tempDir);
    await arrive(tester, sync, {OcptAssetKind.storyboardPanelImage});

    final state = modeBlocOf(tester).state;
    expect(
      state.storyboardSnapshot!.panelsOfShot(shots.last.id).single.imageFiles!.isImageOnDevice,
      isTrue,
    );
    expect(state.selectedShotId, shotId);
    final field = tester.widget<TextField>(harness.panelCommentField());
    expect(field.controller!.text, 'half a sent');
    expect(
      tester
          .state<EditableTextState>(
            find.descendant(of: harness.panelCommentField(), matching: find.byType(EditableText)),
          )
          .widget
          .focusNode
          .hasFocus,
      isTrue,
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('an arriving frame leaves the full screen viewer on its page', (tester) async {
    final sync = registerArrivalsSyncManager();
    await tester.runAsync(() async => harness.seedShots(2));
    final shots = (await tester.runAsync(harness.readShotList))!.sequences.first.shots;
    await seedPanel(tester, shots.first.id);
    await seedPanel(tester, shots.last.id, size: 40);
    hideOwnedFiles(harness.tempDir);
    await harness.propertiesManager.shotListLastCentreView.store(OcptShotListCentreView.board);
    await harness.mount(tester, size: phone);
    await tester.tap(find.byType(OcptStoryboardPanelFrame).first);
    await tester.pumpAndSettle();
    await tester.fling(find.byType(OcptStoryboardPager), const Offset(-300, 0), 2000);
    await tester.pumpAndSettle();
    final title = find.descendant(
      of: find.byType(OcptStoryboardViewerDialog),
      matching: find.text('1/2 · 1/1'),
    );
    expect(title, findsOneWidget);

    restoreOwnedFiles(harness.tempDir);
    await arrive(tester, sync, {OcptAssetKind.storyboardPanelImage});

    expect(title, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an arriving file lets a running image import land where it was asked', (
    tester,
  ) async {
    final sync = registerArrivalsSyncManager();
    await tester.runAsync(() async => harness.seedShots(2));
    final shots = (await tester.runAsync(harness.readShotList))!.sequences.first.shots;
    await mountBoardOn(tester, 1);
    final picked = Completer<void>();
    harness.fileSelectorManager.gate = picked.future;
    final importFrame = find
        .descendant(
          of: find.byType(OcptStoryboardPanelStrip),
          matching: find.text(harness.trOf(tester).shotListBoardNoPanelYetHint),
        )
        .last;
    await tester.tap(importFrame);
    await tester.pump();

    await arrive(tester, sync, {OcptAssetKind.storyboardPanelImage});
    picked.complete();
    await harness.pumpUntil(
      tester,
      () => modeBlocOf(tester).state.storyboardSnapshot!.panelsOfShot(shots.last.id).isNotEmpty,
    );

    final panel = modeBlocOf(tester).state.storyboardSnapshot!.panelsOfShot(shots.last.id).single;
    expect(panel.imageFiles!.isImageOnDevice, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an on-set photo arriving reads nothing again', (tester) async {
    final sync = registerArrivalsSyncManager();
    await tester.runAsync(() async => harness.seedShots(1));
    await harness.mount(tester);
    final before = modeBlocOf(tester).state.reloadEpoch;

    sync.arrivals.add({OcptAssetKind.onSetPhoto});
    await tester.pumpAndSettle();

    expect(modeBlocOf(tester).state.reloadEpoch, before);
  });
}
