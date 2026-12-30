// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_save_location_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_export_options.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_export.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:path/path.dart' as p;

import '../../../../../managers/export/services/ocpt_production_export_test_doubles.dart';
import 'production_test_doubles.dart';

/// A save dialog answering [result] instead of asking, null standing for a cancellation.
class FakeSaveLocationService extends OcptSaveLocationService {
  /// The path the dialog answers.
  String? result;

  /// The file name suggested by the last call.
  String? lastSuggestedFileName;

  /// Class constructor
  FakeSaveLocationService() : super(logger: const SilentLogger());

  /// Remember the suggested name and answer [result].
  @override
  Future<String?> pickSaveLocation({
    required String suggestedFileName,
    required String fileTypeLabel,
    required List<String> extensions,
    String? initialDirectory,
  }) async {
    lastSuggestedFileName = suggestedFileName;
    return result;
  }
}

/// Run the tests of the production's exports.
void main() {
  final saveDialog = FakeSaveLocationService();
  final harness = ProductionHarness(saveLocationService: saveDialog);

  setUpAll(harness.setUpAll);
  setUp(() async {
    saveDialog
      ..result = null
      ..lastSuggestedFileName = null;
    await harness.setUp();
  });
  tearDown(harness.tearDown);

  final plan = OcptProductionPlan(
    milestones: [buildMilestone("m1"), buildMilestone("m2"), buildMilestone("m3")],
    tasks: [
      buildTask("a", milestoneId: "m1", assigneeIds: ["p1"]),
      buildTask("b", milestoneId: "m2", assigneeIds: ["p1"], status: OcptTaskStatus.done),
      buildTask("c", milestoneId: "m2", assigneeIds: ["p2"]),
      buildTask("d"),
    ],
  );

  /// The ids of what an export under [options] keeps.
  String kept(OcptProductionExportOptions options) {
    final result = ocptProductionPlanToExport(plan, options);
    return "${result.milestones.map((milestone) => milestone.id).join(" ")} / "
        "${result.tasks.map((task) => task.id).join(" ")}";
  }

  test("everyone keeps every milestone, even an empty one", () {
    expect(kept(const OcptProductionExportOptions()), "m1 m2 m3 / a b c d");
    expect(kept(const OcptProductionExportOptions(includeDone: false)), "m1 m2 m3 / a c d");
  });

  test("one person keeps the milestones that hold their tasks", () {
    expect(kept(const OcptProductionExportOptions(personId: "p1")), "m1 m2 / a b");
    expect(kept(const OcptProductionExportOptions(personId: "p1", includeDone: false)), "m1 / a");
  });

  /// Let the real file and isolate work of an export run to its end.
  Future<void> settle(WidgetTester tester) async {
    for (var turn = 0; turn < 20; turn++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pumpAndSettle();
    }
  }

  /// Open the export panel and pick the document titled [title], down to its options.
  Future<void> pick(WidgetTester tester, Tr tr, String title) async {
    await tester.tap(find.text(tr.workspaceExportAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }

  /// Create one task to export.
  Future<void> seed(WidgetTester tester) =>
      tester.runAsync(() => harness.seedTask("=Scout", DateTime(2026, 4), DateTime(2026, 4, 20)));

  testWidgets("the panel offers both documents and the project package", (tester) async {
    final tr = await harness.mount(tester);

    await tester.tap(find.text(tr.workspaceExportAction));
    await tester.pumpAndSettle();

    expect(find.text(tr.productionExportTimelineTitle), findsOneWidget);
    expect(find.text(tr.productionExportWorkbookTitle), findsOneWidget);
    expect(find.text(tr.workspaceExportProjectPackageTitle), findsOneWidget);
    await harness.leave(tester);
  });

  for (final isTimeline in [true, false]) {
    testWidgets("a cancelled save dialog says nothing (timeline: $isTimeline)", (tester) async {
      await seed(tester);
      final tr = await harness.mount(tester);

      await pick(
        tester,
        tr,
        isTimeline ? tr.productionExportTimelineTitle : tr.productionExportWorkbookTitle,
      );
      await tester.tap(find.widgetWithText(FilledButton, tr.editorExportPdfExportAction));
      await settle(tester);

      expect(saveDialog.lastSuggestedFileName, endsWith(isTimeline ? ".pdf" : ".xlsx"));
      expect(find.textContaining("Exported"), findsNothing);
      expect(find.text(tr.productionExportTimelineError), findsNothing);
      expect(find.text(tr.productionExportWorkbookError), findsNothing);
      await harness.leave(tester);
    });
  }

  testWidgets("a written workbook is told with its path", (tester) async {
    await seed(tester);
    final path = p.join(harness.tempDir.path, "tasks.xlsx");
    saveDialog.result = path;
    final tr = await harness.mount(tester);

    await pick(tester, tr, tr.productionExportWorkbookTitle);
    await tester.tap(find.widgetWithText(FilledButton, tr.editorExportPdfExportAction));
    await settle(tester);

    expect(File(path).existsSync(), isTrue);
    expect(find.text(tr.productionExportWorkbookSuccess(path)), findsOneWidget);
    await harness.leave(tester);
  });

  testWidgets("a file that cannot be written is told", (tester) async {
    await seed(tester);
    saveDialog.result = p.join(harness.tempDir.path, "missing", "tasks.xlsx");
    final tr = await harness.mount(tester);

    await pick(tester, tr, tr.productionExportWorkbookTitle);
    await tester.tap(find.widgetWithText(FilledButton, tr.editorExportPdfExportAction));
    await settle(tester);

    expect(find.text(tr.productionExportWorkbookError), findsOneWidget);
    await harness.leave(tester);
  });

  testWidgets("cancelling the options exports nothing", (tester) async {
    final tr = await harness.mount(tester);

    await pick(tester, tr, tr.productionExportWorkbookTitle);
    await tester.tap(find.text(tr.editorPageSetupCancelAction));
    await settle(tester);

    expect(saveDialog.lastSuggestedFileName, isNull);
    await harness.leave(tester);
  });

  testWidgets("the options fit a phone, reached from the menu", (tester) async {
    await seed(tester);
    final tr = await harness.mount(tester, size: const Size(390, 780));

    await tester.tap(find.byType(PopupMenuButton<void>).last);
    await tester.pumpAndSettle();
    await pick(tester, tr, tr.productionExportTimelineTitle);

    expect(find.text(tr.productionExportIncludeDone), findsOneWidget);
    expect(tester.takeException(), isNull);
    await harness.leave(tester);
  });
}
