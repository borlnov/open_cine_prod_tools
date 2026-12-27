// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_centre_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_storyboard_panel_size.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_project_versions_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_storyboard_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_inspector_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_read_only_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_sequence_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_compact_board.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_panel_size_menu.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_panel_strip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_panels_group.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_viewer_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_pager.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_storyboard_picture.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_view_switch.dart';

import '../../../../../ocpt_result_expectations.dart';
import '../../../../../on_set_photo_test_doubles.dart';
import '../../../../../referenced_image_test_doubles.dart';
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
      await testReferencePanelImage(
        database: harness.database,
        panelId: panelId,
        path: "/frames/a.png",
      );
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
    await testReferencePanelImage(
      database: harness.database,
      panelId: back.first,
      path: "/frames/a.png",
    );
    bloc.add(
      OcptShotListPanelReplaceRequestedEvent(
        panelId: back.last,
        fileTypeLabel: tr.shotListBoardImageFileTypeLabel,
      ),
    );
    await testPumpUntil(
      tester,
      () => find
          .descendant(of: viewer, matching: find.byType(OcptStoryboardPicture))
          .evaluate()
          .isNotEmpty,
    );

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

  testWidgets("a wide window keeps the view switch and its own board", (tester) async {
    await harness.propertiesManager.shotListLastCentreView.store(OcptShotListCentreView.board);
    await harness.seedShots(1);
    await harness.mount(tester);

    expect(find.byType(OcptViewSwitch<OcptShotListCentreView>), findsOneWidget);
    expect(find.byType(OcptStoryboardPanelStrip), findsOneWidget);
    expect(board, findsNothing);
  });
}
