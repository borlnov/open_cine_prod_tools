// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:excel_community/excel_community.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_export_file_name.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_shot_list_xlsx_export_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_person_filter.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_xlsx_labels.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_rows.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_xlsx_column.dart';
import 'package:open_cine_prod_tools/types/ocpt_xlsx_export_status.dart';

/// Render the tasks of the production into the bytes of an XLSX workbook, one row per task.
///
/// This is pure in-memory workbook building with no I/O of its own, owned by `OcptExportManager`.
/// The rows follow the timeline's order: milestone by milestone, the tasks without one last. The
/// two dates are Excel dates, and everything typed is written as text.
class OcptProductionXlsxExportService extends AbsOcptService {
  /// The sheet name used when the labels' own is blank.
  static const fallbackSheetName = "Tasks";

  /// The width of each column, in characters.
  static const Map<OcptProductionXlsxColumn, double> _columnWidths = {
    OcptProductionXlsxColumn.milestone: 28,
    OcptProductionXlsxColumn.task: 48,
    OcptProductionXlsxColumn.start: 14,
    OcptProductionXlsxColumn.deadline: 14,
    OcptProductionXlsxColumn.status: 16,
    OcptProductionXlsxColumn.people: 40,
  };

  /// Class constructor
  const OcptProductionXlsxExportService({required super.logger});

  /// Get the `.xlsx` file name to suggest for the tasks of the project named [projectName],
  /// told apart by [suffix].
  String xlsxFileName({required String projectName, required String suffix}) =>
      ocptExportFileNameOf(
        projectName: projectName,
        suffix: suffix,
        extension: OcptShotListXlsxExportService.xlsxFileExtension,
      );

  /// Build the workbook holding the tasks of [plan], the people named by [personNameById], and
  /// return its bytes.
  ResultWithStatus<OcptXlsxExportStatus, Uint8List> generate({
    required OcptProductionPlan plan,
    required Map<String, String> personNameById,
    required OcptProductionXlsxLabels labels,
  }) {
    final excel = Excel.createExcel();
    final sheetName = labels.sheetName.trim().isEmpty ? fallbackSheetName : labels.sheetName;
    final defaultSheetName = excel.getDefaultSheet();
    if (defaultSheetName != null && defaultSheetName != sheetName) {
      excel.rename(defaultSheetName, sheetName);
    }

    final sheet = excel[sheetName];
    sheet.appendRow([
      for (final column in OcptProductionXlsxColumn.values)
        TextCellValue(labels.headers[column] ?? ""),
    ]);
    for (final column in OcptProductionXlsxColumn.values) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: column.index, rowIndex: 0)).cellStyle =
          CellStyle(bold: true);
      sheet.setColumnWidth(column.index, _columnWidths[column]!);
    }

    final rows = ocptProductionRows(
      plan: plan,
      filter: const OcptProductionEveryoneFilter(),
      collapsedMilestoneIds: const {},
    );
    for (final row in rows.whereType<OcptProductionTaskRow>()) {
      final OcptProductionTaskRow(:task, :milestone) = row;
      sheet.appendRow([
        for (final column in OcptProductionXlsxColumn.values)
          switch (column) {
            OcptProductionXlsxColumn.milestone => TextCellValue(_milestoneName(milestone, labels)),
            OcptProductionXlsxColumn.task => TextCellValue(
              task.title.isEmpty ? labels.unnamedTask : task.title,
            ),
            OcptProductionXlsxColumn.start => _dateCell(task.startDate),
            OcptProductionXlsxColumn.deadline => _dateCell(task.deadline),
            OcptProductionXlsxColumn.status => TextCellValue(labels.statuses[task.status] ?? ""),
            OcptProductionXlsxColumn.people => TextCellValue(
              [
                for (final id in task.assigneeIds)
                  if (personNameById[id] case final name?)
                    if (name.isEmpty) labels.unnamedPerson else name,
              ].join(", "),
            ),
          },
      ]);
    }

    final bytes = excel.encode();
    if (bytes == null) {
      return const ResultWithStatus(status: OcptXlsxExportStatus.encodingFailed);
    }

    return ResultWithStatus(status: OcptXlsxExportStatus.ok, value: Uint8List.fromList(bytes));
  }

  /// Get the name of the group [milestone] heads, or of the group of none.
  String _milestoneName(OcptMilestone? milestone, OcptProductionXlsxLabels labels) {
    if (milestone == null) {
      return labels.noMilestone;
    }

    return milestone.name.isEmpty ? labels.unnamedMilestone : milestone.name;
  }

  /// Get the cell holding the day [date].
  DateCellValue _dateCell(DateTime date) =>
      DateCellValue(year: date.year, month: date.month, day: date.day);
}
