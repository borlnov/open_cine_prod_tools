// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:excel_community/excel_community.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_production_xlsx_export_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

import 'ocpt_production_export_test_doubles.dart';

/// Run the tests of the tasks workbook.
void main() {
  const service = OcptProductionXlsxExportService(logger: SilentLogger());

  /// Build the workbook of [plan] and read its sheet back.
  List<List<CellValue?>> rowsOf(OcptProductionPlan plan) {
    final result = service.generate(
      plan: plan,
      personNameById: const {"p1": "Ada Lovelace", "p2": ""},
      labels: productionXlsxLabels,
    );
    final excel = Excel.decodeBytes(result.value!);
    return [
      for (final row in excel["Tasks"].rows) [for (final cell in row) cell?.value],
    ];
  }

  /// The words of a row's cells.
  List<String> textOf(List<CellValue?> row) => [for (final cell in row) "${cell ?? ""}"];

  test("one row per task, under the headings, milestone by milestone", () {
    final rows = rowsOf(
      OcptProductionPlan(
        milestones: [buildMilestone("m1")],
        tasks: [
          buildTask("loose", title: "Loose"),
          buildTask(
            "a",
            milestoneId: "m1",
            status: OcptTaskStatus.inProgress,
            assigneeIds: ["p1", "p2"],
          ),
        ],
      ),
    );

    expect(textOf(rows.first), ["Milestone", "Task", "Start", "Deadline", "Status", "People"]);
    expect(rows, hasLength(3));
    expect(textOf(rows[1])[0], "Shoot");
    expect(textOf(rows[1])[4], "In progress");
    expect(textOf(rows[1])[5], "Ada Lovelace, Nobody");
    expect(textOf(rows[2])[0], "No milestone");
  });

  test("the dates are Excel dates", () {
    final rows = rowsOf(OcptProductionPlan(milestones: const [], tasks: [buildTask("a")]));

    final start = rows[1][2];
    expect(start, isA<DateCellValue>());
    expect((start! as DateCellValue).asDateTimeLocal(), DateTime(2026, 4));
    expect(rows[1][3], isA<DateCellValue>());
  });

  test("a title that reads as a formula stays text", () {
    final rows = rowsOf(
      OcptProductionPlan(
        milestones: const [],
        tasks: [
          buildTask("a", title: "=1+1"),
          buildTask("b", title: "+33 1"),
          buildTask("c", title: "-5"),
          buildTask("d", title: "@SUM(A1)"),
        ],
      ),
    );

    for (final row in rows.skip(1)) {
      expect(row[1], isA<TextCellValue>());
    }
    expect([for (final row in rows.skip(1)) textOf(row)[1]], ["=1+1", "+33 1", "-5", "@SUM(A1)"]);
  });

  test("the file is told apart by its suffix", () {
    expect(service.xlsxFileName(projectName: "Film", suffix: "tasks"), "Film - tasks.xlsx");
  });
}
