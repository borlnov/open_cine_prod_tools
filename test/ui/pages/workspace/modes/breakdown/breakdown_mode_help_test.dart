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
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_scene_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_target_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/breakdown_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_category_legend.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_help_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_match_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_recap_table.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_scene_inspector.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_script_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_tag_popover.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_dialog.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'breakdown_mode_scenarios_test_doubles.dart';

/// The size of a window below the compact breakpoint that is no phone.
const _compact = Size(700, 900);

/// Run the tests of the help of the breakdown mode: when it opens, and that what its pages say is
/// what the mounted mode does.
void main() {
  final harness = BreakdownScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// The dialog of the help, if shown.
  final dialog = find.byType(OcptModeHelpDialog);

  /// Find [target] inside the script view.
  Finder inScript(Finder target) =>
      find.descendant(of: find.byType(OcptBreakdownScriptView), matching: target);

  /// Find [target] inside the tag popover.
  Finder inPopover(Finder target) =>
      find.descendant(of: find.byType(OcptBreakdownTagPopover), matching: target);

  /// Find [target] inside the category legend.
  Finder inLegend(Finder target) =>
      find.descendant(of: find.byType(OcptBreakdownCategoryLegend), matching: target);

  /// Tell whether the tag popover is on screen.
  bool isPopoverShown() => harness.isShown(find.byType(OcptBreakdownTagPopover));

  /// Click "teapot" of the first scene twice, which is how a single word is tagged.
  Future<void> clickTeapotTwice(WidgetTester tester) async {
    await harness.tap(tester, inScript(find.text("teapot ")).first);
    await harness.tap(tester, inScript(find.text("teapot")));
  }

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

  group('the help opens by itself', () {
    testWidgets('once, the first time, and not again at the next opening', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      await harness.mount(tester);
      await harness.pumpUntil(tester, () => dialog.evaluate().isNotEmpty);
      final tr = harness.trOf(tester);

      expect(dialog, findsOneWidget);
      expect(find.text(tr.breakdownHelpMarkTitle), findsOneWidget);

      await harness.tap(tester, find.text(tr.modeHelpSkipAction));
      expect(dialog, findsNothing);
      expect(await seen(tester), {OcptWorkspaceMode.breakdown});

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

    testWidgets('not while the screenplay has no scene, which leaves the mode unseen', (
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

    testWidgets('not when the mode was reached from a conflict, even once the workspace has '
        'cleared the request', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      tester.view.physicalSize = const Size(1800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        harness.wrap(
          const OcptBreakdownMode(
            objectRevealRequest: OcptObjectRevealRequest(
              request: OcptConflictGoToRequest(
                tableName: 'scene_breakdowns',
                rowId: 'sb-1',
                conflictId: 'c1',
                mode: OcptWorkspaceMode.breakdown,
                steps: [OcptPlaceStep(tableName: 'scenes', rowId: 'unknown')],
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(harness.wrap(const OcptBreakdownMode()));
      await harness.pumpUntil(tester, () => harness.isShown(find.byType(OcptBreakdownScriptView)));
      await waitForNothing(tester);

      expect(dialog, findsNothing);
      expect(await seen(tester), isEmpty);
    });

    testWidgets('and the entry of the menu, the first one, opens it again', (tester) async {
      await harness.mount(tester);
      expect(dialog, findsNothing);

      await harness.tap(tester, find.byIcon(Icons.more_vert));
      final tr = harness.trOf(tester);
      final entries = tester.widgetList<PopupMenuItem<void>>(find.byType(PopupMenuItem<void>));
      expect((entries.first.child! as Text).data, tr.modeHelpMenuEntry);

      await harness.tap(tester, find.text(tr.modeHelpMenuEntry));
      expect(dialog, findsOneWidget);
    });
  });

  group('page 1: the first word, then the last one', () {
    testWidgets('two clicks in the same scene close the passage and open the window', (
      tester,
    ) async {
      await harness.mount(tester);
      await harness.tap(tester, inScript(find.text("old ")));
      expect(isPopoverShown(), isFalse);
      await harness.tap(tester, inScript(find.text("rake.")));

      expect(isPopoverShown(), isTrue);
      expect(inPopover(find.text('"old rake"')), findsOneWidget);
    });

    testWidgets('the same word twice tags that single word', (tester) async {
      await harness.mount(tester);
      await clickTeapotTwice(tester);

      expect(isPopoverShown(), isTrue);
      expect(inPopover(find.text('"teapot"')), findsOneWidget);
    });

    testWidgets('the same two clicks work in a compact window', (tester) async {
      await harness.mount(tester, size: _compact);
      await harness.tap(tester, inScript(find.text("old ")));
      await harness.tap(tester, inScript(find.text("rake.")));

      expect(isPopoverShown(), isTrue);
    });
  });

  group('page 2: link or create', () {
    testWidgets('a match of the window links what already exists', (tester) async {
      final elementId = await harness.seedElement("Teapot");
      await harness.mount(tester);
      await clickTeapotTwice(tester);

      await harness.tapScrolled(tester, find.byType(OcptBreakdownMatchRow).first);

      final tags = await harness.readTags();
      expect(tags.single.targetId, elementId);
      expect(tags.single.targetKind, OcptBreakdownTargetKind.element);
      expect(await harness.readElements(), hasLength(1));
    });

    testWidgets('a category under the creation title creates the element and links it', (
      tester,
    ) async {
      await harness.mount(tester);
      final tr = harness.trOf(tester);
      await clickTeapotTwice(tester);
      expect(inPopover(find.text(tr.breakdownPopoverCreateElementTitle.toUpperCase())), findsOne);

      await harness.tapScrolled(tester, inPopover(find.text(tr.resourcesElementCategoryProp)));

      final element = (await harness.readElements()).single;
      expect(element.category, OcptElementCategory.prop);
      expect((await harness.readTags()).single.targetId, element.id);
    });
  });

  group('page 3: the scene sheet', () {
    for (final size in const [Size(1800, 1400), _compact]) {
      testWidgets('a click on the heading in the script opens it, at ${size.width}', (
        tester,
      ) async {
        await harness.mount(tester, size: size);
        final tr = harness.trOf(tester);
        expect(find.byType(OcptBreakdownSceneInspector), findsNothing);

        await harness.tap(tester, inScript(find.text("INT. KITCHEN - DAY")));

        expect(find.byType(OcptBreakdownSceneInspector), findsOneWidget);
        expect(find.text(tr.breakdownSceneInspectorTitle("1")), findsOneWidget);
        for (final label in [
          tr.breakdownSceneStatusToDo,
          tr.breakdownSceneStatusInProgress,
          tr.breakdownSceneStatusDone,
        ]) {
          expect(find.text(label), findsWidgets, reason: label);
        }
      });
    }

    testWidgets('its state chips set the state of the scene', (tester) async {
      await harness.mount(tester);
      final tr = harness.trOf(tester);
      await harness.tap(tester, inScript(find.text("INT. KITCHEN - DAY")));
      expect(await harness.readSceneStatus(0), OcptBreakdownSceneStatus.toDo.name);

      for (final (label, status) in [
        (tr.breakdownSceneStatusInProgress, OcptBreakdownSceneStatus.inProgress),
        (tr.breakdownSceneStatusDone, OcptBreakdownSceneStatus.done),
        (tr.breakdownSceneStatusToDo, OcptBreakdownSceneStatus.toDo),
      ]) {
        await harness.tap(
          tester,
          find.descendant(of: find.byType(OcptBreakdownSceneInspector), matching: find.text(label)),
        );
        await harness.eventually(
          tester,
          () async => await harness.readSceneStatus(0) == status.name,
        );
      }
    });
  });

  group('page 4: the legend and the recap', () {
    /// Tag "teapot" of the first scene, so that the legend has a row.
    Future<void> seedTeapot() async {
      final elementId = await harness.seedElement("Teapot");
      await harness.seedTag(
        sceneIndex: 0,
        text: "teapot",
        targetKind: OcptBreakdownTargetKind.element,
        targetId: elementId,
      );
    }

    /// Count the words of the script that are tinted with the colour of a tag.
    int tintedWords() => find
        .descendant(
          of: find.byType(OcptBreakdownScriptView),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is DecoratedBox &&
                widget.decoration is BoxDecoration &&
                (widget.decoration as BoxDecoration).color != null &&
                (widget.decoration as BoxDecoration).borderRadius == BorderRadius.circular(2),
          ),
        )
        .evaluate()
        .length;

    testWidgets('a row of the legend hides its colour in the script, and one more click shows it '
        'again', (tester) async {
      await seedTeapot();
      await harness.mount(tester);
      final tr = harness.trOf(tester);
      expect(inLegend(find.text(tr.breakdownLegendTitle)), findsOneWidget);
      expect(inLegend(find.text(tr.breakdownLegendShowAllAction)), findsNothing);
      final tinted = tintedWords();
      expect(tinted, greaterThan(0));

      await harness.tap(tester, inLegend(find.text(tr.resourcesElementCategoryProp)));
      expect(inLegend(find.text(tr.breakdownLegendShowAllAction)), findsOneWidget);
      expect(tintedWords(), lessThan(tinted));

      await harness.tap(tester, inLegend(find.text(tr.resourcesElementCategoryProp)));
      expect(inLegend(find.text(tr.breakdownLegendShowAllAction)), findsNothing);
      expect(tintedWords(), tinted);
    });

    for (final size in const [_compact, Size(360, 640)]) {
      testWidgets('a narrow window has the legend in the left panel, closed at first, at '
          '${size.width}', (tester) async {
        await seedTeapot();
        await harness.mount(tester, size: size);
        final tr = harness.trOf(tester);
        expect(find.byType(OcptBreakdownCategoryLegend), findsNothing);

        await harness.tap(tester, find.byTooltip(tr.workspaceToggleLeftDockTooltip));

        expect(inLegend(find.text(tr.breakdownLegendTitle)), findsOneWidget);
        final pages = ocptBreakdownHelpPagesOf(
          tester.element(find.byType(OcptBreakdownScriptView)),
        );
        expect(
          pages.last.body,
          tr.breakdownHelpLegendCompactBody(
            tr.breakdownLegendTitle,
            tr.breakdownHeaderRecapSegmentLabel,
          ),
        );
      });
    }

    testWidgets(
      'the recap replaces the script with a table, one row per element and one column per scene',
      (tester) async {
        await seedTeapot();
        await harness.mount(tester);
        final tr = harness.trOf(tester);

        await harness.tap(tester, find.text(tr.breakdownHeaderRecapSegmentLabel));

        expect(find.byType(OcptBreakdownScriptView), findsNothing);
        final table = find.byType(OcptBreakdownRecapTable);
        expect(table, findsOneWidget);
        expect(
          find.descendant(of: table, matching: find.text(tr.breakdownRecapSceneColumnLabel("1"))),
          findsOneWidget,
        );
        expect(
          find.descendant(of: table, matching: find.text(tr.breakdownRecapSceneColumnLabel("2"))),
          findsOneWidget,
        );
        // One row per element, one column per scene.
        expect(find.descendant(of: table, matching: find.text('Teapot')), findsOneWidget);
      },
    );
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
                    pagesBuilder: ocptBreakdownHelpPagesOf,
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

          for (var page = 0; page < 4; page++) {
            expect(tester.takeException(), isNull);
            final button = find.text(page < 3 ? tr.modeHelpNextAction : tr.modeHelpDoneAction);
            expect(button, findsOneWidget);
            expect(tester.getBottomLeft(button).dy, lessThanOrEqualTo(entry.value.height));
            if (page < 3) {
              await tester.tap(button);
              await tester.pumpAndSettle();
            }
          }
        });
      }
    }
  });
}
