// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:ui';

import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_courier_prime_fonts_loader.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_export_write_service.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_production_timeline_pdf_service.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_production_xlsx_export_service.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_shot_list_xlsx_export_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_export_outcome.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_timeline_labels.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_xlsx_labels.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';

/// What an export is built from: the funnel its file is written through, the fonts the PDF
/// renderers share and the logger the services' own hang from.
typedef OcptExportWiring = ({
  OcptExportWriteService writer,
  OcptCourierPrimeFontsLoader fontsLoader,
  LogsHelper logger,
});

/// The exports of the production mode, with the two services that build their documents: a part of
/// `OcptExportManager`, which gives it the write funnel, the fonts and the logger every other
/// export uses.
mixin MixinOcptProductionExports on AbsWithLifeCycle {
  /// The service rendering the production timeline PDF.
  late final OcptProductionTimelinePdfService productionTimelinePdfService =
      OcptProductionTimelinePdfService(
        logger: exportWiring.logger.createSubLogger(subCategory: 'production_timeline_pdf'),
        fontsLoader: exportWiring.fontsLoader,
      );

  /// The service building the tasks workbook.
  late final OcptProductionXlsxExportService productionXlsxExportService =
      OcptProductionXlsxExportService(
        logger: exportWiring.logger.createSubLogger(subCategory: 'production_xlsx_export'),
      );

  /// {@template open_cine_prod_tools.MixinOcptProductionExports.exportWiring}
  /// What the manager's own exports are built from, shared with these.
  /// {@endtemplate}
  @protected
  OcptExportWiring get exportWiring;

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  ///
  /// Initialises the two services of the production's exports.
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    await productionTimelinePdfService.initLifeCycle();
    await productionXlsxExportService.initLifeCycle();
  }

  /// Render the timeline of [plan] and show the native save dialog to write it out.
  Future<OcptExportOutcome?> exportProductionTimeline({
    required OcptProductionPlan plan,
    required Map<String, String> initialsById,
    required List<OcptShootingDay> shootingDays,
    required DateTime today,
    required OcptPageSetup pageSetup,
    required OcptProductionTimelineLabels labels,
    required String projectName,
    required String fileTypeLabel,
    Rect? shareAnchor,
  }) async {
    final bytes = await productionTimelinePdfService.generate(
      plan: plan,
      initialsById: initialsById,
      shootingDays: shootingDays,
      today: today,
      pageSetup: pageSetup,
      labels: labels,
      projectName: projectName,
    );

    return exportWiring.writer.writeToPickedLocation(
      suggestedFileName: productionTimelinePdfService.timelineFileName(
        projectName: projectName,
        suffix: labels.fileNameSuffix,
      ),
      fileTypeLabel: fileTypeLabel,
      extensions: const ["pdf"],
      bytes: bytes,
      shareAnchor: shareAnchor,
    );
  }

  /// Build the workbook of the tasks of [plan] and show the native save dialog to write it out.
  Future<OcptExportOutcome?> exportProductionWorkbook({
    required OcptProductionPlan plan,
    required Map<String, String> personNameById,
    required OcptProductionXlsxLabels labels,
    required String projectName,
    required String fileTypeLabel,
    Rect? shareAnchor,
  }) => exportWiring.writer.writeWorkbookToPickedLocation(
    suggestedFileName: productionXlsxExportService.xlsxFileName(
      projectName: projectName,
      suffix: labels.fileNameSuffix,
    ),
    fileTypeLabel: fileTypeLabel,
    extensions: const [OcptShotListXlsxExportService.xlsxFileExtension],
    workbook: productionXlsxExportService.generate(
      plan: plan,
      personNameById: personNameById,
      labels: labels,
    ),
    shareAnchor: shareAnchor,
  );

  /// {@macro act_life_cycle.MixinWithLifeCycleDispose.disposeLifeCycle}
  ///
  /// Disposes the two services of the production's exports.
  @override
  Future<void> disposeLifeCycle() async {
    await productionXlsxExportService.disposeLifeCycle();
    await productionTimelinePdfService.disposeLifeCycle();

    return super.disposeLifeCycle();
  }
}
