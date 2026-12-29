// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_timeline_labels.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_xlsx_labels.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_xlsx_column.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';

/// Get the words and date formats of the production timeline told as of [today], limited to the
/// person named [personName], or null for everyone.
OcptProductionTimelineLabels ocptProductionTimelineLabelsOf(
  BuildContext context, {
  required DateTime today,
  required String? personName,
}) {
  final tr = Tr.of(context);
  final locale = Localizations.localeOf(context).toString();

  return OcptProductionTimelineLabels(
    documentTitle: tr.productionExportTimelineTitle,
    personName: personName,
    asOf: tr.productionExportAsOf(DateFormat.yMMMMd(locale).format(today)),
    taskHeader: tr.productionExportTaskHeader,
    statusHeader: tr.productionExportStatusHeader,
    noMilestone: tr.productionNoMilestoneGroup,
    unnamedTask: tr.productionUnnamedTask,
    unnamedMilestone: tr.productionUnnamedMilestone,
    statuses: _statusLabelsOf(tr),
    late: tr.productionTimelineLegendLate,
    afterMilestone: tr.productionTimelineAfterMilestonePill,
    legendShooting: tr.productionExportLegendShooting,
    legendMilestone: tr.productionExportMilestoneHeader,
    legendToday: tr.productionExportLegendToday,
    emptyNote: tr.productionExportEmptyNote,
    fileNameSuffix: tr.productionExportTimelineFileNameSuffix,
    monthLabel: DateFormat.yMMM(locale).format,
    dateLabel: DateFormat.yMMMd(locale).format,
  );
}

/// Get the words of the tasks workbook.
OcptProductionXlsxLabels ocptProductionXlsxLabelsOf(BuildContext context) {
  final tr = Tr.of(context);

  return OcptProductionXlsxLabels(
    sheetName: tr.productionExportSheetName,
    headers: {
      OcptProductionXlsxColumn.milestone: tr.productionExportMilestoneHeader,
      OcptProductionXlsxColumn.task: tr.productionExportTaskHeader,
      OcptProductionXlsxColumn.start: tr.productionExportStartHeader,
      OcptProductionXlsxColumn.deadline: tr.productionExportDeadlineHeader,
      OcptProductionXlsxColumn.status: tr.productionExportStatusHeader,
      OcptProductionXlsxColumn.people: tr.productionExportPeopleHeader,
    },
    noMilestone: tr.productionNoMilestoneGroup,
    unnamedTask: tr.productionUnnamedTask,
    unnamedMilestone: tr.productionUnnamedMilestone,
    unnamedPerson: tr.resourcesUnnamedPerson,
    statuses: _statusLabelsOf(tr),
    fileNameSuffix: tr.productionExportWorkbookFileNameSuffix,
  );
}

/// Get the word of every status.
Map<OcptTaskStatus, String> _statusLabelsOf(Tr tr) => {
  for (final status in OcptTaskStatus.values) status: ocptTaskStatusLabel(tr, status),
};
