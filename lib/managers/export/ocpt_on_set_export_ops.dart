// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:ui';

import 'package:open_cine_prod_tools/managers/export/services/ocpt_export_write_service.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_pdf_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_export_outcome.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_report_labels.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report.dart';

/// The exports of the on-set mode: each one renders its document and hands the bytes to the write
/// funnel.
abstract final class OcptOnSetExportOps {
  /// Render [report] via [scriptReportPdfService] and show the native save dialog to write it out.
  ///
  /// [labels] carries every localized string the document holds, the file name's suffix included,
  /// and [fileTypeLabel] the one the native dialog needs: this manager has no `Tr` of its own. It
  /// is a **single** file, through `pickSaveLocation`. Returns the write funnel's own outcome, or
  /// null if the user cancelled or the save failed (failures are logged; the OS dialog already
  /// reported a cancellation to the user).
  static Future<OcptExportOutcome?> exportScriptReport({
    required OcptScriptReport report,
    required OcptPageSetup pageSetup,
    required OcptScriptReportLabels labels,
    required String projectName,
    required bool includeTitlePage,
    required String fileTypeLabel,
    Rect? shareAnchor,
    required OcptExportWriteService writer,
    required OcptScriptReportPdfService scriptReportPdfService,
  }) async {
    final bytes = await scriptReportPdfService.generate(
      report: report,
      pageSetup: pageSetup,
      labels: labels,
      projectName: projectName,
      includeTitlePage: includeTitlePage,
    );

    return writer.writeToPickedLocation(
      suggestedFileName: scriptReportPdfService.scriptReportFileName(
        projectName: projectName,
        labels: labels,
        report: report,
      ),
      fileTypeLabel: fileTypeLabel,
      extensions: const ["pdf"],
      bytes: bytes,
      shareAnchor: shareAnchor,
    );
  }
}
