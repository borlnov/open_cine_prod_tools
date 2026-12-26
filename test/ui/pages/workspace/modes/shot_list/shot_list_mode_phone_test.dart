// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/gestures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_layer.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_set_element_shape.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_centre_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_storyboard_panel_size.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_project_versions_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_floor_plan_canvas_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_floor_plan_sets_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_storyboard_bloc.dart';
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
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_sequence_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_compact_board.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_panel_size_menu.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_panel_strip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_panels_group.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_viewer_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_sheet.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_pager.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_picture.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_view_switch.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'shot_list_mode_scenarios_test_doubles.dart';

/// Run the tests of the shot list mode on a phone.
void main() {
  final harness = ShotListScenarioHarness();
  // The table's own trailing controls overflow the test font on a narrower phone.
  const phone = Size(600, 960);
  final panel = find.byType(OcptShotListSequencePanel);
  final sheet = find.byKey(const Key("workspace-sheet"));

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Tap [target] and settle.
  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  /// Open the list drawer from the toolbar.
  Future<void> openList(WidgetTester tester) =>
      tap(tester, find.byTooltip(harness.trOf(tester).workspaceToggleLeftDockTooltip));

  testWidgets("a sequence picked in the list shows its table", (tester) async {
    await harness.mount(tester, size: phone);
    await openList(tester);

    await tap(tester, harness.sequenceEntry("EXT. GARDEN - NIGHT"));

    expect(tester.takeException(), isNull);
    expect(panel, findsNothing);
  });

  testWidgets("a shot picked in the list shows its inspector", (tester) async {
    await harness.seedShots(2);
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);
    await openList(tester);

    await tap(tester, find.descendant(of: panel, matching: find.text("1/2")));

    expect(panel, findsNothing);
    expect(find.byType(OcptShotListInspectorDock), findsOneWidget);
    expect(harness.inspectorHeader(tr, "1/2"), findsOneWidget);
  });

  testWidgets("a shot created from the list shows its inspector", (tester) async {
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);
    await openList(tester);

    await tap(tester, find.descendant(of: panel, matching: find.text(tr.shotListAddAction)));
    await tap(tester, find.byKey(const ValueKey("shot-list-add-shot-entry")));

    expect(panel, findsNothing);
    expect(find.byType(OcptShotListInspectorDock), findsOneWidget);
    expect((await harness.readShotList()).sequences.first.shotCount, 1);
  });

  testWidgets("a shot pressed opens a half sheet, which the next one updates in place", (
    tester,
  ) async {
    await harness.seedShots(2);
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);

    await harness.tapRow(tester, 0);
    final top = tester.getTopLeft(sheet).dy;
    expect(harness.inspectorHeader(tr, "1/1"), findsOneWidget);
    // Half of the row under the toolbar.
    expect(tester.getSize(sheet).height, lessThan(phone.height / 2));

    await harness.tapRow(tester, 1);

    expect(harness.inspectorHeader(tr, "1/2"), findsOneWidget);
    expect(tester.getTopLeft(sheet).dy, top);
    expect(tester.takeException(), isNull);
  });

  testWidgets("what was typed in the sheet is saved when it is dragged shut", (tester) async {
    await harness.seedShots(1);
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);
    await harness.tapRow(tester, 0);
    await harness.scrollInspectorTo(tester, harness.inspectorField(tr.shotListColumnFraming));
    await harness.typeIntoInspector(tester, tr.shotListColumnFraming, "Wide shot");
    await tester.pumpAndSettle();

    await tester.fling(find.byKey(const Key("workspace-sheet-handle")), const Offset(0, 600), 2000);
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    await harness.unmount(tester);

    expect((await harness.readShotList()).sequences.first.shots.single.framing, "Wide shot");
  });

  /// The narrow surfaces the board is read on: a phone, then a window wider than one.
  const narrowSizes = [Size(390, 844), Size(700, 900)];
  final viewer = find.byType(OcptStoryboardViewerDialog);
  final board = find.byType(OcptStoryboardCompactBoard);

  /// Give the shot [shotId] one more panel, with an image unless [hasImage] is false, and return
  /// its id.
  Future<String> seedPanel(String shotId, {bool hasImage = true}) async {
    final service = harness.projectsManager.storyboardService;
    final panelId = (await service
        .addPanel(database: harness.database, shotId: shotId)
        .maybeValueOrFail)!;
    if (hasImage) {
      await service
          .replacePanelImage(database: harness.database, panelId: panelId, path: "/frames/a.png")
          .okOrFail;
    }
    return panelId;
  }

  /// Mount the mode on [size], opening on the board.
  Future<void> mountBoard(WidgetTester tester, Size size) async {
    await harness.propertiesManager.shotListLastCentreView.store(OcptShotListCentreView.board);
    await harness.mount(tester, size: size);
  }

  /// Seed two shots holding one image each, then open the board on [size].
  Future<List<String>> mountTwoPictures(WidgetTester tester, Size size) async {
    final shotIds = await harness.seedShots(2);
    for (final shotId in shotIds) {
      await seedPanel(shotId);
    }
    await mountBoard(tester, size);
    return shotIds;
  }

  /// Find the title [title] of the full screen viewer.
  Finder viewerTitle(String title) => find.descendant(of: viewer, matching: find.text(title));

  /// Check that the board on screen offers nothing that writes.
  void expectNothingWrites(WidgetTester tester) {
    final tr = harness.trOf(tester);
    expect(find.text(tr.shotListBoardImportFrameAction), findsNothing);
    expect(find.byTooltip(tr.shotListBoardReplaceImageAction), findsNothing);
    expect(find.byTooltip(tr.shotListBoardDeletePanelAction), findsNothing);
    expect(find.byType(OcptStoryboardPanelSizeMenu), findsNothing);
    expect(find.byType(OcptStoryboardPanelStrip), findsNothing);
    expect(find.text(tr.shotListAddAction), findsNothing);
  }

  for (final size in narrowSizes) {
    group("at ${size.width.toInt()} px", () {
      testWidgets("the view switch offers the three views", (tester) async {
        await mountBoard(tester, size);
        final tr = harness.trOf(tester);

        final viewSwitch = tester.widget<OcptViewSwitch<OcptShotListCentreView>>(
          find.byType(OcptViewSwitch<OcptShotListCentreView>),
        );
        expect(viewSwitch.segments.map((segment) => segment.value), OcptShotListCentreView.values);
        expect(viewSwitch.value, OcptShotListCentreView.board);

        await harness.switchView(tester, tr.shotListFloorPlanSegmentLabel);

        expect(find.text(tr.shotListFloorPlanCompactEmptyHint), findsOneWidget);
        expect(board, findsNothing);
        expect(find.text(tr.shotListAddAction), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets("the board only reads, and a shot with no panel says so", (tester) async {
        final shotIds = await harness.seedShots(2);
        await seedPanel(shotIds.first);
        await mountBoard(tester, size);
        final tr = harness.trOf(tester);

        expect(board, findsOneWidget);
        expect(find.byType(OcptStoryboardPanelFrame), findsOneWidget);
        expect(
          tester.getSize(find.byType(OcptStoryboardPanelFrame)).height,
          greaterThan(OcptStoryboardPanelSize.small.height),
        );
        expect(find.text(tr.shotListBoardNoPanelYetHint), findsOneWidget);
        expectNothingWrites(tester);
        expect(tester.takeException(), isNull);
      });

      testWidgets("pressing a header opens the inspector, with no group of panels", (tester) async {
        await mountTwoPictures(tester, size);
        final tr = harness.trOf(tester);
        final header = find.byKey(const ValueKey("shot-list-compact-board-header-1/1"));
        expect(tester.getSize(header).height, greaterThanOrEqualTo(48));

        await tap(tester, header);

        expect(harness.inspectorHeader(tr, "1/1"), findsOneWidget);
        expect(find.byType(OcptStoryboardPanelsGroup), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets("an image opens full screen, swipes through the sequence and closes on back", (
        tester,
      ) async {
        await mountTwoPictures(tester, size);

        await tap(tester, find.byType(OcptStoryboardPanelFrame).at(1));

        expect(viewerTitle("1/2 · 1/1"), findsOneWidget);
        await tester.fling(find.byType(OcptStoryboardPager), const Offset(300, 0), 2000);
        await tester.pumpAndSettle();
        expect(viewerTitle("1/1 · 1/1"), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(viewer, findsNothing);
        expect(board, findsOneWidget);
      });
    });
  }

  testWidgets("the close button of the viewer closes it", (tester) async {
    await mountTwoPictures(tester, narrowSizes.first);
    await tap(tester, find.byType(OcptStoryboardPanelFrame).first);

    await tap(tester, find.descendant(of: viewer, matching: find.byIcon(Icons.close)));

    expect(viewer, findsNothing);
  });

  testWidgets("a panel with no image is no page and takes no tap", (tester) async {
    final shotId = (await harness.seedShots(1)).single;
    await seedPanel(shotId, hasImage: false);
    await seedPanel(shotId);
    await mountBoard(tester, narrowSizes.first);

    await tap(tester, find.byType(OcptStoryboardPanelFrame).first);
    expect(viewer, findsNothing);

    final second = find.byType(OcptStoryboardPanelFrame).at(1);
    expect(find.descendant(of: second, matching: find.text("2/2")), findsOneWidget);
    await tap(tester, second);
    expect(viewerTitle("1/1 · 2/2"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("the viewer follows a panel deleted while it is open", (tester) async {
    final shotIds = await harness.seedShots(2);
    await seedPanel(shotIds.first);
    final panelId = await seedPanel(shotIds.last);
    await mountBoard(tester, narrowSizes.first);
    await tap(tester, find.byType(OcptStoryboardPanelFrame).at(1));
    expect(viewerTitle("1/2 · 1/1"), findsOneWidget);

    tester
        .element(board)
        .read<OcptShotListStoryboardBloc>()
        .add(OcptShotListPanelDeletionRequestedEvent(panelId: panelId));
    await tester.pumpAndSettle();

    expect(viewerTitle("1/1 · 1/1"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("the viewer says so once its last image is deleted, and still closes", (
    tester,
  ) async {
    final shotId = (await harness.seedShots(1)).single;
    final panelId = await seedPanel(shotId);
    await mountBoard(tester, narrowSizes.first);
    final tr = harness.trOf(tester);
    await tap(tester, find.byType(OcptStoryboardPanelFrame));

    tester
        .element(board)
        .read<OcptShotListStoryboardBloc>()
        .add(OcptShotListPanelDeletionRequestedEvent(panelId: panelId));
    await tester.pumpAndSettle();

    final hint = find.descendant(of: viewer, matching: find.text(tr.shotListBoardNoPanelYetHint));
    expect(hint, findsOneWidget);
    expect(tester.getCenter(hint).dx, closeTo(narrowSizes.first.width / 2, 1));
    expect(tester.takeException(), isNull);

    await tap(tester, find.descendant(of: viewer, matching: find.byIcon(Icons.close)));
    expect(viewer, findsNothing);
  });

  testWidgets("the viewer's title names its image again once images come back", (tester) async {
    final shotIds = await harness.seedShots(2);
    final gone = <String>[];
    final back = <String>[];
    for (final shotId in shotIds) {
      gone.add(await seedPanel(shotId));
      back.add(await seedPanel(shotId, hasImage: false));
    }
    await mountBoard(tester, narrowSizes.first);
    final tr = harness.trOf(tester);
    await tap(tester, find.byType(OcptStoryboardPanelFrame).first);
    await tester.fling(find.byType(OcptStoryboardPager), const Offset(-300, 0), 2000);
    await tester.pumpAndSettle();
    expect(viewerTitle("1/2 · 1/2"), findsOneWidget);
    final bloc = tester.element(board).read<OcptShotListStoryboardBloc>();

    // Both go in one reload, then both come back in one, as a merge of a peer's work would do.
    final service = harness.projectsManager.storyboardService;
    await service.deletePanel(database: harness.database, panelId: gone.first).okOrFail;
    bloc.add(OcptShotListPanelDeletionRequestedEvent(panelId: gone.last));
    await tester.pumpAndSettle();
    await service
        .replacePanelImage(database: harness.database, panelId: back.first, path: "/frames/a.png")
        .okOrFail;
    bloc.add(
      OcptShotListPanelReplaceRequestedEvent(
        panelId: back.last,
        fileTypeLabel: tr.shotListBoardImageFileTypeLabel,
      ),
    );
    await tester.pumpAndSettle();

    final shown = tester.widget<OcptStoryboardPicture>(
      find.descendant(of: viewer, matching: find.byType(OcptStoryboardPicture)),
    );
    expect(viewerTitle(shown.panel.id == back.first ? "1/1 · 1/1" : "1/2 · 1/1"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("the highlight of a header is painted inside the board, which clips it", (
    tester,
  ) async {
    await harness.seedShots(20);
    await mountBoard(tester, narrowSizes.last);
    final header = find.byKey(const ValueKey("shot-list-compact-board-header-1/1"));
    await tap(tester, header);
    tester.element(board).read<OcptShotListBloc>().add(const OcptShotListRightDockClosedEvent());
    await tester.pumpAndSettle();

    final list = find.descendant(of: board, matching: find.byType(Scrollable)).first;
    tester.state<ScrollableState>(list).position.jumpTo(60);
    await tester.pumpAndSettle();

    // An `Ink` paints on the nearest `Material`, which must be one the list clips.
    final viewport = tester.renderObject(
      find.descendant(of: board, matching: find.byType(Viewport)),
    );
    final ink = find.descendant(of: header, matching: find.byType(Ink));
    RenderObject? ancestor = Material.of(tester.element(ink)) as RenderObject;
    while (ancestor != null && ancestor != viewport) {
      ancestor = ancestor.parent;
    }
    expect(ancestor, viewport);
    expect(tester.takeException(), isNull);
  });

  testWidgets("a shot brought into view is scrolled to on the board", (tester) async {
    final shotIds = await harness.seedShots(20);
    final sceneId = (await harness.sceneIds()).first;
    await harness.propertiesManager.shotListLastCentreView.store(OcptShotListCentreView.board);
    tester.view.physicalSize = narrowSizes.last;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      harness.wrap(
        OcptShotListMode(
          objectRevealRequest: OcptObjectRevealRequest(
            request: OcptConflictGoToRequest(
              tableName: "shots",
              rowId: shotIds.last,
              conflictId: "conflict",
              mode: OcptWorkspaceMode.shotList,
              steps: [
                OcptPlaceStep(tableName: "scenes", rowId: sceneId),
                OcptPlaceStep(tableName: "shots", rowId: shotIds.last),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final header = find.byKey(const ValueKey("shot-list-compact-board-header-1/20"));
    expect(header, findsOneWidget);
    expect(tester.getRect(board).contains(tester.getCenter(header)), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets("a previewed version reads the same way", (tester) async {
    final shotId = (await harness.seedShots(1)).single;
    await seedPanel(shotId);
    final version = await harness.projectsManager.createProjectVersion(name: "v1", note: "");
    await mountBoard(tester, narrowSizes.first);

    tester
        .element(board)
        .read<OcptShotListBloc>()
        .add(OcptProjectVersionPreviewRequestedEvent(versionId: version.value!.id));
    await harness.pumpUntil(
      tester,
      () => harness.isShown(find.byType(OcptShotListReadOnlyBanner)) && harness.isShown(board),
    );

    expect(find.byType(OcptShotListReadOnlyBanner), findsOneWidget);
    expectNothingWrites(tester);
    await tap(tester, find.byType(OcptStoryboardPanelFrame));
    expect(viewerTitle("1/1 · 1/1"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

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

  testWidgets("View left open while the window widens still closes", (tester) async {
    await seedPlan();
    await mountPlans(tester);
    final tr = harness.trOf(tester);
    await openViewOptions(tester);

    tester.view.physicalSize = const Size(1400, 900);
    await tester.pumpAndSettle();
    final toggle = find.descendant(
      of: viewOptions.last,
      matching: find.text(tr.shotListFloorPlanFieldOfViewToggleLabel),
    );
    await tester.ensureVisible(toggle);
    await tap(tester, toggle);
    await tap(tester, find.text(tr.shotListFloorPlanViewOptionsCloseAction));

    expect(find.byType(OcptFloorPlanViewOptionsDialog), findsNothing);
    expect(find.byType(OcptFloorPlanView), findsOneWidget);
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

  testWidgets("a wide window keeps the view switch and its own board", (tester) async {
    await harness.propertiesManager.shotListLastCentreView.store(OcptShotListCentreView.board);
    await harness.seedShots(1);
    await harness.mount(tester);

    expect(find.byType(OcptViewSwitch<OcptShotListCentreView>), findsOneWidget);
    expect(find.byType(OcptStoryboardPanelStrip), findsOneWidget);
    expect(board, findsNothing);
  });
}
