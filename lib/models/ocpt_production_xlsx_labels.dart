// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/types/ocpt_production_xlsx_column.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

/// Every word the tasks workbook holds, resolved by the mode.
class OcptProductionXlsxLabels {
  /// The name of the sheet.
  final String sheetName;

  /// The heading of each column.
  final Map<OcptProductionXlsxColumn, String> headers;

  /// The name of the group of the tasks that have no milestone.
  final String noMilestone;

  /// What stands for the title of a task that has none.
  final String unnamedTask;

  /// What stands for the name of a milestone that has none.
  final String unnamedMilestone;

  /// What stands for the name of a person who has none.
  final String unnamedPerson;

  /// The word of each status.
  final Map<OcptTaskStatus, String> statuses;

  /// The word telling the file apart from the app's other documents.
  final String fileNameSuffix;

  /// Class constructor
  const OcptProductionXlsxLabels({
    required this.sheetName,
    required this.headers,
    required this.noMilestone,
    required this.unnamedTask,
    required this.unnamedMilestone,
    required this.unnamedPerson,
    required this.statuses,
    required this.fileNameSuffix,
  });
}
