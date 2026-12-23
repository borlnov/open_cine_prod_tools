// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_export_entry.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_export_document.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_state.dart';

/// Build the four entries the toolbar's `Export` button offers: the shot list workbook and the
/// scenario coverage PDF, unavailable while the shot list holds no shot at all — there would be
/// nothing in the workbook but its header row, and nothing to annotate the screenplay with — and
/// the storyboard PDF and the floor plans PDF, each unavailable for its own, narrower reason:
/// a shot list can hold shots without holding a single panel,
/// or without a single camera placed on any of its floor plans.
List<OcptWorkspaceExportEntry<OcptShotListExportDocument>> ocptShotListExportEntriesOf(
  Tr tr,
  OcptShotListState state,
) {
  final unavailableReason = state.totalShotCount > 0 ? null : tr.shotListExportUnavailableReason;

  return [
    OcptWorkspaceExportEntry<OcptShotListExportDocument>(
      value: OcptShotListExportDocument.xlsx,
      title: tr.shotListExportXlsxTitle,
      description: tr.shotListExportXlsxDescription,
      formatLabel: "XLSX",
      unavailableReason: state.totalRowCount > 0 ? null : tr.shotListExportUnavailableReason,
    ),
    OcptWorkspaceExportEntry<OcptShotListExportDocument>(
      value: OcptShotListExportDocument.coverage,
      title: tr.shotListExportCoverageTitle,
      description: tr.shotListExportCoverageDescription,
      formatLabel: "PDF",
      unavailableReason: unavailableReason,
    ),
    OcptWorkspaceExportEntry<OcptShotListExportDocument>(
      value: OcptShotListExportDocument.storyboard,
      title: tr.shotListExportStoryboardTitle,
      description: tr.shotListExportStoryboardDescription,
      formatLabel: "PDF",
      unavailableReason: state.hasAnyStoryboardPanel
          ? null
          : tr.shotListExportStoryboardUnavailableReason,
    ),
    OcptWorkspaceExportEntry<OcptShotListExportDocument>(
      value: OcptShotListExportDocument.floorPlans,
      title: tr.shotListExportFloorPlansTitle,
      description: tr.shotListExportFloorPlansDescription,
      formatLabel: "PDF",
      unavailableReason: state.hasAnyFloorPlanCamera
          ? null
          : tr.shotListExportFloorPlansUnavailableReason,
    ),
  ];
}
