// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:typed_data';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_production_timeline_pdf_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_print_axis.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

import 'ocpt_production_export_test_doubles.dart';

/// Run the tests of the production timeline PDF.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final service = OcptProductionTimelinePdfService(logger: const SilentLogger());

  /// Render [plan].
  Future<Uint8List> render(OcptProductionPlan plan, {String? personName}) => service.generate(
    plan: plan,
    initialsById: const {"p1": "AL"},
    shootingDays: const [],
    today: DateTime(2026, 4, 12),
    pageSetup: const OcptPageSetup.standard(),
    labels: buildTimelineLabels(personName: personName),
    projectName: "Été à l'île",
  );

  /// Count the pages of [bytes].
  int pagesOf(Uint8List bytes) =>
      RegExp(r"/Type\s*/Page[^s]").allMatches(latin1.decode(bytes)).length;

  test("a plan of eighty tasks spreads over several pages", () async {
    final bytes = await render(
      OcptProductionPlan(
        milestones: [buildMilestone("m1")],
        tasks: [
          for (var index = 0; index < 80; index++)
            buildTask("t$index", title: "Task $index", milestoneId: "m1", assigneeIds: ["p1"]),
        ],
      ),
    );

    expect(pagesOf(bytes), greaterThan(1));
  });

  test(
    "an empty plan, a long title, a crossed pair of dates and one day each take a page",
    () async {
      final plans = [
        const OcptProductionPlan(milestones: [], tasks: []),
        OcptProductionPlan(
          milestones: const [],
          tasks: [buildTask("a", title: "x" * 2000)],
        ),
        OcptProductionPlan(
          milestones: const [],
          tasks: [buildTask("a", start: DateTime(2026, 6), deadline: DateTime(2026, 4))],
        ),
        OcptProductionPlan(
          milestones: [buildMilestone("m1", date: DateTime(2026, 4, 3))],
          tasks: const [],
        ),
        OcptProductionPlan(
          milestones: const [],
          tasks: [
            buildTask(
              "a",
              start: DateTime(2026),
              deadline: DateTime(2036, 12),
              status: OcptTaskStatus.done,
            ),
          ],
        ),
      ];

      for (final plan in plans) {
        expect(pagesOf(await render(plan)), 1);
      }
    },
  );

  test("the axis holds whole months, labelled no closer than they can be read", () {
    final day = ocptProductionPrintAxis(
      plan: OcptProductionPlan(milestones: [buildMilestone("m1")], tasks: const []),
      width: 480,
    )!;
    expect(day.scale.firstDay, DateTime(2026, 4));
    expect(day.scale.lastDay, DateTime(2026, 4, 30));
    expect(day.scale.width, closeTo(480, 0.001));
    expect(day.monthStep, 1);

    final years = ocptProductionPrintAxis(
      plan: OcptProductionPlan(
        milestones: const [],
        tasks: [buildTask("a", start: DateTime(2026), deadline: DateTime(2036, 12))],
      ),
      width: 480,
    )!;
    expect(years.monthStep, greaterThanOrEqualTo(12));
    expect(years.monthStep * years.scale.dayWidth * 30, greaterThanOrEqualTo(40));

    expect(
      ocptProductionPrintAxis(
        plan: const OcptProductionPlan(milestones: [], tasks: []),
        width: 480,
      ),
      isNull,
    );
  });

  test("a title is cut to what fits", () {
    expect(ocptProductionCutToFit("Scout", 10), "Scout");
    expect(ocptProductionCutToFit("Scout the harbour", 8), "Scout t…");
    expect(ocptProductionCutToFit("Scout", 0), "");
  });
}
