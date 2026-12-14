// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_courier_prime_fonts_loader.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_export_file_name.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_schedule_pdf_shared.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_page_painter.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_layout.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_style.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_summary_sections.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_table_sections.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_take_cells.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_report_labels.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_script_order.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_sound_take.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// The height, in points, a page's running head and foot take from its content.
const double _headFootAllowancePt = 60;

/// Render the script supervisor's report: the takes of the shooting days, shot by shot, in
/// landscape.
///
/// This service only draws: every rule (which takes, in which order, which figures, which words)
/// lives in the model `ocptBuildScriptReport` builds, and it is handed the finished
/// [OcptScriptReport]. It is owned by `OcptExportManager` and reached through it.
///
/// **Each day of the shooting order starts a page of its own**, under a running head naming the
/// project, the document and the day, with the legend and the page number at the foot of every
/// page. The report is read on a photocopy: it is black on white, a circled take is a number in a
/// drawn ring, an unverified number is in italics followed by a question mark, and nothing is
/// carried by a colour.
class OcptScriptReportPdfService extends AbsOcptService {
  /// The loader the embedded Courier Prime font set is read through.
  final OcptCourierPrimeFontsLoader fontsLoader;

  /// Create an [OcptScriptReportPdfService].
  ///
  /// Pass the manager's own [fontsLoader] so every export of the app session shares one font cache;
  /// a service built without one gets a loader of its own.
  OcptScriptReportPdfService({required super.logger, OcptCourierPrimeFontsLoader? fontsLoader})
    : fontsLoader = fontsLoader ?? OcptCourierPrimeFontsLoader();

  /// Get the `.pdf` file name to suggest when exporting [report] of [projectName].
  ///
  /// The day tag is part of the name when the report holds a single day, the way a booklet of sides
  /// is named: two days saved into the same folder must not overwrite one another.
  String scriptReportFileName({
    required String projectName,
    required OcptScriptReportLabels labels,
    required OcptScriptReport report,
  }) => ocptExportFileNameOf(
    projectName: projectName,
    suffix: labels.fileNameSuffix,
    episodeTag: report.days.length == 1
        ? "${labels.dayTagPrefix}${report.days.single.dayNumber}"
        : null,
    extension: "pdf",
  );

  /// Render [report], returning the PDF's bytes.
  ///
  /// A [report] with no day prints one page holding [OcptScriptReportLabels.emptyDocumentNote],
  /// after the title page when [includeTitlePage] asks for one. [exportDate] is the moment every
  /// page's running head prints; it defaults to the moment this method runs and is resolved once.
  Future<Uint8List> generate({
    required OcptScriptReport report,
    required OcptPageSetup pageSetup,
    required OcptScriptReportLabels labels,
    required String projectName,
    required bool includeTitlePage,
    DateTime? exportDate,
  }) async {
    final painter = OcptScriptPagePainter(
      metrics: pageSetup.toMetrics(),
      fonts: await fontsLoader.load(),
    );
    final format = _landscapePageFormat(painter);
    final layout = OcptScriptReportLayout(
      painter: painter,
      labels: labels,
      contentWidthPt: format.width - format.marginLeft - format.marginRight,
      contentHeightPt:
          format.height - format.marginTop - format.marginBottom - _headFootAllowancePt,
    );
    final stamp =
        "${labels.versionLabel} ${ocptScheduleGeneratedAtStamp(exportDate ?? DateTime.now())}";
    final pdfDocument = pw.Document();

    if (includeTitlePage) {
      pdfDocument.addPage(_titlePage(layout, projectName, stamp));
    }

    if (report.isEmpty) {
      pdfDocument.addPage(
        _page(
          layout: layout,
          format: format,
          projectName: projectName,
          headRight: stamp,
          children: [
            pw.Text(
              labels.emptyDocumentNote,
              style: layout.style(ocptScriptReportHeadingFontSizePt),
            ),
          ],
        ),
      );

      return pdfDocument.save();
    }

    if (report.isShootingOrder) {
      for (final (index, day) in report.days.indexed) {
        pdfDocument.addPage(
          _page(
            layout: layout,
            format: format,
            projectName: projectName,
            headRight: stamp,
            dayTitle: _dayTitle(labels, day),
            children: [
              if (index == 0 && report.hasShootingHeading)
                _partHeading(layout, labels.partShootingOrder),
              ..._dayBody(layout, day),
              ..._closing(layout, day.closingTakes),
            ],
          ),
        );
      }
    }

    final scriptOrder = report.scriptOrder;
    if (scriptOrder != null) {
      pdfDocument.addPage(
        _page(
          layout: layout,
          format: format,
          projectName: projectName,
          headRight: stamp,
          children: [
            if (!report.isShootingOrder)
              for (final day in report.days) ..._dayHeaderAndSummary(layout, day),
            if (report.hasScriptHeading) _partHeading(layout, labels.partScriptOrder),
            ..._scriptOrderBody(layout, scriptOrder),
          ],
        ),
      );
    }

    return pdfDocument.save();
  }

  /// Build the document's own title page: its name, the project and the moment of the export.
  pw.Page _titlePage(OcptScriptReportLayout layout, String projectName, String stamp) => pw.Page(
    pageFormat: _portraitPageFormat(layout.painter),
    build: (context) => pw.Center(
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        children: [
          pw.Text(
            layout.labels.documentTitle,
            textAlign: pw.TextAlign.center,
            style: layout.style(ocptScriptReportCoverFontSizePt, isBold: true),
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            projectName,
            textAlign: pw.TextAlign.center,
            style: layout.style(ocptScriptReportHeadingFontSizePt),
          ),
          pw.SizedBox(height: 32),
          pw.Text(stamp, style: layout.style(ocptScriptReportSmallFontSizePt)),
        ],
      ),
    ),
  );

  /// Build a landscape page flow holding [children], under a running head, above the legend and
  /// the page number.
  pw.MultiPage _page({
    required OcptScriptReportLayout layout,
    required PdfPageFormat format,
    required String projectName,
    required String headRight,
    required List<pw.Widget> children,
    String? dayTitle,
  }) => pw.MultiPage(
    pageFormat: format,
    maxPages: 400,
    header: (context) => _runningHead(layout, projectName, dayTitle, headRight),
    footer: (context) => _footer(layout, context),
    build: (context) => children,
  );

  /// Build the running head of a page: the project and the document, the day, the issue stamp.
  pw.Widget _runningHead(
    OcptScriptReportLayout layout,
    String projectName,
    String? dayTitle,
    String stamp,
  ) {
    final style = layout.style(ocptScriptReportSmallFontSizePt);

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text("$projectName — ${layout.labels.documentTitle}", style: style),
            if (dayTitle != null) pw.Text(dayTitle, style: style),
            pw.Text(stamp, style: style),
          ],
        ),
        pw.Divider(color: ocptScriptReportInkColor, thickness: 0.5, height: 8),
      ],
    );
  }

  /// Build the foot of a page: the legend, then the page number.
  pw.Widget _footer(OcptScriptReportLayout layout, pw.Context context) {
    final labels = layout.labels;
    final style = layout.style(ocptScriptReportSmallFontSizePt);

    return pw.Column(
      children: [
        pw.Divider(color: ocptScriptReportInkColor, thickness: 0.5, height: 8),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Row(
              children: [
                OcptScriptReportTakeCells.ringSample(),
                pw.SizedBox(width: 3),
                pw.Text(labels.legendCircled, style: style),
                pw.SizedBox(width: 12),
                pw.Text(labels.legendVerdict, style: style),
                pw.SizedBox(width: 12),
                pw.Text("? ${labels.legendUnverified}", style: style),
                pw.SizedBox(width: 12),
                pw.Text(labels.legendNoSound, style: style),
              ],
            ),
            pw.Text("${context.pageNumber} / ${context.pagesCount}", style: style),
          ],
        ),
      ],
    );
  }

  /// Build the title of [day]: its tag and its date.
  String _dayTitle(OcptScriptReportLabels labels, OcptScriptReportDay day) =>
      "${labels.dayTagPrefix}${day.dayNumber} — ${labels.dateLabel(day.date)}";

  /// Build the heading of a part of the report.
  pw.Widget _partHeading(OcptScriptReportLayout layout, String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 6, bottom: 2),
    child: pw.Text(text, style: layout.style(ocptScriptReportCoverFontSizePt / 2, isBold: true)),
  );

  /// Build the title and the summary of [day].
  List<pw.Widget> _dayHeaderAndSummary(OcptScriptReportLayout layout, OcptScriptReportDay day) => [
    pw.SizedBox(height: 6),
    pw.Text(
      _dayTitle(layout.labels, day),
      style: layout.style(ocptScriptReportHeadingFontSizePt + 2, isBold: true),
    ),
    pw.SizedBox(height: 4),
    OcptScriptReportSummarySections.summary(layout, day.summary),
    if (!day.hasTakes) ...[
      pw.SizedBox(height: 6),
      pw.Text(layout.labels.emptyDayNote, style: layout.style(ocptScriptReportBodyFontSizePt)),
    ],
  ];

  /// Build the body of a day of the shooting order: its summary, then its shots.
  List<pw.Widget> _dayBody(OcptScriptReportLayout layout, OcptScriptReportDay day) => [
    ..._dayHeaderAndSummary(layout, day),
    for (final shot in day.shots)
      ...OcptScriptReportTableSections.shotBlock(
        layout: layout,
        shot: shot,
        columns: day.columns,
        hasDayColumn: false,
        dayTagOf: (number) => "${layout.labels.dayTagPrefix}$number",
      ),
  ];

  /// Build the body of the script order: its sequences and its closing list.
  List<pw.Widget> _scriptOrderBody(
    OcptScriptReportLayout layout,
    OcptScriptReportScriptOrder order,
  ) => [
    for (final sequence in order.sequences)
      for (final (index, shot) in sequence.shots.indexed)
        ...OcptScriptReportTableSections.shotBlock(
          layout: layout,
          shot: shot,
          columns: order.columns,
          hasDayColumn: order.hasDayColumn,
          dayTagOf: (number) => "${layout.labels.dayTagPrefix}$number",
          isUnderSequence: true,
          sequenceLine: index == 0
              ? [
                  "${layout.labels.wordSequence} ${sequence.number}",
                  sequence.heading,
                ].where((part) => part.trim().isNotEmpty).join(" · ")
              : null,
        ),
    ..._closing(layout, order.closingTakes),
  ];

  /// Build the closing list of sound-only takes, nothing when there are none.
  List<pw.Widget> _closing(
    OcptScriptReportLayout layout,
    List<OcptScriptReportSoundTake> closingTakes,
  ) => [
    if (closingTakes.isNotEmpty) ...[
      pw.SizedBox(height: 10),
      pw.Text(
        layout.labels.headingClosing,
        style: layout.style(ocptScriptReportHeadingFontSizePt, isBold: true),
      ),
      pw.SizedBox(height: 3),
      OcptScriptReportTableSections.soundTable(layout, closingTakes, isDetailed: true),
    ],
  ];

  /// Get the portrait page format of the title page.
  PdfPageFormat _portraitPageFormat(OcptScriptPagePainter painter) => PdfPageFormat(
    painter.pageWidthPt,
    painter.pageHeightPt,
    marginLeft: painter.marginRightPt,
    marginTop: painter.marginTopPt,
    marginRight: painter.marginRightPt,
    marginBottom: painter.marginRightPt,
  );

  /// Get the landscape page format, the width and the height of the painter's swapped.
  PdfPageFormat _landscapePageFormat(OcptScriptPagePainter painter) => PdfPageFormat(
    painter.pageHeightPt,
    painter.pageWidthPt,
    marginLeft: painter.marginRightPt,
    marginTop: painter.marginTopPt,
    marginRight: painter.marginRightPt,
    marginBottom: painter.marginRightPt,
  );
}
