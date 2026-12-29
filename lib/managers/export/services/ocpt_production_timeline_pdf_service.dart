// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_courier_prime_fonts.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_courier_prime_fonts_loader.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_export_file_name.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_page_painter.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_person_filter.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_timeline_labels.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_print_axis.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_rows.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_scale.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// The margin, in points, around every page: narrower than a screenplay's, a timeline being wide.
const double _marginPt = 36;

/// The height, in points, of one row of the plan.
const double _rowHeightPt = 16;

/// The height, in points, of the row of month labels.
const double _scaleHeightPt = 20;

/// The width, in points, of the column of names.
const double _nameWidthPt = 214;

/// The width, in points, of the column of statuses.
const double _statusWidthPt = 114;

/// The indent, in points, of a task under its milestone.
const double _taskIndentPt = 10;

/// The font size, in points, of a row.
const double _fontSizePt = 8;

/// The font size, in points, of the statuses, the labels and the legend.
const double _smallFontSizePt = 7;

/// The advance of one Courier character, as a part of the font size.
const double _charWidthEm = 0.6;

/// The colour of the rules.
const PdfColor _ruleColor = PdfColor.fromInt(0xFFD0D0D0);

/// The colour of the muted words.
const PdfColor _mutedColor = PdfColor.fromInt(0xFF5E5E5E);

/// The band behind a milestone's row.
const PdfColor _bandColor = PdfColor.fromInt(0xFFEDEDED);

/// The fill of a task in progress.
const PdfColor _inProgressColor = PdfColor.fromInt(0xFF6C5CE7);

/// The fill of a finished task.
const PdfColor _doneColor = PdfColor.fromInt(0xFFA8D2BA);

/// The outline of a bar.
const PdfColor _outlineColor = PdfColor.fromInt(0xFF55525C);

/// The outline of a late task.
const PdfColor _lateColor = PdfColor.fromInt(0xFFB3261E);

/// The mark of a task due after its milestone.
const PdfColor _afterColor = PdfColor.fromInt(0xFFB4601C);

/// The wash of the shooting days.
const PdfColor _shootingColor = PdfColor.fromInt(0xFFFBE3CB);

/// The most pages a document may take.
const int _maxPages = 1000;

/// Render the production timeline: the milestones, the tasks with the initials of the people on
/// them and the shooting days, on landscape pages at the project's page format.
///
/// This is pure rendering logic with no dialog or file-system access of its own, owned by
/// `OcptExportManager`. The rows are those of the timeline on screen
/// ([ocptProductionRows]), and what is wrong with a task is written in words as well as drawn, so
/// that the document reads the same once printed in black and white. The month scale repeats on
/// every page.
class OcptProductionTimelinePdfService extends AbsOcptService {
  /// The loader the embedded Courier Prime font set is read through.
  final OcptCourierPrimeFontsLoader fontsLoader;

  /// Create an [OcptProductionTimelinePdfService].
  OcptProductionTimelinePdfService({
    required super.logger,
    OcptCourierPrimeFontsLoader? fontsLoader,
  }) : fontsLoader = fontsLoader ?? OcptCourierPrimeFontsLoader();

  /// Get the `.pdf` file name to suggest for the timeline of the project named [projectName],
  /// told apart by [suffix].
  String timelineFileName({required String projectName, required String suffix}) =>
      ocptExportFileNameOf(projectName: projectName, suffix: suffix, extension: "pdf");

  /// Render the timeline of [plan] as of [today], and return the PDF's bytes.
  ///
  /// The people are written as the initials [initialsById] gives them, and the days of
  /// [shootingDays] that are not cancelled are washed. A plan holding nothing still makes one
  /// page, which says so.
  Future<Uint8List> generate({
    required OcptProductionPlan plan,
    required Map<String, String> initialsById,
    required List<OcptShootingDay> shootingDays,
    required DateTime today,
    required OcptPageSetup pageSetup,
    required OcptProductionTimelineLabels labels,
    required String projectName,
  }) async {
    final painter = OcptScriptPagePainter(
      metrics: pageSetup.toMetrics(),
      fonts: await fontsLoader.load(),
    );
    final fonts = painter.fonts;
    final pageFormat = PdfPageFormat(
      painter.pageHeightPt,
      painter.pageWidthPt,
      marginAll: _marginPt,
    );
    final contentWidth = pageFormat.width - 2 * _marginPt;
    final chartWidth = contentWidth - _nameWidthPt - _statusWidthPt;
    final axis = ocptProductionPrintAxis(plan: plan, width: chartWidth);
    final document = pw.Document();

    final rows = ocptProductionRows(
      plan: plan,
      filter: const OcptProductionEveryoneFilter(),
      collapsedMilestoneIds: const {},
    );
    final spans = ocptShootingSpans(shootingDays);

    pw.Widget rowOf(OcptProductionRow row) => switch (row) {
      OcptProductionMilestoneRow(:final milestone) => _milestoneRow(
        fonts: fonts,
        labels: labels,
        milestone: milestone,
        axis: axis!,
        chartWidth: chartWidth,
        spans: spans,
        today: today,
      ),
      OcptProductionTaskRow(:final task, :final milestone) => _taskRow(
        fonts: fonts,
        labels: labels,
        task: task,
        milestone: milestone,
        initialsById: initialsById,
        axis: axis!,
        chartWidth: chartWidth,
        spans: spans,
        today: today,
      ),
    };

    final children = <pw.Widget>[];
    for (var index = 0; index < rows.length; index++) {
      final row = rows[index];
      // A heading is never left at the foot of a page without its first task.
      if (row is OcptProductionMilestoneRow && row.tasks.isNotEmpty) {
        children.add(
          pw.Inseparable(child: pw.Column(children: [rowOf(row), rowOf(rows[++index])])),
        );
      } else {
        children.add(rowOf(row));
      }
    }

    document.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        maxPages: _maxPages,
        header: (context) => _header(
          fonts: fonts,
          labels: labels,
          projectName: projectName,
          contentWidth: contentWidth,
          chartWidth: chartWidth,
          axis: axis,
        ),
        footer: (context) =>
            _footer(fonts: fonts, labels: labels, context: context, width: contentWidth),
        build: (context) => axis == null
            ? [
                pw.SizedBox(height: 12),
                pw.Text(
                  labels.emptyNote,
                  style: pw.TextStyle(font: fonts.regular, fontSize: _fontSizePt),
                ),
              ]
            : children,
      ),
    );

    return document.save();
  }

  /// Build the head of a page: the project, what the document is, and the scale of its months.
  pw.Widget _header({
    required OcptCourierPrimeFonts fonts,
    required OcptProductionTimelineLabels labels,
    required String projectName,
    required double contentWidth,
    required double chartWidth,
    required OcptProductionPrintAxis? axis,
  }) {
    final small = pw.TextStyle(font: fonts.bold, fontSize: _smallFontSizePt, color: _mutedColor);
    final subtitle = [labels.documentTitle, ?labels.personName, labels.asOf].join(" · ");
    int fitted(double size) => (contentWidth / (size * _charWidthEm)).floor();

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Text(
          ocptProductionCutToFit(projectName, fitted(13)),
          style: pw.TextStyle(font: fonts.bold, fontSize: 13),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          ocptProductionCutToFit(subtitle, fitted(_fontSizePt)),
          style: pw.TextStyle(font: fonts.regular, fontSize: _fontSizePt),
        ),
        pw.SizedBox(height: 8),
        if (axis != null)
          pw.Container(
            height: _scaleHeightPt,
            decoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: _outlineColor, width: 0.8)),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.SizedBox(width: _nameWidthPt, child: _heading(labels.taskHeader, small)),
                pw.SizedBox(width: _statusWidthPt, child: _heading(labels.statusHeader, small)),
                pw.SizedBox(
                  width: chartWidth,
                  height: _scaleHeightPt,
                  child: pw.Stack(
                    children: [
                      for (final (x, label) in _monthLabelsOf(axis, labels, chartWidth))
                        pw.Positioned(
                          left: x + 2,
                          bottom: 1,
                          child: pw.Text(label, style: small),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// Build the heading [label] of a column, clear of the rule under it.
  pw.Widget _heading(String label, pw.TextStyle style) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 3),
    child: pw.Text(label, style: style),
  );

  /// Get the month labels of [axis] with their places, each far enough from the next and from the
  /// right edge to be read.
  List<(double, String)> _monthLabelsOf(
    OcptProductionPrintAxis axis,
    OcptProductionTimelineLabels labels,
    double chartWidth,
  ) {
    final (:scale, :monthStep) = axis;
    final found = <(double, String)>[];
    for (final month in _monthsOf(scale)) {
      final isFirst = month == scale.firstDay;
      if (!isFirst && !_isOnStep(month, monthStep)) {
        continue;
      }

      final label = monthStep >= 12 ? "${month.year}" : labels.monthLabel(month);
      final x = scale.xOf(month);
      final needed = label.length * _smallFontSizePt * _charWidthEm + 6;
      if (x + needed > chartWidth && !isFirst) {
        continue;
      }

      // The first label gives way to a labelled month too close to it.
      if (found.isNotEmpty && x - found.last.$1 < needed) {
        found.removeLast();
      }
      found.add((x, label));
    }

    return found;
  }

  /// Get the first day of every month of [scale].
  Iterable<DateTime> _monthsOf(OcptProductionScale scale) sync* {
    for (
      var month = scale.firstDay;
      !month.isAfter(scale.lastDay);
      month = DateTime(month.year, month.month + 1)
    ) {
      yield month;
    }
  }

  /// Tell whether [month] is one of those labelled every [monthStep] months.
  bool _isOnStep(DateTime month, int monthStep) =>
      (month.year * 12 + month.month - 1) % monthStep == 0;

  /// Build the row heading the tasks of [milestone], or of none.
  pw.Widget _milestoneRow({
    required OcptCourierPrimeFonts fonts,
    required OcptProductionTimelineLabels labels,
    required OcptMilestone? milestone,
    required OcptProductionPrintAxis axis,
    required double chartWidth,
    required List<OcptTaskDates> spans,
    required DateTime today,
  }) {
    final name = milestone == null
        ? labels.noMilestone
        : (milestone.name.isEmpty ? labels.unnamedMilestone : milestone.name);
    final date = milestone == null ? "" : " · ${labels.dateLabel(milestone.date)}";
    final available =
        ((_nameWidthPt + _statusWidthPt - 4) / (_fontSizePt * _charWidthEm)).floor() - date.length;

    return pw.Container(
      height: _rowHeightPt,
      color: _bandColor,
      child: pw.Row(
        children: [
          pw.SizedBox(
            width: _nameWidthPt + _statusWidthPt,
            child: pw.Padding(
              padding: const pw.EdgeInsets.only(left: 2),
              child: pw.Text(
                "${ocptProductionCutToFit(name, available)}$date",
                style: pw.TextStyle(font: fonts.bold, fontSize: _fontSizePt),
              ),
            ),
          ),
          pw.CustomPaint(
            size: PdfPoint(chartWidth, _rowHeightPt),
            painter: (canvas, size) {
              _paintBackground(canvas, size, axis, spans, today);
              if (milestone != null) {
                _paintDiamond(
                  canvas,
                  axis.scale.xOf(milestone.date) + axis.scale.dayWidth / 2,
                  size.y / 2,
                );
              }
            },
          ),
        ],
      ),
    );
  }

  /// Build the row of [task], under [milestone] or none.
  pw.Widget _taskRow({
    required OcptCourierPrimeFonts fonts,
    required OcptProductionTimelineLabels labels,
    required OcptTask task,
    required OcptMilestone? milestone,
    required Map<String, String> initialsById,
    required OcptProductionPrintAxis axis,
    required double chartWidth,
    required List<OcptTaskDates> spans,
    required DateTime today,
  }) {
    final isLate = ocptTaskIsLate(task, today);
    final isAfter = ocptTaskIsAfterMilestone(task, milestone);
    final status = [
      labels.statuses[task.status] ?? "",
      if (isLate) labels.late else if (isAfter) labels.afterMilestone,
    ].join(" · ");
    final initials = _initialsOf(task, initialsById);
    final charWidth = _fontSizePt * _charWidthEm;
    final available =
        ((_nameWidthPt - _taskIndentPt - 6) / charWidth).floor() -
        (initials.isEmpty ? 0 : initials.length + 1);
    final title = task.title.isEmpty ? labels.unnamedTask : task.title;
    final style = pw.TextStyle(font: fonts.regular, fontSize: _fontSizePt);

    return pw.Container(
      height: _rowHeightPt,
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: _ruleColor, width: 0.4)),
      ),
      child: pw.Row(
        children: [
          pw.SizedBox(
            width: _nameWidthPt,
            child: pw.Padding(
              padding: const pw.EdgeInsets.only(left: _taskIndentPt, right: 6),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(ocptProductionCutToFit(title, available), style: style),
                  pw.Text(initials, style: style.copyWith(color: _mutedColor)),
                ],
              ),
            ),
          ),
          pw.SizedBox(
            width: _statusWidthPt,
            child: pw.Text(
              ocptProductionCutToFit(
                status,
                (_statusWidthPt / (_smallFontSizePt * _charWidthEm)).floor(),
              ),
              style: pw.TextStyle(
                font: isLate ? fonts.bold : fonts.regular,
                fontSize: _smallFontSizePt,
                color: isLate ? _lateColor : PdfColors.black,
              ),
            ),
          ),
          pw.CustomPaint(
            size: PdfPoint(chartWidth, _rowHeightPt),
            painter: (canvas, size) {
              _paintBackground(canvas, size, axis, spans, today);
              if (milestone != null) {
                _paintMilestoneLine(canvas, size, axis.scale, milestone.date);
              }
              _paintBar(canvas, size, axis.scale, task, isLate: isLate, isAfter: isAfter);
            },
          ),
        ],
      ),
    );
  }

  /// Get the initials of the people on [task], three at most, the others counted.
  String _initialsOf(OcptTask task, Map<String, String> initialsById) {
    final all = [
      for (final id in task.assigneeIds)
        if (initialsById[id] case final initials? when initials.isNotEmpty) initials,
    ];
    return [...all.take(3), if (all.length > 3) "+${all.length - 3}"].join(" ");
  }

  /// Paint what lies behind a row: the shooting days, the months and today.
  ///
  /// The origin of a canvas is at its bottom left.
  void _paintBackground(
    PdfGraphics canvas,
    PdfPoint size,
    OcptProductionPrintAxis axis,
    List<OcptTaskDates> spans,
    DateTime today,
  ) {
    final (:scale, :monthStep) = axis;
    for (final span in spans) {
      final left = math.max<double>(0, scale.xOf(span.start));
      final right = math.min(size.x, scale.xOf(ocptAddDays(span.deadline, 1)));
      if (right > left) {
        canvas
          ..setFillColor(_shootingColor)
          ..drawRect(left, 0, math.max(1, right - left), size.y)
          ..fillPath();
      }
    }

    final isEveryMonthDrawn = scale.dayWidth * 30 >= 8;
    for (final month in _monthsOf(scale)) {
      if (isEveryMonthDrawn || _isOnStep(month, monthStep)) {
        final x = scale.xOf(month);
        canvas
          ..setStrokeColor(_ruleColor)
          ..setLineWidth(0.4)
          ..drawLine(x, 0, x, size.y)
          ..strokePath();
      }
    }

    final x = scale.xOf(today) + scale.dayWidth / 2;
    if (!today.isBefore(scale.firstDay) && !today.isAfter(scale.lastDay)) {
      canvas
        ..setStrokeColor(_inProgressColor)
        ..setLineWidth(1)
        ..drawLine(x, 0, x, size.y)
        ..strokePath();
    }
  }

  /// Paint the dashed line of the milestone falling on [date] across a task's row.
  void _paintMilestoneLine(
    PdfGraphics canvas,
    PdfPoint size,
    OcptProductionScale scale,
    DateTime date,
  ) {
    final x = scale.xOf(date) + scale.dayWidth / 2;
    canvas
      ..saveContext()
      ..setStrokeColor(_outlineColor)
      ..setLineWidth(0.5)
      ..setLineDashPattern([2, 2])
      ..drawLine(x, 0, x, size.y)
      ..strokePath()
      ..restoreContext();
  }

  /// Paint the diamond of a milestone centred on ([x], [y]).
  void _paintDiamond(PdfGraphics canvas, double x, double y) {
    const radius = 4.5;
    canvas
      ..setFillColor(PdfColors.black)
      ..moveTo(x - radius, y)
      ..lineTo(x, y + radius)
      ..lineTo(x + radius, y)
      ..lineTo(x, y - radius)
      ..closePath()
      ..fillPath();
  }

  /// Paint the bar of [task]: white to do, dark in progress, light finished, thickly outlined
  /// when late, its end marked when it is due after its milestone.
  void _paintBar(
    PdfGraphics canvas,
    PdfPoint size,
    OcptProductionScale scale,
    OcptTask task, {
    required bool isLate,
    required bool isAfter,
  }) {
    final dates = ocptTaskShownDates(task);
    final left = scale.xOf(dates.start);
    final width = math.max<double>(2, scale.xOf(ocptAddDays(dates.deadline, 1)) - left);
    const height = 9.0;
    final bottom = (size.y - height) / 2;

    canvas
      ..setFillColor(switch (task.status) {
        OcptTaskStatus.toDo => PdfColors.white,
        OcptTaskStatus.inProgress => _inProgressColor,
        OcptTaskStatus.done => _doneColor,
      })
      ..drawRect(left, bottom, width, height)
      ..fillPath()
      ..setStrokeColor(isLate ? _lateColor : _outlineColor)
      ..setLineWidth(isLate ? 1.8 : 0.7)
      ..drawRect(left, bottom, width, height)
      ..strokePath();

    if (isAfter) {
      canvas
        ..setFillColor(_afterColor)
        ..drawRect(left + width - 2.5, bottom - 1.5, 2.5, height + 3)
        ..fillPath();
    }
  }

  /// Build one entry of the legend whose mark [paint] draws.
  pw.Widget _markEntry(
    String label,
    pw.TextStyle style,
    void Function(PdfGraphics canvas, PdfPoint size) paint,
  ) => pw.Row(
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      pw.CustomPaint(size: const PdfPoint(9, 9), painter: paint),
      pw.SizedBox(width: 3),
      pw.Text(label, style: style),
    ],
  );

  /// Build the foot of a page: the legend and the page number.
  pw.Widget _footer({
    required OcptCourierPrimeFonts fonts,
    required OcptProductionTimelineLabels labels,
    required pw.Context context,
    required double width,
  }) {
    final style = pw.TextStyle(font: fonts.regular, fontSize: _smallFontSizePt);
    pw.Widget entry(
      PdfColor fill,
      String label, {
      PdfColor border = _outlineColor,
      double line = 0.7,
    }) => pw.Row(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.Container(
          width: 14,
          height: 7,
          decoration: pw.BoxDecoration(
            color: fill,
            border: pw.Border.all(color: border, width: line),
          ),
        ),
        pw.SizedBox(width: 3),
        pw.Text(label, style: style),
      ],
    );

    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 6),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Expanded(
            child: pw.Wrap(
              spacing: 12,
              runSpacing: 3,
              children: [
                entry(PdfColors.white, labels.statuses[OcptTaskStatus.toDo] ?? ""),
                entry(_inProgressColor, labels.statuses[OcptTaskStatus.inProgress] ?? ""),
                entry(_doneColor, labels.statuses[OcptTaskStatus.done] ?? ""),
                entry(PdfColors.white, labels.late, border: _lateColor, line: 1.8),
                entry(_shootingColor, labels.legendShooting, border: _shootingColor),
                _markEntry(
                  labels.legendMilestone,
                  style,
                  (canvas, size) => _paintDiamond(canvas, size.x / 2, size.y / 2),
                ),
                _markEntry(
                  labels.afterMilestone,
                  style,
                  (canvas, size) => canvas
                    ..setFillColor(_afterColor)
                    ..drawRect(size.x / 2 - 1.25, 0, 2.5, size.y)
                    ..fillPath(),
                ),
                _markEntry(
                  labels.legendToday,
                  style,
                  (canvas, size) => canvas
                    ..setStrokeColor(_inProgressColor)
                    ..setLineWidth(1)
                    ..drawLine(size.x / 2, 0, size.x / 2, size.y)
                    ..strokePath(),
                ),
              ],
            ),
          ),
          pw.Text("${context.pageNumber} / ${context.pagesCount}", style: style),
        ],
      ),
    );
  }
}
