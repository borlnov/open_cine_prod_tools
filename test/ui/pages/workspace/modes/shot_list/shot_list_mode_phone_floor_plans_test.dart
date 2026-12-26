// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/gestures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_layer.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_set_element_shape.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_centre_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_right_dock_tab.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_project_versions_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_floor_plan_canvas_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_floor_plan_sets_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_state_derived.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_compact_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_focus_strip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_paint_layer.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_palette.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_set_gallery.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_set_tabs.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_tool_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_underlay_move_handle.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_underlay_visual.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_view_options.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_view_options_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_inspector_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_read_only_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_sequence_body.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_sheet.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'shot_list_mode_scenarios_test_doubles.dart';

/// Run the tests of the shot list mode's floor plans on a phone.
void main() {
  final harness = ShotListScenarioHarness();
  final sheet = find.byKey(const Key("workspace-sheet"));

  /// The narrow surfaces the plan is read on: a phone, then a window wider than one.
  const narrowSizes = [Size(390, 844), Size(700, 900)];

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Tap [target] and settle.
  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  final compactPlan = find.byType(OcptFloorPlanCompactView);
  final paintLayer = find.byType(OcptFloorPlanPaintLayer);

  /// Give the set [setId] a piece of furniture, shared by every sequence.
  Future<String> seedFurniture(String setId, {double xM = 0}) async => (await harness
      .projectsManager
      .floorPlanService
      .placeSymbol(
        database: harness.database,
        setId: setId,
        sceneId: null,
        shotId: null,
        layer: OcptFloorPlanLayer.set,
        setElementShape: OcptFloorPlanSetElementShape.furniture,
        xM: xM,
        yM: 0,
      )
      .maybeValueOrFail)!;

  /// Seed two shots and a set named `KITCHEN` holding one piece of furniture, returning the set id.
  Future<String> seedPlan() async {
    await harness.seedShots(2);
    final setId = await harness.seedLinkedSet("KITCHEN");
    await seedFurniture(setId);
    return setId;
  }

  /// Mount the mode on [size], opening on the floor plans.
  Future<void> mountPlans(WidgetTester tester, [Size size = const Size(390, 844)]) async {
    await harness.propertiesManager.shotListLastCentreView.store(OcptShotListCentreView.floorPlans);
    await harness.mount(tester, size: size);
  }

  /// Get the plan as it is drawn.
  OcptFloorPlanPaintLayer drawn(WidgetTester tester) =>
      tester.widget<OcptFloorPlanPaintLayer>(paintLayer);

  /// Open the view options.
  Future<void> openViewOptions(WidgetTester tester) => tap(
    tester,
    find.descendant(
      of: compactPlan,
      matching: find.text(harness.trOf(tester).shotListFloorPlanPaletteViewGroupTitle),
    ),
  );

  final viewOptions = find.byType(OcptFloorPlanViewOptions);

  /// Find the eye of the set layer in the view options.
  Finder setLayerEye(IconData icon) =>
      find.descendant(of: viewOptions, matching: find.widgetWithIcon(IconButton, icon)).first;

  /// Check that the floor plans on screen offer nothing that writes.
  void expectNoPlanTool(WidgetTester tester) {
    final tr = harness.trOf(tester);
    expect(find.byType(OcptFloorPlanView), findsNothing);
    expect(find.byType(OcptFloorPlanPalette), findsNothing);
    expect(find.byType(OcptFloorPlanToolBar), findsNothing);
    expect(find.byType(OcptFloorPlanSetTabs), findsNothing);
    expect(find.text(tr.shotListFloorPlanFocusWalkHint), findsNothing);
    expect(find.text(tr.shotListAddAction), findsNothing);
  }

  for (final size in narrowSizes) {
    testWidgets("at ${size.width.toInt()} px the floor plans only read", (tester) async {
      await seedPlan();
      await mountPlans(tester, size);
      final tr = harness.trOf(tester);

      expect(compactPlan, findsOneWidget);
      expect(drawn(tester).sheet.symbols, hasLength(1));
      expect(drawn(tester).selectedSymbolId, isNull);
      expect(find.text("KITCHEN"), findsOneWidget);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      expect(find.byTooltip(tr.shotListFloorPlanRecenterAction), findsOneWidget);
      expectNoPlanTool(tester);
      expect(tester.takeException(), isNull);

      await openViewOptions(tester);

      expect(viewOptions, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets("pinching zooms the plan, without telling the bloc", (tester) async {
    await seedPlan();
    await mountPlans(tester);
    final before = drawn(tester);
    final persisted = tester
        .element(compactPlan)
        .read<OcptShotListFloorPlanSetsBloc>()
        .state
        .floorPlanZoom;
    final centre = tester.getCenter(paintLayer);

    final first = await tester.startGesture(centre - const Offset(30, 0));
    final second = await tester.startGesture(centre + const Offset(30, 0));
    for (var step = 1; step <= 5; step++) {
      await first.moveTo(centre - Offset(30 + step * 10, 0));
      await second.moveTo(centre + Offset(30 + step * 10, 0));
      await tester.pump();
    }
    await first.up();
    await second.up();
    await tester.pumpAndSettle();

    expect(drawn(tester).zoom, greaterThan(before.zoom));
    expect(
      tester.element(compactPlan).read<OcptShotListFloorPlanSetsBloc>().state.floorPlanZoom,
      persisted,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets("a second finger added or lifted does not make the plan jump", (tester) async {
    await seedPlan();
    await mountPlans(tester);
    final start = tester.getCenter(paintLayer) - const Offset(80, 0);
    final first = await tester.startGesture(start);
    await first.moveTo(start + const Offset(40, 0));
    await first.moveTo(start + const Offset(60, 0));
    await tester.pump();

    var before = drawn(tester);
    final second = await tester.startGesture(start + const Offset(160, 0));
    await tester.pump();
    await second.moveBy(const Offset(1, 0));
    await tester.pump();

    expect(drawn(tester).zoom, closeTo(before.zoom, before.zoom * 0.05));
    expect((drawn(tester).pan - before.pan).distance, lessThan(8));

    await second.moveBy(const Offset(20, 0));
    await tester.pump();
    before = drawn(tester);
    await second.up();
    await tester.pump();
    await first.moveBy(const Offset(1, 0));
    await tester.pump();

    expect(drawn(tester).zoom, before.zoom);
    expect((drawn(tester).pan - before.pan).distance, lessThan(8));

    // One finger left pans by what it moves.
    before = drawn(tester);
    await first.moveBy(const Offset(10, 15));
    await tester.pump();
    expect((drawn(tester).pan - before.pan - const Offset(10, 15)).distance, closeTo(0, 1e-9));
    await first.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets("the wheel zooms, and Recentre frames the plan again", (tester) async {
    await seedPlan();
    await mountPlans(tester, narrowSizes.last);
    final framed = drawn(tester);

    final pointer = TestPointer(1, PointerDeviceKind.mouse)..hover(tester.getCenter(paintLayer));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
    await tester.pump();
    expect(drawn(tester).zoom, lessThan(framed.zoom));
    await tester.drag(paintLayer, const Offset(80, 40));
    await tester.pumpAndSettle();

    await tap(tester, find.byTooltip(harness.trOf(tester).shotListFloorPlanRecenterAction));

    expect(drawn(tester).zoom, framed.zoom);
    expect(drawn(tester).pan, framed.pan);
  });

  testWidgets("the plan is framed again when its area changes size", (tester) async {
    // Wide enough for the zoom which frames it to follow the room.
    await seedFurniture(await seedPlan(), xM: 12);
    await mountPlans(tester);
    final framed = drawn(tester);

    tester.view.physicalSize = narrowSizes.last;
    await tester.pumpAndSettle();

    expect(drawn(tester).canvasSize, isNot(framed.canvasSize));
    expect(drawn(tester).zoom, isNot(framed.zoom));
  });

  testWidgets("tapping or dragging a symbol selects and writes nothing", (tester) async {
    await seedPlan();
    await mountPlans(tester);
    final before = (await harness.readFloorPlans()).setsById.values.single.symbols.single;

    await tester.tapAt(tester.getCenter(paintLayer));
    await tester.pumpAndSettle();
    await tester.dragFrom(tester.getCenter(paintLayer), const Offset(60, 40));
    await tester.pumpAndSettle();

    expect(
      tester
          .element(compactPlan)
          .read<OcptShotListFloorPlanCanvasBloc>()
          .state
          .selectedFloorPlanSymbolId,
      isNull,
    );
    expect(drawn(tester).selectedSymbolId, isNull);
    final after = (await harness.readFloorPlans()).setsById.values.single.symbols.single;
    expect((after.xM, after.yM), (before.xM, before.yM));
    expect(tester.takeException(), isNull);
  });

  testWidgets("View hides a layer from the plan, and follows it", (tester) async {
    await seedPlan();
    await mountPlans(tester);
    final tr = harness.trOf(tester);

    await openViewOptions(tester);
    expect(find.byType(OcptPopupSheet), findsOneWidget);
    expect(find.text(tr.shotListFloorPlanMetricsToggleLabel), findsNothing);
    expect(find.byTooltip(tr.shotListFloorPlanClearUnderlayAction), findsNothing);

    await tap(tester, setLayerEye(Icons.visibility_outlined));

    expect(drawn(tester).sheet.symbols, isEmpty);
    expect(setLayerEye(Icons.visibility_off_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tap(tester, find.text(tr.shotListFloorPlanViewOptionsCloseAction));
    expect(viewOptions, findsNothing);
  });

  testWidgets("View turns the field of view off", (tester) async {
    final shotId = (await harness.seedShots(1)).single;
    final setId = await harness.seedLinkedSet("KITCHEN");
    await harness.projectsManager.floorPlanService
        .placeSymbol(
          database: harness.database,
          setId: setId,
          sceneId: null,
          shotId: shotId,
          layer: OcptFloorPlanLayer.cameras,
          xM: 0,
          yM: 0,
        )
        .maybeValueOrFail;
    await mountPlans(tester);
    final tr = harness.trOf(tester);
    expect(drawn(tester).sheet.symbols.single.cameraFovWedgeDeg, isNotNull);

    await openViewOptions(tester);
    final toggle = find.widgetWithText(
      CheckboxListTile,
      tr.shotListFloorPlanFieldOfViewToggleLabel,
    );
    await tester.ensureVisible(toggle);
    await tap(tester, toggle);

    expect(drawn(tester).sheet.symbols.single.cameraFovWedgeDeg, isNull);
    expect(tester.widget<CheckboxListTile>(toggle).value, isFalse);
  });

  testWidgets("View closes when the window widens past the narrow view", (tester) async {
    await seedPlan();
    await mountPlans(tester);
    await openViewOptions(tester);

    tester.view.physicalSize = const Size(1400, 900);
    await tester.pumpAndSettle();

    expect(find.byType(OcptFloorPlanViewOptionsDialog), findsNothing);
    expect(find.byType(OcptFloorPlanView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("View stays open while the window stays narrow", (tester) async {
    await seedPlan();
    await mountPlans(tester);
    await openViewOptions(tester);

    tester.view.physicalSize = narrowSizes.last;
    await tester.pumpAndSettle();

    expect(viewOptions, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("a shot chip picks the shot and leaves the dock closed", (tester) async {
    await seedPlan();
    await mountPlans(tester);
    final chip = find.descendant(
      of: find.byType(OcptFloorPlanFocusStrip),
      matching: find.text("1/2"),
    );
    final mode = tester.element(compactPlan).read<OcptShotListBloc>();

    await tap(tester, chip);

    final shots = (await harness.readShotList()).sequences.first.shots;
    expect(mode.state.selectedShotId, shots.last.id);
    expect(mode.state.rightDockTab, isNull);
    expect(find.byType(OcptShotListInspectorDock), findsNothing);
    expect(sheet, findsNothing);

    // A dock already open stays open.
    mode.add(OcptShotListShotSelectedEvent(shotId: shots.first.id));
    await tester.pumpAndSettle();
    mode.add(OcptShotListShotSelectedEvent(shotId: shots.last.id, isInspectorOpened: false));
    await tester.pumpAndSettle();

    expect(mode.state.rightDockTab, OcptShotListRightDockTab.inspector);
    expect(mode.state.selectedShotId, shots.last.id);
  });

  testWidgets("several sets are picked from a menu", (tester) async {
    final kitchenId = await seedPlan();
    final gardenId = await harness.seedLinkedSet("GARDEN");
    await seedFurniture(gardenId);
    await seedFurniture(gardenId, xM: 2);
    await mountPlans(tester);
    final mode = tester.element(compactPlan).read<OcptShotListBloc>();
    final isGardenFirst = mode.state.selectedSetId == gardenId;
    expect(drawn(tester).sheet.symbols, hasLength(isGardenFirst ? 2 : 1));

    await tap(tester, find.byType(PopupMenuButton<String>));
    await tap(tester, find.text(isGardenFirst ? "KITCHEN" : "GARDEN").last);

    expect(mode.state.selectedSetId, isGardenFirst ? kitchenId : gardenId);
    expect(drawn(tester).sheet.symbols, hasLength(isGardenFirst ? 1 : 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets("a sequence with no linked set says so, with no gallery", (tester) async {
    await harness.seedShots(1);
    await mountPlans(tester);
    final tr = harness.trOf(tester);

    expect(find.text(tr.shotListFloorPlanCompactEmptyHint), findsOneWidget);
    expect(find.byType(OcptFloorPlanSetGallery), findsNothing);
    expect(paintLayer, findsNothing);
    expectNoPlanTool(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets("a plan with nothing on it, and an underlay whose file is gone, are shown", (
    tester,
  ) async {
    await harness.seedShots(1);
    final setId = await harness.seedLinkedSet("KITCHEN");
    await mountPlans(tester);
    expect(drawn(tester).sheet.symbols, isEmpty);
    expect(find.byType(OcptFloorPlanUnderlayVisual), findsNothing);
    await harness.unmount(tester);

    await harness.projectsManager.floorPlanService
        .setSetUnderlay(
          database: harness.database,
          setId: setId,
          path: "/nowhere/underlay.png",
          xM: 0,
          yM: 0,
          widthM: 6,
          heightM: 4,
        )
        .okOrFail;
    await mountPlans(tester);

    expect(find.byType(OcptFloorPlanUnderlayVisual), findsOneWidget);
    expect(find.byType(OcptFloorPlanUnderlayMoveHandle), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets("a previewed version reads its plan the same way", (tester) async {
    await seedPlan();
    final version = await harness.projectsManager.createProjectVersion(name: "v1", note: "");
    await mountPlans(tester);

    tester
        .element(compactPlan)
        .read<OcptShotListBloc>()
        .add(OcptProjectVersionPreviewRequestedEvent(versionId: version.value!.id));
    await harness.pumpUntil(
      tester,
      () => harness.isShown(find.byType(OcptShotListReadOnlyBanner)) && harness.isShown(paintLayer),
    );

    expect(drawn(tester).sheet.symbols, hasLength(1));
    expectNoPlanTool(tester);
    await openViewOptions(tester);
    await tap(tester, setLayerEye(Icons.visibility_outlined));
    expect(drawn(tester).sheet.symbols, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets("nothing overflows at 390 px in French, long set names included", (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale("fr")];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await seedPlan();
    await harness.seedLinkedSet("THE VERY LONG NAME OF A SECOND SET OF THE GARDEN");
    await mountPlans(tester);
    final tr = harness.trOf(tester);
    expect(tr.shotListFloorPlanPaletteViewGroupTitle, "Affichage");

    await tap(tester, find.byType(PopupMenuButton<String>));
    await tap(tester, find.text("THE VERY LONG NAME OF A SECOND SET OF THE GARDEN").last);
    await openViewOptions(tester);

    expect(tester.takeException(), isNull);
  });

  testWidgets("a widened window brings the whole editor back", (tester) async {
    await seedPlan();
    await mountPlans(tester);

    tester.view.physicalSize = const Size(1400, 900);
    await tester.pumpAndSettle();

    expect(compactPlan, findsNothing);
    expect(find.byType(OcptFloorPlanView), findsOneWidget);
    expect(find.byType(OcptFloorPlanPalette), findsOneWidget);
    expect(find.byType(OcptFloorPlanToolBar), findsOneWidget);
    expect(find.byType(OcptFloorPlanSetTabs), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  /// Read everything again, as the mode does once another replica's changes were applied.
  Future<void> applySync(WidgetTester tester) async {
    await tester
        .element(find.byType(OcptShotListSequenceBody))
        .read<OcptShotListBloc>()
        .reload(OcptShotListReloadScope.values.toSet());
    await tester.pumpAndSettle();
  }

  /// Get the mode bloc of the mounted mode.
  OcptShotListBloc modeBlocOf(WidgetTester tester) =>
      tester.element(find.byType(OcptShotListSequenceBody)).read<OcptShotListBloc>();

  /// Unlink the set [setId] from the first sequence, straight in the database.
  Future<void> unlinkSet(String setId) async => harness.projectsManager.locationsService
      .removeSceneFromSet(
        database: harness.database,
        sceneId: (await harness.sceneIds()).first,
        setId: setId,
      )
      .okOrFail;

  /// Seed the two sets `KITCHEN`, with one piece of furniture, and `GARDEN`, with two, and return
  /// their ids, the one the mode shows first first.
  Future<List<String>> seedTwoSets(WidgetTester tester, [Size size = const Size(390, 844)]) async {
    final kitchenId = await seedPlan();
    final gardenId = await harness.seedLinkedSet("GARDEN");
    await seedFurniture(gardenId);
    await seedFurniture(gardenId, xM: 2);
    await mountPlans(tester, size);
    return modeBlocOf(tester).state.selectedSetId == kitchenId
        ? [kitchenId, gardenId]
        : [gardenId, kitchenId];
  }

  testWidgets("a set linked on another device is shown once the sync brings it", (tester) async {
    await harness.seedShots(1);
    await mountPlans(tester);
    expect(find.text(harness.trOf(tester).shotListFloorPlanCompactEmptyHint), findsOneWidget);

    final setId = await harness.seedLinkedSet("KITCHEN");
    await seedFurniture(setId);
    await applySync(tester);

    expect(modeBlocOf(tester).state.selectedSetId, setId);
    expect(find.text("KITCHEN"), findsOneWidget);
    expect(drawn(tester).sheet.symbols, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets("the set shown unlinked elsewhere leaves the next one", (tester) async {
    final ids = await seedTwoSets(tester);

    await unlinkSet(ids.first);
    await applySync(tester);

    expect(modeBlocOf(tester).state.selectedSetId, ids.last);
    expect(find.text(harness.trOf(tester).shotListFloorPlanCompactEmptyHint), findsNothing);
    expect(drawn(tester).sheet.setId, ids.last);
    expect(tester.takeException(), isNull);
  });

  testWidgets("the shot selected, once deleted elsewhere, leaves the whole sequence drawn", (
    tester,
  ) async {
    final shotIds = await harness.seedShots(3);
    final setId = await harness.seedLinkedSet("KITCHEN");
    for (final (index, shotId) in shotIds.indexed) {
      await harness.projectsManager.floorPlanService
          .placeSymbol(
            database: harness.database,
            setId: setId,
            sceneId: null,
            shotId: shotId,
            layer: OcptFloorPlanLayer.cameras,
            xM: index.toDouble(),
            yM: 0,
          )
          .maybeValueOrFail;
    }
    await mountPlans(tester);
    modeBlocOf(tester).add(OcptShotListShotSelectedEvent(shotId: shotIds[1]));
    await tester.pumpAndSettle();

    await tester.runAsync(
      () => harness.projectsManager.shotListService
          .deleteShot(database: harness.database, shotId: shotIds[1])
          .okOrFail,
    );
    await applySync(tester);

    expect(modeBlocOf(tester).state.floorPlanFocusShotId, isNull);
    expect(drawn(tester).sheet.symbols, hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets("View follows the next set when the one it shows is unlinked", (tester) async {
    final ids = await seedTwoSets(tester);
    final tr = harness.trOf(tester);
    final count = drawn(tester).sheet.symbols.length;
    await openViewOptions(tester);

    await unlinkSet(ids.first);
    await applySync(tester);

    expect(
      find.descendant(
        of: viewOptions,
        matching: find.text(
          tr.shotListFloorPlanLayerRowWithCountLabel(tr.shotListFloorPlanLayerSetLabel, 3 - count),
        ),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets("a sync keeps the set and the symbol selected on it", (tester) async {
    final ids = await seedTwoSets(tester, const Size(1400, 900));
    final mode = modeBlocOf(tester)..add(OcptShotListSetSelectedEvent(setId: ids.last));
    await tester.pumpAndSettle();
    final symbolId = mode.state.selectedSet!.symbols.first.id;
    final canvas = tester
        .element(find.byType(OcptFloorPlanView))
        .read<OcptShotListFloorPlanCanvasBloc>();
    canvas.add(OcptShotListFloorPlanSymbolSelectedEvent(symbolId: symbolId));
    await tester.pumpAndSettle();
    final selectionEpoch = mode.state.selectionEpoch;

    await applySync(tester);

    expect(mode.state.selectedSetId, ids.last);
    expect(mode.state.selectionEpoch, selectionEpoch);
    expect(canvas.state.selectedFloorPlanSymbolId, symbolId);
  });

  testWidgets("a wide window drops the symbol selected on a set unlinked elsewhere", (
    tester,
  ) async {
    final ids = await seedTwoSets(tester, const Size(1400, 900));
    final mode = modeBlocOf(tester);
    final canvas = tester
        .element(find.byType(OcptFloorPlanView))
        .read<OcptShotListFloorPlanCanvasBloc>();
    canvas.add(
      OcptShotListFloorPlanSymbolSelectedEvent(symbolId: mode.state.selectedSet!.symbols.first.id),
    );
    await tester.pumpAndSettle();

    await unlinkSet(ids.first);
    await applySync(tester);

    expect(mode.state.selectedSetId, ids.last);
    expect(canvas.state.selectedFloorPlanSymbolId, isNull);
    expect(tester.takeException(), isNull);
  });

  /// Turn the wheel by [delta] over [position].
  Future<void> scrollAt(WidgetTester tester, Offset position, Offset delta) async {
    final pointer = TestPointer(1, PointerDeviceKind.mouse)..hover(position);
    await tester.sendEventToBinding(pointer.scroll(delta));
    await tester.pump();
  }

  /// Get the point of the plan drawn under [position], in pixels at zoom 1.
  Offset planPointAt(WidgetTester tester, Offset position) {
    final plan = drawn(tester);
    final local = position - tester.getTopLeft(paintLayer);
    return (local - plan.canvasSize.center(Offset.zero) - plan.pan) / plan.zoom;
  }

  testWidgets("the wheel keeps the point under the pointer where it is", (tester) async {
    await seedPlan();
    await mountPlans(tester);
    final position = tester.getCenter(paintLayer) + const Offset(90, -70);
    final before = planPointAt(tester, position);
    final zoom = drawn(tester).zoom;

    await scrollAt(tester, position, const Offset(0, 100));

    expect(drawn(tester).zoom, closeTo(zoom * 0.92, 1e-9));
    expect((planPointAt(tester, position) - before).distance, closeTo(0, 1e-6));
  });

  testWidgets("a wheel turned sideways does not zoom", (tester) async {
    await seedPlan();
    await mountPlans(tester);
    final zoom = drawn(tester).zoom;

    await scrollAt(tester, tester.getCenter(paintLayer), const Offset(100, 0));

    expect(drawn(tester).zoom, zoom);
  });

  testWidgets("a pinch keeps the point between the fingers where it is", (tester) async {
    await seedPlan();
    await mountPlans(tester);
    final middle = tester.getCenter(paintLayer) + const Offset(40, -90);
    final first = await tester.startGesture(middle - const Offset(100, 0));
    final second = await tester.startGesture(middle + const Offset(100, 0));

    /// Move the fingers to [halfSpan] on each side of the middle.
    Future<void> spread(double halfSpan) async {
      await first.moveTo(middle - Offset(halfSpan, 0));
      await second.moveTo(middle + Offset(halfSpan, 0));
      await tester.pump();
    }

    await spread(80);
    final before = planPointAt(tester, middle);
    final zoom = drawn(tester).zoom;

    await spread(60);
    await spread(40);

    expect(drawn(tester).zoom, lessThan(zoom * 0.6));
    expect((planPointAt(tester, middle) - before).distance, closeTo(0, 1e-6));
    await first.up();
    await second.up();
    await tester.pumpAndSettle();
  });

  testWidgets("a shot with nothing drawn keeps the zoom and the pan", (tester) async {
    final shotIds = await harness.seedShots(2);
    final setId = await harness.seedLinkedSet("KITCHEN");
    await harness.projectsManager.floorPlanService
        .placeSymbol(
          database: harness.database,
          setId: setId,
          sceneId: null,
          shotId: shotIds.first,
          layer: OcptFloorPlanLayer.cameras,
          xM: 1,
          yM: 1,
        )
        .maybeValueOrFail;
    await mountPlans(tester);
    await scrollAt(tester, tester.getCenter(paintLayer), const Offset(0, 100));
    await tester.drag(paintLayer, const Offset(50, 30));
    await tester.pumpAndSettle();
    final left = drawn(tester);

    for (final code in ["1/2", "1/1"]) {
      await tap(
        tester,
        find.descendant(of: find.byType(OcptFloorPlanFocusStrip), matching: find.text(code)),
      );

      expect(drawn(tester).zoom, left.zoom);
      expect(drawn(tester).pan, left.pan);
    }
  });

  testWidgets("the first symbol a set gets is framed, the next ones leave the view", (
    tester,
  ) async {
    await harness.seedShots(1);
    final setId = await harness.seedLinkedSet("KITCHEN");
    await mountPlans(tester);
    final empty = drawn(tester);

    await seedFurniture(setId, xM: 5);
    await applySync(tester);

    expect(drawn(tester).pan, isNot(empty.pan));
    await scrollAt(tester, tester.getCenter(paintLayer), const Offset(0, 100));
    final zoomed = drawn(tester);

    await seedFurniture(setId, xM: -5);
    await applySync(tester);

    expect(drawn(tester).sheet.symbols, hasLength(2));
    expect(drawn(tester).zoom, zoomed.zoom);
    expect(drawn(tester).pan, zoomed.pan);
  });
}
