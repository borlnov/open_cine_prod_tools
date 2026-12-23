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
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/budget_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_cash_journal_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_cost_tracking_account_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_detail.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_detail_stepper.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_financing_coverage_band.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_financing_total_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_header.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_help.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_logistics_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_mode_help_figures_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_mode_help_new_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_mode_help_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_mode_help_resources_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_mode_help_tools_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_new_fullscreen.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_sharing_view.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_dialog.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'budget_mode_scenarios_test_doubles.dart';

/// A window below the compact breakpoint that is no phone.
const _compact = Size(700, 1000);

/// A phone.
const _phone = Size(360, 700);

/// Run the tests of the help of the budget mode: when it opens, where it is asked for again, and
/// that what its pages say is what the mounted mode does.
void main() {
  final harness = BudgetScenarioHarness();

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

  /// Open the Help tab of the right dock, through the toolbar's `?` action.
  Future<void> openHelpTab(WidgetTester tester) =>
      harness.tap(tester, find.byTooltip(harness.trOf(tester).workspaceHelpTooltip));

  group('the help opens by itself', () {
    testWidgets('once, the first time, on a new budget, and not again', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      expect(dialog, findsOneWidget);
      expect(find.text(tr.budgetModeHelpNewTitle(tr.budgetHeaderNewAction)), findsOneWidget);

      await harness.tap(tester, find.text(tr.modeHelpSkipAction));
      expect(dialog, findsNothing);
      expect(await seen(tester), {OcptWorkspaceMode.budget});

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

    testWidgets('not when the mode was reached to reveal an object, even once the workspace '
        'has cleared the request', (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      final accountId = await harness.seedAccount('Camera');
      final request = OcptObjectRevealRequest(
        request: OcptConflictGoToRequest(
          tableName: 'budget_postes',
          rowId: accountId,
          conflictId: 'c1',
          mode: OcptWorkspaceMode.budget,
          steps: [OcptPlaceStep(tableName: 'budget_postes', rowId: accountId)],
        ),
      );
      tester.view.physicalSize = const Size(1750, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(harness.wrap(OcptBudgetMode(objectRevealRequest: request)));
      await tester.pumpWidget(harness.wrap(const OcptBudgetMode()));
      await harness.pumpUntil(
        tester,
        () => !harness.isShown(find.byType(CircularProgressIndicator)),
      );
      await waitForNothing(tester);

      expect(dialog, findsNothing);
      expect(await seen(tester), isEmpty);
    });
  });

  group('where the help is asked for again', () {
    testWidgets('the Help tab of the right dock opens with the button, which opens the help', (
      tester,
    ) async {
      await harness.mount(tester);
      await openHelpTab(tester);
      final tr = harness.trOf(tester);

      final tab = find.byType(OcptBudgetHelp);
      expect(find.descendant(of: tab, matching: find.text(tr.modeHelpMenuEntry)), findsOneWidget);
      // The button is the first thing of the tab.
      expect(
        tester.getTopLeft(find.text(tr.modeHelpMenuEntry)).dy,
        lessThan(tester.getTopLeft(find.text(tr.budgetDetailStepEstimatedLabel).first).dy),
      );

      await harness.tap(tester, find.text(tr.modeHelpMenuEntry));
      expect(dialog, findsOneWidget);
    });

    testWidgets('the button is there under a read-only preview too', (tester) async {
      final version = await harness.projectsManager
          .createProjectVersion(name: 'v1', note: '')
          .maybeValueOrFail;
      expect((await harness.projectsManager.previewVersion(version!.id)).status.isSuccess, isTrue);
      await harness.mount(tester);
      await openHelpTab(tester);
      final tr = harness.trOf(tester);

      await harness.tap(tester, find.text(tr.modeHelpMenuEntry));
      expect(dialog, findsOneWidget);
    });

    testWidgets('and the mode adds no entry of its own to the three-dot menu, on a PC', (
      tester,
    ) async {
      await harness.mount(tester);

      expect(find.byIcon(Icons.more_vert), findsNothing);
    });

    testWidgets("nor on a phone, where the menu is there for the toolbar's own entries", (
      tester,
    ) async {
      await harness.mount(tester, size: _phone);
      final tr = harness.trOf(tester);

      await harness.tap(tester, find.byIcon(Icons.more_vert));

      expect(find.text(tr.modeHelpMenuEntry), findsNothing);
      // The toolbar's own help entry is what a phone has instead of the `?`.
      expect(find.text(tr.workspaceHelpTooltip), findsOneWidget);
    });
  });

  group('page 1: the New button', () {
    testWidgets('the New button asks what happened, from every view the list is filtered and '
        'Show all lifts it', (tester) async {
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      await harness.tap(tester, find.text(tr.budgetHeaderNewAction));
      expect(find.text(tr.budgetNewGestureAddQuoteLineLabel), findsOneWidget);
      expect(find.text(tr.budgetNewGestureRecordExpenseLabel), findsOneWidget);
      expect(find.text(tr.budgetNewGestureRecordFinancingReceiptLabel), findsOneWidget);
      await harness.tap(tester, find.text(tr.budgetEntryDialogCancelAction));

      await harness.tapHeader(tester, tr.budgetHeaderExpensesSegmentLabel);
      await harness.tap(tester, find.text(tr.budgetHeaderNewAction));
      expect(
        find.text(tr.budgetNewGestureFilterTag(tr.budgetHeaderExpensesSegmentLabel)),
        findsOneWidget,
      );
      expect(find.text(tr.budgetNewGestureRecordFinancingReceiptLabel), findsNothing);

      await harness.tap(tester, find.text(tr.budgetNewShowAllGesturesAction));
      expect(find.text(tr.budgetNewGestureRecordFinancingReceiptLabel), findsOneWidget);
    });

    for (final size in const [_compact, _phone]) {
      testWidgets('on a compact window the only button is the floating plus, at the bottom '
          'right of the screen, at ${size.width}', (tester) async {
        await harness.mount(tester, size: size);
        final tr = harness.trOf(tester);
        expect(ocptIsCompactWidth(size.width), isTrue);
        expect(find.byKey(const Key('ocptBudgetHeaderCaptureButton')), findsNothing);
        expect(find.text(tr.budgetHeaderNewAction), findsNothing);
        final button = find.byType(FloatingActionButton);
        expect(button, findsOneWidget);
        expect(find.descendant(of: button, matching: find.byIcon(Icons.add)), findsOneWidget);
        expect(tester.getCenter(button).dx, greaterThan(size.width / 2));
        expect(tester.getCenter(button).dy, greaterThan(size.height / 2));
        expect(tester.widget<FloatingActionButton>(button).tooltip, tr.budgetHeaderNewAction);

        await harness.tap(tester, button);

        expect(find.byType(OcptBudgetNewFullscreen), findsOneWidget);
        expect(find.text(tr.budgetNewGestureAddQuoteLineLabel), findsOneWidget);
        expect(find.text(tr.budgetNewGestureRecordExpenseLabel), findsOneWidget);
      });
    }
  });

  group('page 2: quote, committed, paid', () {
    /// Seed a poste with a quote line, a commitment and a payment, returning nothing.
    Future<void> seedCamera() async {
      final accountId = await harness.seedAccount('Camera');
      await harness.seedLine(accountId, 'Camera deposit');
      await harness.seedCommitment(accountId, 'Lens order', amountCents: 3000);
      await harness.seedDebit('Taxi', 1500, accountId: accountId);
    }

    testWidgets('the expenses table reads a poste as quote, committed and paid, and a tap on '
        'it opens its figures in the right panel', (tester) async {
      await seedCamera();
      await harness.mount(tester);
      final tr = harness.trOf(tester);
      await harness.tapHeader(tester, tr.budgetHeaderExpensesSegmentLabel);

      for (final column in [
        tr.budgetCostTrackingColumnQuote,
        tr.budgetCostTrackingColumnCommitted,
        tr.budgetCostTrackingColumnPaid,
      ]) {
        expect(find.text(column.toUpperCase()), findsOneWidget);
      }

      await harness.tap(tester, find.text('Camera'));

      expect(find.byType(OcptBudgetDetail), findsOneWidget);
      // The three figures of the poste are in the panel.
      for (final figure in [
        tr.budgetInspectorFigureQuote,
        tr.budgetInspectorFigureCommitted,
        tr.budgetInspectorFigurePaid,
      ]) {
        expect(
          find.descendant(
            of: find.byType(OcptBudgetDetail),
            matching: find.byWidgetPredicate(
              (widget) => widget is Text && widget.data?.toLowerCase() == figure.toLowerCase(),
            ),
          ),
          findsWidgets,
        );
      }
    });

    testWidgets('and the simplified reading changes nothing about it', (tester) async {
      await seedCamera();
      await harness.mount(tester);
      final tr = harness.trOf(tester);
      await harness.tapHeader(tester, tr.budgetHeaderExpensesSegmentLabel);
      await harness.tapHeader(tester, tr.budgetHeaderSimplifiedSegmentLabel);

      await harness.tap(tester, find.text('Camera'));

      expect(find.byType(OcptBudgetDetail), findsOneWidget);
    });

    for (final size in const [_compact, _phone]) {
      testWidgets('on a compact window a poste is a card, and a tap on it opens its figures, '
          'at ${size.width}', (tester) async {
        await seedCamera();
        await harness.mount(tester, size: size);
        final tr = harness.trOf(tester);
        await harness.tapHeader(tester, tr.budgetHeaderExpensesSegmentLabel);
        expect(find.byType(OcptBudgetDetail), findsNothing);

        await tester.tap(find.text('Camera'));
        await tester.pumpAndSettle();

        expect(find.byType(OcptBudgetDetail), findsOneWidget);

        // Closed again, the panel opens again at a second press on the same poste.
        await harness.tap(tester, find.byTooltip(tr.workspaceToggleRightDockTooltip));
        expect(find.byType(OcptBudgetDetail), findsNothing);
        await harness.tap(tester, find.text('Camera'));
        expect(find.byType(OcptBudgetDetail), findsOneWidget);
      });
    }
  });

  group('page 3: what pays for the film', () {
    testWidgets('the resources view gauges what is promised and received against the quote', (
      tester,
    ) async {
      final accountId = await harness.seedAccount('Camera');
      await harness.seedLine(accountId, 'Camera deposit');
      await harness.seedResource('Regional grant', 4000);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      await harness.tapHeader(tester, tr.budgetHeaderResourcesSegmentLabel);

      expect(
        find.textContaining(
          tr.budgetFinancingCoverageReadOut(r'$0.00', r'$40.00'),
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          tr.budgetFinancingCoverageMissingReadOut(r'$60.00'),
          findRichText: true,
        ),
        findsOneWidget,
      );
      // The gauge sits under the table.
      expect(
        tester.getTopLeft(find.byType(OcptBudgetFinancingCoverageBand)).dy,
        greaterThan(tester.getBottomLeft(find.byType(OcptBudgetFinancingTotalRow)).dy),
      );
    });

    testWidgets('and a quote with no amount draws no gauge', (tester) async {
      await harness.seedResource('Regional grant', 4000);
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      await harness.tapHeader(tester, tr.budgetHeaderResourcesSegmentLabel);

      expect(find.byType(OcptBudgetFinancingTotalRow), findsOneWidget);
      expect(find.byType(OcptBudgetFinancingCoverageBand), findsNothing);
    });

    testWidgets('and a resource is received when its receipt is recorded', (tester) async {
      await harness.seedResource('Regional grant', 10000);
      await harness.mount(tester);
      final tr = harness.trOf(tester);
      await harness.tapHeader(tester, tr.budgetHeaderResourcesSegmentLabel);
      await harness.tap(tester, find.byIcon(Icons.keyboard_arrow_right).first);

      await harness.tap(tester, find.byIcon(Icons.more_vert).first);
      await harness.tap(tester, find.text(tr.budgetFinancingRecordReceiptAction));
      await harness.tap(tester, find.text(tr.budgetEntryDialogConfirmAction));

      final entry = (await harness.readEntries()).single;
      expect(entry.creditCents, 10000);
      expect(entry.resourceId, (await harness.readResources()).single.id);
    });
  });

  group('page 4: the tools', () {
    testWidgets('the Tools chip holds cash flow, catering and travel, and revenue sharing', (
      tester,
    ) async {
      await harness.mount(tester);
      final tr = harness.trOf(tester);

      await harness.tapHeader(tester, tr.budgetHeaderToolsSegmentLabel);
      expect(find.byType(OcptBudgetCashJournalView), findsOneWidget);

      await harness.tapHeader(tester, tr.budgetHeaderLogisticsSegmentLabel);
      expect(find.byType(OcptBudgetLogisticsView), findsOneWidget);

      await harness.tapHeader(tester, tr.budgetHeaderSharingSegmentLabel);
      expect(find.byType(OcptBudgetSharingView), findsOneWidget);

      await harness.tapHeader(tester, tr.budgetHeaderCashFlowSegmentLabel);
      expect(find.byType(OcptBudgetCashJournalView), findsOneWidget);
    });
  });

  group('the drawings', () {
    /// Mount [drawing] in a window the width of [width], in [locale].
    Future<void> pumpDrawing(
      WidgetTester tester,
      Widget drawing,
      Locale locale, {
      double width = 1400,
      double? boxWidth,
    }) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: ocpt_theme.ocptTheme.darkThemeData,
          locale: locale,
          localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
          supportedLocales: Tr.delegate.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: boxWidth == null ? drawing : SizedBox(width: boxWidth, child: drawing),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final locale in const [Locale('en', 'GB'), Locale('fr')]) {
      testWidgets('the new drawing shows the New button on a PC and the floating plus on a '
          'phone, in $locale', (tester) async {
        await pumpDrawing(tester, const OcptBudgetModeHelpNewDrawing(), locale);
        final tr = Tr.of(tester.element(find.byType(OcptBudgetModeHelpNewDrawing)));
        expect(find.text(tr.budgetHeaderNewAction), findsOneWidget);
        expect(find.byType(FloatingActionButton), findsNothing);

        await pumpDrawing(tester, const OcptBudgetModeHelpNewDrawing(), locale, width: 360);
        expect(find.text(tr.budgetHeaderNewAction), findsNothing);
        expect(find.byType(FloatingActionButton), findsOneWidget);
      });

      testWidgets('the figures drawing is the poste alone, with no stepper, in $locale', (
        tester,
      ) async {
        await pumpDrawing(tester, const OcptBudgetModeHelpFiguresDrawing(), locale);

        expect(find.byType(OcptBudgetCostTrackingAccountCard), findsOneWidget);
        expect(find.byType(OcptBudgetDetailStepper), findsNothing);
      });

      testWidgets('the resources drawing is the gauge over a stepper, in $locale', (tester) async {
        await pumpDrawing(tester, const OcptBudgetModeHelpResourcesDrawing(), locale);

        expect(find.byType(OcptBudgetFinancingCoverageBand), findsOneWidget);
        expect(find.byType(OcptBudgetDetailStepper), findsOneWidget);
      });

      testWidgets('the resources drawing draws the band as one row on a PC and stacked on a '
          'phone, in $locale', (tester) async {
        // The room the dialog gives a drawing.
        await pumpDrawing(
          tester,
          const OcptBudgetModeHelpResourcesDrawing(),
          locale,
          boxWidth: 464,
        );
        final tr = Tr.of(tester.element(find.byType(OcptBudgetModeHelpResourcesDrawing)));
        final title = find.text(tr.budgetFinancingCoverageTitle.toUpperCase());
        final button = find.byType(OutlinedButton);
        expect(title, findsOneWidget);
        expect(tester.getTopLeft(button).dx, greaterThan(tester.getTopLeft(title).dx + 200));

        await pumpDrawing(tester, const OcptBudgetModeHelpResourcesDrawing(), locale, width: 360);
        expect(tester.getTopLeft(button).dx, lessThan(tester.getTopLeft(title).dx + 8));
        expect(tester.getTopLeft(button).dy, greaterThan(tester.getBottomLeft(title).dy));
      });

      testWidgets('the tools drawing is the header on Tools, with its New button on a PC only, '
          'in $locale', (tester) async {
        await pumpDrawing(tester, const OcptBudgetModeHelpToolsDrawing(), locale);
        final tr = Tr.of(tester.element(find.byType(OcptBudgetModeHelpToolsDrawing)));
        expect(find.byType(OcptBudgetHeader), findsOneWidget);
        expect(find.text(tr.budgetHeaderNewAction), findsOneWidget);

        await pumpDrawing(tester, const OcptBudgetModeHelpToolsDrawing(), locale, width: 360);
        expect(find.text(tr.budgetHeaderNewAction), findsNothing);
      });
    }
  });

  group('the room', () {
    const sizes = <String, Size>{
      'a 360 x 640 phone': Size(360, 640),
      'a compact window': Size(700, 900),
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
                    pagesBuilder: ocptBudgetModeHelpPagesOf,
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

    testWidgets('the window narrowing to a phone with the help open keeps it whole', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: ocpt_theme.ocptTheme.darkThemeData,
          localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
          supportedLocales: Tr.delegate.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => OcptModeHelpDialog.show(
                context,
                pagesBuilder: ocptBudgetModeHelpPagesOf,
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
      await tester.tap(find.text(tr.modeHelpNextAction));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(360, 640);
      await tester.pumpAndSettle();

      expect(dialog, findsOneWidget);
      expect(find.text(tr.modeHelpNextAction), findsOneWidget);
      expect(
        tester.getBottomLeft(find.text(tr.modeHelpNextAction)).dy,
        lessThanOrEqualTo(tester.view.physicalSize.height),
      );
    });
  });
}
