// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_compact_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_coverage_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_inspector_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_floor_plan_centre.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_help_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_table.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_compact_board.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_storyboard_shot_leader_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_dialog.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'shot_list_mode_scenarios_test_doubles.dart';

/// The size of a window below the compact breakpoint that is no phone.
const _compact = Size(700, 900);

/// Run the tests of the help of the shot list mode: when it opens, and that what its pages say is
/// what the mounted mode does.
void main() {
  final harness = ShotListScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// The dialog of the help, if shown.
  final dialog = find.byType(OcptModeHelpDialog);

  /// Read the modes this device saw the help of, once the real event loop wrote them.
  Future<Set<OcptWorkspaceMode>> seen(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));

    return await harness.propertiesManager.modeHelpSeenModes.loadOrNull() ?? const {};
  }

  /// Let the real event loop go on for a while, to prove that nothing opens.
  Future<void> waitForNothing(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
  }

  /// Read the shots back from the database.
  Future<List<OcptShot>> readShots() async =>
      (await harness.readShotList()).shotsById.values.toList();

  /// Open the right dock, which is where the inspector lives.
  Future<void> openInspector(WidgetTester tester) async {
    await tester.tap(find.byTooltip(harness.trOf(tester).workspaceToggleRightDockTooltip));
    await tester.pumpAndSettle();
  }

  group('the help opens by itself', () {
    testWidgets('once, the first time, and not again at the next opening', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      await harness.mount(tester);
      await harness.pumpUntil(tester, () => dialog.evaluate().isNotEmpty);
      final tr = harness.trOf(tester);

      expect(dialog, findsOneWidget);
      expect(find.text(tr.shotListHelpAddTitle), findsOneWidget);

      await tester.tap(find.text(tr.modeHelpSkipAction));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(await seen(tester), {OcptWorkspaceMode.shotList});

      await harness.mount(tester);
      await waitForNothing(tester);
      expect(dialog, findsNothing);
    });

    testWidgets('not under a read-only preview, which leaves the mode unseen', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      final version = await harness.projectsManager
          .createProjectVersion(name: 'v1', note: '')
          .maybeValueOrFail;
      expect((await harness.projectsManager.previewVersion(version!.id)).status.isSuccess, isTrue);
      await harness.mount(tester);
      await waitForNothing(tester);

      expect(dialog, findsNothing);
      expect(await seen(tester), isEmpty);
    });

    testWidgets('not while the screenplay has no sequence, which leaves the mode unseen', (
      tester,
    ) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      await harness.projectsManager.screenplayService
          .saveScreenplayText(
            database: harness.database,
            screenplayId: harness.screenplayId,
            fountainText: '',
            snapshotReason: OcptSnapshotReason.manual,
          )
          .okOrFail;
      await harness.mount(tester);
      await waitForNothing(tester);

      expect(dialog, findsNothing);
      expect(await seen(tester), isEmpty);
    });

    testWidgets('not when the mode was reached to reveal a set, even once the workspace has '
        'cleared the request', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      await harness.seedShots(1);
      final setId = await harness.seedLinkedSet('KITCHEN');
      final sceneId = (await harness.sceneIds()).first;
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        harness.wrap(
          OcptShotListMode(
            revealRequest: OcptShotListRevealRequest(sceneId: sceneId, setId: setId),
          ),
        ),
      );
      // The workspace takes the request back as soon as the mode has taken it, and builds the mode
      // again without it, which is what the mode sees by the time its loading ends.
      await tester.pumpWidget(harness.wrap(const OcptShotListMode()));
      await harness.pumpUntil(tester, () => harness.isShown(find.byType(OcptShotListTable)));
      await waitForNothing(tester);

      expect(dialog, findsNothing);
      expect(await seen(tester), isEmpty);
    });

    testWidgets('not when the mode was reached from a conflict, even once the workspace has '
        'cleared the request', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      final shotIds = await harness.seedShots(1);
      final sceneId = (await harness.sceneIds()).first;
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        harness.wrap(
          OcptShotListMode(
            objectRevealRequest: OcptObjectRevealRequest(
              request: OcptConflictGoToRequest(
                tableName: 'shots',
                rowId: shotIds.single,
                conflictId: 'c1',
                mode: OcptWorkspaceMode.shotList,
                steps: [
                  OcptPlaceStep(tableName: 'scenes', rowId: sceneId),
                  OcptPlaceStep(tableName: 'shots', rowId: shotIds.single),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(harness.wrap(const OcptShotListMode()));
      await harness.pumpUntil(tester, () => harness.isShown(find.byType(OcptShotListTable)));
      await waitForNothing(tester);

      expect(dialog, findsNothing);
      expect(await seen(tester), isEmpty);
    });

    testWidgets('and the entry of the menu, the first one, opens it again', (tester) async {
      await harness.mount(tester);
      expect(dialog, findsNothing);

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      final tr = harness.trOf(tester);
      final entries = tester.widgetList<PopupMenuItem<void>>(find.byType(PopupMenuItem<void>));
      expect((entries.first.child! as Text).data, tr.modeHelpMenuEntry);

      await tester.tap(find.text(tr.modeHelpMenuEntry));
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
    });
  });

  group('page 1: add a shot', () {
    testWidgets('the add button under the sequences offers a shot or a sound-only take only', (
      tester,
    ) async {
      await harness.mount(tester);
      final tr = harness.trOf(tester);
      expect(await readShots(), isEmpty);

      await tester.tap(find.text(tr.shotListAddAction));
      await tester.pumpAndSettle();
      expect(find.byType(MenuItemButton), findsNWidgets(2));
      expect(find.text(tr.shotListAddShotMenuItem), findsOneWidget);
      expect(find.text(tr.shotListAddSoundOnlyMenuItem), findsOneWidget);

      await tester.tap(find.text(tr.shotListAddShotMenuItem));
      await tester.pumpAndSettle();
      final shots = await readShots();
      expect(shots, hasLength(1));
      expect(shots.single.isSoundOnly, isFalse);
    });

    testWidgets('the sound-only entry adds a take without an image', (tester) async {
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      await tester.tap(find.text(tr.shotListAddAction));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.shotListAddSoundOnlyMenuItem));
      await tester.pumpAndSettle();

      expect((await readShots()).single.isSoundOnly, isTrue);
    });

    testWidgets('a compact window has the same button, floating, with the same two entries', (
      tester,
    ) async {
      await harness.mount(tester, size: _compact);
      final tr = harness.trOf(tester);

      await tester.tap(find.text(tr.shotListAddAction));
      await tester.pumpAndSettle();

      expect(find.byType(MenuItemButton), findsNWidgets(2));
    });
  });

  group('page 2: a row opens the shot', () {
    for (final size in const [Size(1400, 900), _compact]) {
      testWidgets('a press on a row opens the shot in the inspector, at ${size.width}', (
        tester,
      ) async {
        await harness.seedShots(2);
        await harness.mount(tester, size: size);
        final tr = harness.trOf(tester);
        expect(find.byType(OcptShotInspectorPanel), findsNothing);

        final code = tester.widget<OcptShotListRow>(find.byType(OcptShotListRow).at(1)).shot.code;
        await harness.tapRow(tester, 1);

        expect(find.byType(OcptShotInspectorPanel), findsOneWidget);
        expect(harness.inspectorHeader(tr, code), findsOneWidget);
      });
    }

    testWidgets('a press on a row opens the shot again after the drawer was closed, at 700', (
      tester,
    ) async {
      await harness.seedShots(2);
      await harness.mount(tester, size: _compact);
      final tr = harness.trOf(tester);

      await harness.tapRow(tester, 0);
      expect(find.byType(OcptShotInspectorPanel), findsOneWidget);

      // The dimmed area beside the drawer closes it.
      await tester.tapAt(const Offset(30, 500));
      await tester.pumpAndSettle();
      expect(find.byType(OcptShotInspectorPanel), findsNothing);

      final code = tester.widget<OcptShotListRow>(find.byType(OcptShotListRow).at(1)).shot.code;
      await harness.tapRow(tester, 1);
      expect(find.byType(OcptShotInspectorPanel), findsOneWidget);
      expect(harness.inspectorHeader(tr, code), findsOneWidget);

      // The toolbar button closes it as well, and a third press opens it again.
      await tester.tap(find.byTooltip(tr.workspaceToggleRightDockTooltip));
      await tester.pumpAndSettle();
      expect(find.byType(OcptShotInspectorPanel), findsNothing);
      await harness.tapRow(tester, 0);
      expect(find.byType(OcptShotInspectorPanel), findsOneWidget);
    });

    testWidgets('a press on a row opens the shot once the left panel took the drawer and was '
        'closed, at 700', (tester) async {
      await harness.seedShots(2);
      await harness.mount(tester, size: _compact);
      final tr = harness.trOf(tester);

      await harness.tapRow(tester, 0);
      expect(find.byType(OcptShotInspectorPanel), findsOneWidget);

      await tester.tap(find.byTooltip(tr.workspaceToggleLeftDockTooltip));
      await tester.pumpAndSettle();
      expect(find.byType(OcptShotInspectorPanel), findsNothing);

      // The dimmed area beside the left drawer closes it.
      await tester.tapAt(const Offset(690, 500));
      await tester.pumpAndSettle();

      await harness.tapRow(tester, 1);
      expect(find.byType(OcptShotInspectorPanel), findsOneWidget);
    });

    testWidgets('the table itself holds no field to type in', (tester) async {
      await harness.seedShots(2);
      await harness.mount(tester);

      expect(
        find.descendant(of: find.byType(OcptShotListTable), matching: find.byType(EditableText)),
        findsNothing,
      );
    });
  });

  group('page 3: the coverage', () {
    for (final size in const [Size(1400, 900), _compact]) {
      testWidgets('the first word then the last one cover that text, at ${size.width}', (
        tester,
      ) async {
        await harness.seedShots(1);
        await harness.mount(tester, size: size, theme: ocpt_theme.ocptTheme.darkThemeData);
        final tr = harness.trOf(tester);
        await openInspector(tester);
        await harness.scrollInspectorTo(tester, find.text(tr.shotListCoverageSelectAction));
        await tester.tap(find.text(tr.shotListCoverageSelectAction));
        await tester.pumpAndSettle();
        final inDialog = find.byType(OcptShotCoverageDialog);
        expect(inDialog, findsOneWidget);

        await tester.tap(find.descendant(of: inDialog, matching: find.text('SAM ')).first);
        await tester.pumpAndSettle();
        expect((await readShots()).single.coverageRanges, isEmpty);
        await tester.tap(find.descendant(of: inDialog, matching: find.text('enters.')).first);
        await tester.pumpAndSettle();

        final ranges = (await harness.readShotList()).shotsById.values
            .toList()
            .single
            .coverageRanges;
        expect(ranges, hasLength(1));
        expect(ranges.single.endOffset - ranges.single.startOffset, greaterThan(3));
      });
    }
  });

  group('page 3: what a press on a covered word and a sound-only take do', () {
    testWidgets('a press on a word this shot covers removes its range', (tester) async {
      await harness.seedShots(1);
      await harness.mount(tester, theme: ocpt_theme.ocptTheme.darkThemeData);
      final tr = harness.trOf(tester);
      await openInspector(tester);
      await harness.scrollInspectorTo(tester, find.text(tr.shotListCoverageSelectAction));
      await tester.tap(find.text(tr.shotListCoverageSelectAction));
      await tester.pumpAndSettle();
      final inDialog = find.byType(OcptShotCoverageDialog);

      await tester.tap(find.descendant(of: inDialog, matching: find.text('SAM ')).first);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: inDialog, matching: find.text('enters.')).first);
      await tester.pumpAndSettle();
      expect((await readShots()).single.coverageRanges, hasLength(1));

      await tester.tap(find.descendant(of: inDialog, matching: find.text('SAM ')).first);
      await tester.pumpAndSettle();

      expect((await readShots()).single.coverageRanges, isEmpty);
    });

    testWidgets('a sound-only take has no coverage section to press', (tester) async {
      await harness.mount(tester);
      final tr = harness.trOf(tester);
      await tester.tap(find.text(tr.shotListAddAction));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.shotListAddSoundOnlyMenuItem));
      await tester.pumpAndSettle();
      expect((await readShots()).single.isSoundOnly, isTrue);

      await harness.tapRow(tester, 0);

      expect(find.byType(OcptShotInspectorPanel), findsOneWidget);
      expect(find.text(tr.shotListInspectorCoverageSectionTitle), findsNothing);
      expect(find.text(tr.shotListCoverageSelectAction), findsNothing);
    });
  });

  group('the pages follow a window resized with the help open', () {
    testWidgets('a wide window narrowed keeps four pages, with the compact words', (tester) async {
      await harness.seedShots(1);
      await harness.mount(tester);
      final tr = harness.trOf(tester);
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.modeHelpMenuEntry));
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
      expect(
        find.text(
          tr.shotListHelpAddBody(
            tr.shotListAddAction,
            tr.shotListAddShotMenuItem,
            tr.shotListAddSoundOnlyMenuItem,
          ),
        ),
        findsOneWidget,
      );

      tester.view.physicalSize = _compact;
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.text(
          tr.shotListHelpAddCompactBody(
            tr.shotListAddAction,
            tr.shotListAddShotMenuItem,
            tr.shotListAddSoundOnlyMenuItem,
          ),
        ),
        findsOneWidget,
      );
      for (var turn = 0; turn < 3; turn++) {
        await tester.tap(find.text(tr.modeHelpNextAction));
        await tester.pumpAndSettle();
      }
      expect(
        find.text(
          tr.shotListHelpViewsCompactBody(
            tr.shotListBoardBoardSegmentLabel,
            tr.shotListFloorPlanSegmentLabel,
          ),
        ),
        findsOneWidget,
      );
      expect(find.text(tr.modeHelpDoneAction), findsOneWidget);
    });
  });

  group('page 4: the board and the floor plans', () {
    testWidgets('a wide window offers both, and they replace the table', (tester) async {
      await harness.seedShots(1);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      await harness.switchView(tester, tr.shotListBoardBoardSegmentLabel);
      expect(find.byType(OcptStoryboardShotLeaderCard), findsWidgets);
      expect(find.byType(OcptShotListTable), findsNothing);

      await harness.switchView(tester, tr.shotListFloorPlanSegmentLabel);
      expect(find.byType(OcptShotListFloorPlanCentre), findsWidgets);
    });

    testWidgets('a compact window reads both too, and its help has four pages', (tester) async {
      await harness.seedShots(1);
      await harness.mount(tester, size: _compact);
      final tr = harness.trOf(tester);

      expect(find.text(tr.shotListBoardBoardSegmentLabel), findsOneWidget);
      expect(find.text(tr.shotListFloorPlanSegmentLabel), findsOneWidget);
      expect(find.byType(OcptShotListTable), findsOneWidget);
      final context = tester.element(find.byType(OcptShotListTable));
      final pages = ocptShotListHelpPagesOf(context);
      expect(pages, hasLength(4));
      expect(
        pages.last.body,
        tr.shotListHelpViewsCompactBody(
          tr.shotListBoardBoardSegmentLabel,
          tr.shotListFloorPlanSegmentLabel,
        ),
      );

      await harness.switchView(tester, tr.shotListBoardBoardSegmentLabel);
      expect(find.byType(OcptStoryboardCompactBoard), findsOneWidget);

      await harness.switchView(tester, tr.shotListFloorPlanSegmentLabel);
      expect(find.byType(OcptFloorPlanCompactView), findsOneWidget);
    });
  });

  group('the room', () {
    const sizes = <String, Size>{
      'a 360 x 640 phone': Size(360, 640),
      'a window of 700 px': Size(700, 900),
      'a tablet': Size(900, 700),
      'a PC': Size(1400, 900),
    };

    for (final entry in sizes.entries) {
      for (final locale in const [Locale('en', 'GB'), Locale('fr')]) {
        testWidgets('${entry.key}, at the largest text size, holds the pages in $locale', (
          tester,
        ) async {
          tester.view.physicalSize = entry.value;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            MaterialApp(
              theme: ocpt_theme.ocptTheme.darkThemeData,
              locale: locale,
              localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
              supportedLocales: Tr.delegate.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () => OcptModeHelpDialog.show(
                    context,
                    pagesBuilder: ocptShotListHelpPagesOf,
                    isAutomatic: true,
                    onAutomaticChanged: (_) {},
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          );
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();
          final tr = Tr.of(tester.element(find.byType(OcptModeHelpDialog)));
          const pageCount = 4;

          for (var page = 0; page < pageCount; page++) {
            expect(tester.takeException(), isNull);
            final button = find.text(
              page < pageCount - 1 ? tr.modeHelpNextAction : tr.modeHelpDoneAction,
            );
            expect(button, findsOneWidget);
            expect(tester.getBottomLeft(button).dy, lessThanOrEqualTo(entry.value.height));
            if (page < pageCount - 1) {
              await tester.tap(button);
              await tester.pumpAndSettle();
            }
          }
        });
      }
    }
  });
}
