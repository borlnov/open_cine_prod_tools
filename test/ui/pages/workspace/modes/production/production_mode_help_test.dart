// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_help.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_mode_help_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_dialog.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'production_test_doubles.dart';

/// Run the tests of the help of the production mode: when it opens, where it is asked for again,
/// and that it holds on a phone.
void main() {
  final harness = ProductionHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// The dialog of the help, if shown.
  final dialog = find.byType(OcptModeHelpDialog);

  /// Let the real event loop go on for a while, then draw what came of it.
  Future<void> settleReal(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
  }

  group("the help opens by itself", () {
    testWidgets("once, the first time, and not again", (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      final tr = await harness.mount(tester);
      await settleReal(tester);

      expect(dialog, findsOneWidget);
      expect(find.text(tr.productionHelpPlanTitle), findsOneWidget);

      await tester.tap(find.text(tr.modeHelpSkipAction));
      await tester.pumpAndSettle();
      await settleReal(tester);
      expect(await tester.runAsync(harness.propertiesManager.modeHelpSeenModes.loadOrNull), {
        OcptWorkspaceMode.production,
      });

      await harness.leave(tester);
      await harness.mount(tester);
      await settleReal(tester);
      expect(dialog, findsNothing);
      await harness.leave(tester);
    });

    testWidgets("not under a read-only preview", (tester) async {
      await harness.propertiesManager.modeHelpAutomatic.store(true);
      await tester.runAsync(() async {
        final version = await harness.projectsManager
            .createProjectVersion(name: "First", note: "")
            .valueOrFail;
        expect((await harness.projectsManager.previewVersion(version.id)).status.isSuccess, isTrue);
      });
      await harness.mount(tester);
      await settleReal(tester);

      expect(dialog, findsNothing);
      await harness.leave(tester);
    });
  });

  testWidgets("the toolbar opens the Help tab, which follows the view and opens the pages", (
    tester,
  ) async {
    final tr = await harness.mount(tester);

    await tester.tap(find.byTooltip(tr.workspaceHelpTooltip));
    await tester.pumpAndSettle();
    final help = find.byType(OcptProductionHelp);
    expect(
      find.descendant(of: help, matching: find.text(tr.productionHelpTimelineTitle)),
      findsOneWidget,
    );

    await tester.tap(find.text(tr.productionViewBoard));
    await tester.pumpAndSettle();
    await settleReal(tester);
    expect(tester.widget<OcptProductionHelp>(help).view, OcptProductionView.board);
    expect(
      find.descendant(of: help, matching: find.text(tr.productionHelpBoardTitle)),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key("ocptProductionHelpModeHelpButton")));
    await tester.pumpAndSettle();
    await settleReal(tester);
    expect(dialog, findsOneWidget);
    await tester.tap(find.text(tr.modeHelpSkipAction));
    await tester.pumpAndSettle();
    await harness.leave(tester);
  });

  const sizes = <String, Size>{
    "a 360 x 640 phone": Size(360, 640),
    "a 390 px phone": Size(390, 844),
    "a compact window": Size(700, 900),
    "a PC": Size(1400, 900),
  };
  for (final entry in sizes.entries) {
    for (final locale in const [Locale("en", "GB"), Locale("fr")]) {
      for (final platform in const [TargetPlatform.linux, TargetPlatform.android]) {
        testWidgets("${entry.key} holds the three pages at 1.6, in $locale on ${platform.name}", (
          tester,
        ) async {
          tester.view.physicalSize = entry.value;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            MaterialApp(
              theme: ocpt_theme.ocptTheme.darkThemeData!.copyWith(platform: platform),
              locale: locale,
              localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
              supportedLocales: Tr.delegate.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.6)),
                child: child!,
              ),
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () => OcptModeHelpDialog.show(
                    context,
                    pagesBuilder: ocptProductionHelpPagesOf,
                    isAutomatic: true,
                    onAutomaticChanged: (_) {},
                  ),
                  child: const Text("open"),
                ),
              ),
            ),
          );
          await tester.tap(find.text("open"));
          await tester.pumpAndSettle();
          final tr = Tr.of(tester.element(find.byType(OcptModeHelpDialog)));

          for (var page = 0; page < 3; page++) {
            // The last page's button is named as a column of the board is: it is found as a button.
            final button = find.widgetWithText(
              FilledButton,
              page < 2 ? tr.modeHelpNextAction : tr.modeHelpDoneAction,
            );
            expect(button, findsOneWidget);
            expect(tester.getBottomLeft(button).dy, lessThanOrEqualTo(entry.value.height));
            expect(tester.takeException(), isNull);
            if (page < 2) {
              await tester.tap(button);
              await tester.pumpAndSettle();
            }
          }
        });
      }
    }
  }
}
