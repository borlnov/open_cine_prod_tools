// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';

import 'on_set_scenarios_test_doubles.dart';

/// A shooting day of the scenarios.
final _day = DateTime(2099, 3);

/// Run the scenarios of the script supervisor's report export.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Mount the mode on a desktop-sized surface, with [takeCount] takes on its first shot.
  Future<void> mountWithTakes(WidgetTester tester, {int takeCount = 1}) async {
    final shotIds = await harness.seedShots(2);
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
    for (var index = 0; index < takeCount; index++) {
      await harness.seedTake(dayId, shotIds.first);
    }
    await harness.mount(
      tester,
      size: const Size(1280, 800),
      metrics: OcptOnSetMetrics.pointer,
      isMobile: false,
    );
  }

  /// Open the toolbar's export panel and pick the report card.
  Future<void> pickReport(WidgetTester tester) async {
    final tr = harness.trOf(tester);
    await harness.tap(tester, find.byTooltip(tr.workspaceExportTooltip));
    await harness.tap(tester, find.text(tr.scriptReportDocumentTitle));
  }

  /// Apply the options dialog and wait for the export to have been handed over.
  Future<void> applyOptions(WidgetTester tester) async {
    final tr = harness.trOf(tester);
    await tester.tap(find.widgetWithText(FilledButton, tr.editorExportPdfExportAction));
    await harness.pumpUntil(tester, () => harness.exportManager.exports.isNotEmpty);
  }

  testWidgets("the report card is offered but greyed, with its reason, while no take exists", (
    tester,
  ) async {
    await mountWithTakes(tester, takeCount: 0);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.byTooltip(tr.workspaceExportTooltip));
    expect(find.text(tr.scriptReportDocumentTitle), findsOneWidget);
    expect(find.text(tr.scriptReportNoTakeReason), findsOneWidget);

    await harness.tap(tester, find.text(tr.scriptReportDocumentTitle));
    expect(find.text(tr.scriptReportOrderLabel), findsNothing);
    expect(harness.exportManager.exports, isEmpty);
  });

  testWidgets("a picked report asks for its options, then exports the day and tells where", (
    tester,
  ) async {
    await mountWithTakes(tester);
    final tr = harness.trOf(tester);

    await pickReport(tester);
    // A single day: it is named, the days choice is not shown, and the title page is off.
    expect(find.text(tr.scriptReportDaysDay("${tr.scheduleDayTagPrefix}1")), findsOneWidget);
    expect(find.text(tr.scriptReportDaysAll), findsNothing);
    expect(find.text(tr.scriptReportOrderShooting), findsOneWidget);
    expect(find.text(tr.scriptReportOrderScript), findsOneWidget);
    await applyOptions(tester);
    await tester.pumpAndSettle();

    final export = harness.exportManager.exports.single;
    expect(export.projectName, "My Movie");
    expect(export.includeTitlePage, isFalse);
    expect(export.report.days, hasLength(1));
    expect(find.text(tr.scriptReportExportSuccess("/tmp/report.pdf")), findsOneWidget);
  });

  testWidgets("the export is disabled while neither order is ticked", (tester) async {
    await mountWithTakes(tester);
    final tr = harness.trOf(tester);

    await pickReport(tester);
    await harness.tap(tester, find.text(tr.scriptReportOrderShooting));
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, tr.editorExportPdfExportAction),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets("a failed export is told as an error and a cancelled one is not told", (
    tester,
  ) async {
    await mountWithTakes(tester);
    final tr = harness.trOf(tester);

    harness.exportManager.shouldCancel = true;
    await pickReport(tester);
    await applyOptions(tester);
    await tester.pumpAndSettle();
    expect(find.text(tr.scriptReportExportSuccess("/tmp/report.pdf")), findsNothing);
    expect(find.text(tr.scriptReportExportFailed), findsNothing);

    harness.exportManager
      ..shouldCancel = false
      ..shouldFail = true;
    await pickReport(tester);
    await tester.tap(find.widgetWithText(FilledButton, tr.editorExportPdfExportAction));
    await harness.pumpUntil(
      tester,
      () => find.text(tr.scriptReportExportFailed).evaluate().isNotEmpty,
    );
    expect(find.text(tr.scriptReportExportFailed), findsOneWidget);
  });

  /// Mount the mode with a take on each of two days.
  Future<void> mountWithTwoDays(WidgetTester tester) async {
    final shotIds = await harness.seedShots(2);
    final firstDayId = await harness.seedDayWithShots(_day, [shotIds.first]);
    final secondDayId = await harness.seedDayWithShots(DateTime(2099, 3, 2), [shotIds.last]);
    await harness.seedTake(firstDayId, shotIds.first);
    await harness.seedTake(secondDayId, shotIds.last);
    await harness.mount(
      tester,
      size: const Size(1280, 800),
      metrics: OcptOnSetMetrics.pointer,
      isMobile: false,
    );
  }

  testWidgets("with several days the title page follows the days until it is touched", (
    tester,
  ) async {
    await mountWithTwoDays(tester);
    final tr = harness.trOf(tester);

    await pickReport(tester);
    final titlePage = find.widgetWithText(CheckboxListTile, tr.editorExportPdfTitlePageLabel);
    // The day the mode follows is the default: one day, no title page.
    expect(tester.widget<CheckboxListTile>(titlePage).value, isFalse);

    await harness.tap(tester, find.text(tr.scriptReportDaysAll));
    expect(tester.widget<CheckboxListTile>(titlePage).value, isTrue);

    // Touched, the box stays as the user left it whatever the days become.
    await harness.tap(tester, titlePage);
    await harness.tap(tester, find.text(tr.scriptReportDaysPick));
    expect(tester.widget<CheckboxListTile>(titlePage).value, isFalse);
    await applyOptions(tester);
  });

  testWidgets("picking days needs a ticked day, and the export holds the days ticked", (
    tester,
  ) async {
    await mountWithTwoDays(tester);
    final tr = harness.trOf(tester);

    await pickReport(tester);
    await harness.tap(tester, find.text(tr.scriptReportDaysPick));
    final export = find.widgetWithText(FilledButton, tr.editorExportPdfExportAction);
    expect(tester.widget<FilledButton>(export).onPressed, isNull);

    await harness.tap(tester, find.text(tr.scheduleExportSelectAllAction));
    expect(tester.widget<FilledButton>(export).onPressed, isNotNull);
    await applyOptions(tester);

    final recorded = harness.exportManager.exports.single;
    expect(recorded.report.days, hasLength(2));
    expect(recorded.includeTitlePage, isTrue);
  });

  testWidgets("on a phone the export folds into the overflow menu", (tester) async {
    final shotIds = await harness.seedShots(1);
    final dayId = await harness.seedDayWithShots(_day, shotIds);
    await harness.designate(dayId, shotIds.first);
    await harness.seedTake(dayId, shotIds.first);
    await harness.mount(tester);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.byIcon(Icons.more_vert));
    await harness.tap(tester, find.text(tr.workspaceExportAction));
    expect(find.text(tr.scriptReportDocumentTitle), findsOneWidget);
    expect(find.text(tr.scriptReportCardDescription), findsOneWidget);
  });
}
