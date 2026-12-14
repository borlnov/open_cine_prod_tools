// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_layout.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_style.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_take_cells.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_text_rules.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_report_labels.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_attachment.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_device_cell.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_note.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_shot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_sound_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_take_row.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_duration_format.dart';
import 'package:pdf/widgets.dart' as pw;

/// The tables of the script supervisor's report: a shot with its takes, the sound-only takes and
/// the continuity notes.
abstract final class OcptScriptReportTableSections {
  /// The share of a page's content height up to which a shot is kept in one piece.
  static const double _atomicShareOfPage = 0.7;

  /// The height, in points, of a line of a heading, rounded up.
  static const double _headingLineHeightPt = 12;

  /// The height, in points, a block adds around its heading and its column headers, rounded up.
  static const double _blockOverheadPt = 44;

  /// The height, in points, of a line of a cell or of a note, rounded up.
  static const double _bodyLineHeightPt = 11;

  /// The height, in points, between a shot's takes and the sound-only takes under them.
  static const double _soundTableGapPt = 8;

  /// Build what a shot prints: its heading, its table of takes, then the sound-only takes and the
  /// continuity notes that belong under it.
  ///
  /// The takes are cut into chunks that each fit in a share of a page ([_atomicShareOfPage], the
  /// estimate of their height being a generous one), and every chunk is returned as one widget that
  /// is never split: it goes to the next page whole, so a heading never stands alone at the foot of
  /// a page and a take row is never cut. A shot with more takes than a page holds comes as several
  /// chunks, each under the heading again (marked as a continuation) and its own column headers.
  /// [isUnderSequence] tells that the sequence is named by a sub-heading, which the heading of the
  /// shot then does not repeat, and [sequenceLine] is that sub-heading, given with the first shot
  /// of the sequence. [hasDayColumn] adds a day column, named through [dayTagOf].
  static List<pw.Widget> shotBlock({
    required OcptScriptReportLayout layout,
    required OcptScriptReportShot shot,
    required List<OcptRecordingDevice> columns,
    required bool hasDayColumn,
    required String Function(int dayNumber) dayTagOf,
    bool isUnderSequence = false,
    String? sequenceLine,
  }) {
    final limit = layout.contentHeightPt * _atomicShareOfPage;
    final headingChars = ocptScriptReportCharsIn(
      layout.contentWidthPt,
      ocptScriptReportHeadingFontSizePt,
    );
    final headingText = _headingText(layout, shot, isUnderSequence: isUnderSequence);
    final firstHeadingHeight =
        ocptScriptReportWrap(headingText, headingChars).length * _headingLineHeightPt +
        (sequenceLine == null ? 0 : ocptScriptReportWrap(sequenceLine, headingChars).length) *
            _headingLineHeightPt +
        _blockOverheadPt;

    final chunks = <List<OcptScriptReportTakeRow>>[[]];
    final heights = [firstHeadingHeight];
    for (final take in shot.takes) {
      final rowHeight = _rowHeightPt(layout, take, columns.length, hasDayColumn);
      if (chunks.last.isNotEmpty && heights.last + rowHeight > limit) {
        chunks.add([]);
        heights.add(_blockOverheadPt + _headingLineHeightPt);
      }
      chunks.last.add(take);
      heights.last += rowHeight;
    }

    final extras = [
      if (shot.soundTakes.isNotEmpty) ...[
        pw.SizedBox(height: _soundTableGapPt),
        soundTable(layout, shot.soundTakes, isDetailed: false),
      ],
      ..._notesBlock(layout, shot.notes),
      if (shot.sequenceSoundTakes.isNotEmpty) ...[
        pw.SizedBox(height: _soundTableGapPt),
        soundTable(layout, shot.sequenceSoundTakes, isDetailed: false),
      ],
      ..._notesBlock(layout, shot.sequenceNotes),
    ];
    final extrasHeight = _extrasHeightPt(layout, shot);
    final extrasFitLast = heights.last + extrasHeight <= limit;
    if (extrasFitLast) {
      heights.last += extrasHeight;
    }

    return [
      for (final (index, rows) in chunks.indexed)
        ..._block(isAtomic: heights[index] <= layout.contentHeightPt, [
          if (index == 0 && sequenceLine != null)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 2),
              child: pw.Text(sequenceLine, style: layout.style(ocptScriptReportHeadingFontSizePt)),
            ),
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 2),
            child: pw.Text(
              index == 0 ? headingText : "${shot.code} · ${layout.labels.wordContinued}",
              overflow: pw.TextOverflow.span,
              style: layout.style(ocptScriptReportHeadingFontSizePt, isBold: true),
            ),
          ),
          _takesTable(layout, rows, columns, hasDayColumn, dayTagOf),
          if (index == chunks.length - 1 && extrasFitLast) ...extras,
        ]),
      if (!extrasFitLast) ...extras,
    ];
  }

  /// Build a table of sound-only takes: title, file, length, verdict and notes, and, when
  /// [isDetailed], the nature, the label and what each is attached to, which a take at the end of a
  /// day has no shot to say.
  static pw.Widget soundTable(
    OcptScriptReportLayout layout,
    List<OcptScriptReportSoundTake> takes, {
    required bool isDetailed,
  }) {
    final labels = layout.labels;
    final headerStyle = layout.style(ocptScriptReportBodyFontSizePt, isBold: true);
    final headers = [
      labels.soundHeaderTake,
      if (isDetailed) ...[labels.soundHeaderNature, labels.soundHeaderLabel],
      if (isDetailed) labels.soundHeaderAttachment,
      labels.soundHeaderFile,
      labels.headerLength,
      labels.headerScript,
      labels.headerNotes,
    ];

    return pw.Table(
      border: _border(),
      columnWidths: {
        0: const pw.FlexColumnWidth(3),
        if (isDetailed) ...{
          1: const pw.FlexColumnWidth(2),
          2: const pw.FlexColumnWidth(2),
          3: const pw.FlexColumnWidth(3),
          4: const pw.FlexColumnWidth(2),
          5: const pw.FixedColumnWidth(ocptScriptReportLengthWidthPt),
          6: const pw.FixedColumnWidth(ocptScriptReportScriptWidthPt),
          7: const pw.FlexColumnWidth(3),
        } else ...{
          1: const pw.FlexColumnWidth(2),
          2: const pw.FixedColumnWidth(ocptScriptReportLengthWidthPt),
          3: const pw.FixedColumnWidth(ocptScriptReportScriptWidthPt),
          4: const pw.FlexColumnWidth(3),
        },
      },
      defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
      children: [
        pw.TableRow(
          repeat: true,
          children: [
            for (final header in headers)
              OcptScriptReportTakeCells.cell(pw.Text(header, style: headerStyle)),
          ],
        ),
        for (final take in takes)
          pw.TableRow(
            children: [
              _soundTitleCell(layout, take),
              if (isDetailed) ...[
                OcptScriptReportTakeCells.textCell(
                  layout,
                  labels.soundOnlyKindLabels[take.kind] ?? "",
                ),
                OcptScriptReportTakeCells.textCell(layout, take.label),
                OcptScriptReportTakeCells.textCell(
                  layout,
                  _attachmentText(layout, take.attachment),
                ),
              ],
              OcptScriptReportTakeCells.filesCell(layout, take.files),
              OcptScriptReportTakeCells.textCell(layout, _lengthText(take.durationMs)),
              OcptScriptReportTakeCells.textCell(
                layout,
                ocptScriptReportVerdictText(labels, take.verdict),
              ),
              OcptScriptReportTakeCells.textCell(
                layout,
                _notesText(layout, take.tags, take.photoCount),
              ),
            ],
          ),
      ],
    );
  }

  /// Build [parts] 8 points under what precedes them, as one widget a page break never goes through
  /// while [isAtomic]. It is then a `pw.Inseparable`: a padding alone would pass on the splitting
  /// of its column. The parts of a block taller than a page are handed over one by one instead,
  /// since such a block would fit nowhere and the document could not be written at all.
  static List<pw.Widget> _block(List<pw.Widget> parts, {required bool isAtomic}) => isAtomic
      ? [
          pw.Inseparable(
            child: pw.Padding(
              padding: const pw.EdgeInsets.only(top: 8),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: parts),
            ),
          ),
        ]
      : [pw.SizedBox(height: 8), ...parts];

  /// Build the table of [rows]: the column headers, then a row per take.
  static pw.Widget _takesTable(
    OcptScriptReportLayout layout,
    List<OcptScriptReportTakeRow> rows,
    List<OcptRecordingDevice> columns,
    bool hasDayColumn,
    String Function(int dayNumber) dayTagOf,
  ) {
    final labels = layout.labels;
    final headerStyle = layout.style(ocptScriptReportBodyFontSizePt, isBold: true);

    final headers = [
      labels.headerNumber,
      if (hasDayColumn) labels.headerDay,
      labels.headerTime,
      labels.headerLength,
      labels.headerScript,
      for (final device in columns) device.label,
      labels.headerNotes,
    ];

    return pw.Table(
      border: _border(),
      columnWidths: _columnWidths(columns.length, hasDayColumn),
      defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
      children: [
        pw.TableRow(
          children: [
            for (final header in headers)
              OcptScriptReportTakeCells.cell(pw.Text(header, style: headerStyle)),
          ],
        ),
        for (final take in rows) _takeRow(layout, take, columns.length, hasDayColumn, dayTagOf),
      ],
    );
  }

  /// Build the lines of the continuity [notes] of a shot or of a sequence: a heading, then one
  /// line per note, the note of a sequence marked as such.
  static List<pw.Widget> _notesBlock(
    OcptScriptReportLayout layout,
    List<OcptScriptReportNote> notes,
  ) {
    if (notes.isEmpty) {
      return const [];
    }

    final labels = layout.labels;

    return [
      pw.SizedBox(height: 4),
      pw.Text(
        labels.headingContinuity,
        style: layout.style(ocptScriptReportBodyFontSizePt, isBold: true),
      ),
      for (final note in notes)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 1),
          child: pw.Text(
            _noteText(labels, note),
            overflow: pw.TextOverflow.span,
            style: layout.style(ocptScriptReportBodyFontSizePt),
          ),
        ),
    ];
  }

  /// Get the text of a continuity note: whether it is of the sequence, its topic, the character it
  /// is about, then what it says.
  static String _noteText(OcptScriptReportLabels labels, OcptScriptReportNote note) => [
    if (note.isOfSequence) labels.wordSequence,
    labels.topicLabels[note.topic] ?? "",
    if (note.characterName != null) note.characterName!,
    note.body,
  ].where((part) => part.isNotEmpty).join(" · ");

  /// Get the heading of a shot: its code, then what is known of it, joined by dots.
  static String _headingText(
    OcptScriptReportLayout layout,
    OcptScriptReportShot shot, {
    required bool isUnderSequence,
  }) {
    final labels = layout.labels;

    final rest = [
      if (shot.soundOnlyKind != null) labels.soundOnlyKindLabels[shot.soundOnlyKind!] ?? "",
      shot.shotSize,
      shot.description,
      if (!isUnderSequence && shot.sceneNumber.isNotEmpty)
        "${labels.wordSequence} ${shot.sceneNumber}",
      if (!isUnderSequence && shot.sceneHeading.isNotEmpty) shot.sceneHeading,
      if (shot.setName != null) shot.setName!,
      if (shot.plannedLens.isNotEmpty) shot.plannedLens,
      if (shot.isMos) labels.wordNoSound,
      if (shot.isAddedOnSet) labels.wordAddedOnSet,
      labels.statusLabels[shot.status] ?? "",
      if (shot.isRetaken) labels.wordRetaken,
      if (shot.usefulMs != null)
        "${labels.wordUseful} ${ocptFormatTakeDuration(Duration(milliseconds: shot.usefulMs!))}",
    ].where((part) => part.isNotEmpty);

    return [shot.code, ...rest].join(" · ");
  }

  /// Get a generous estimate, in points, of the height of the row of [take], in a table of
  /// [deviceCount] devices: more than it will take, never less, since a block thought to fit a page
  /// that does not could not be printed. The notes and the files both wrap: a camera may write
  /// names far longer than its column.
  static double _rowHeightPt(
    OcptScriptReportLayout layout,
    OcptScriptReportTakeRow take,
    int deviceCount,
    bool hasDayColumn,
  ) {
    final fixed =
        ocptScriptReportNumberWidthPt +
        (hasDayColumn ? ocptScriptReportDayWidthPt : 0) +
        ocptScriptReportTimeWidthPt +
        ocptScriptReportLengthWidthPt +
        ocptScriptReportScriptWidthPt;
    final notesFlex = _notesFlexOf(deviceCount);
    final flexWidth = (layout.contentWidthPt - fixed) / (deviceCount + notesFlex);
    final notes = _notesText(layout, take.tags, take.photoCount, noSound: take.isNoSoundInNotes);

    return [
              2,
              _linesOf(notes, flexWidth * notesFlex),
              for (final file in take.cells.nonNulls) _fileLinesOf(layout, file, flexWidth),
            ].reduce(math.max) *
            _bodyLineHeightPt +
        10;
  }

  /// Get a generous estimate, in points, of the height of what prints under the takes of [shot].
  static double _extrasHeightPt(OcptScriptReportLayout layout, OcptScriptReportShot shot) {
    final flexWidth =
        (layout.contentWidthPt - ocptScriptReportLengthWidthPt - ocptScriptReportScriptWidthPt) / 8;

    return [
      for (final takes in [shot.soundTakes, shot.sequenceSoundTakes])
        if (takes.isNotEmpty) ...[
          _soundTableGapPt + 2 * _bodyLineHeightPt,
          for (final take in takes)
            [
                      2,
                      _linesOf(take.title, flexWidth * 3 - 12),
                      _linesOf(_notesText(layout, take.tags, take.photoCount), flexWidth * 3),
                      take.files.fold(
                        0,
                        (sum, file) => sum + _fileLinesOf(layout, file, flexWidth * 2),
                      ),
                    ].reduce(math.max) *
                    _bodyLineHeightPt +
                10,
        ],
      for (final notes in [shot.notes, shot.sequenceNotes])
        if (notes.isNotEmpty) ...[
          2 * _bodyLineHeightPt,
          for (final note in notes)
            _linesOf(_noteText(layout.labels, note), layout.contentWidthPt) * _bodyLineHeightPt + 1,
        ],
    ].fold(0, (sum, height) => sum + height);
  }

  /// Get how many lines [text] takes in a cell of [widthPt] points, its line breaks included.
  static int _linesOf(String text, double widthPt) {
    final chars = ocptScriptReportCharsIn(
      widthPt - 2 * ocptScriptReportCellPaddingPt,
      ocptScriptReportBodyFontSizePt,
    );

    return text
        .split("\n")
        .fold(0, (sum, line) => sum + math.max(1, ocptScriptReportWrap(line, chars).length));
  }

  /// Get how many lines [file] takes in a cell of [widthPt] points: its name, then its details.
  static int _fileLinesOf(
    OcptScriptReportLayout layout,
    OcptScriptReportDeviceCell file,
    double widthPt,
  ) =>
      _linesOf("${file.reel} ${file.number}?", widthPt) +
      _linesOf(OcptScriptReportTakeCells.fileDetails(layout, file), widthPt);

  /// Build the row of [take]: its number (in a ring when circled), the time, the length, the
  /// verdict, one cell per device and the notes.
  static pw.TableRow _takeRow(
    OcptScriptReportLayout layout,
    OcptScriptReportTakeRow take,
    int deviceCount,
    bool hasDayColumn,
    String Function(int dayNumber) dayTagOf,
  ) => pw.TableRow(
    children: [
      OcptScriptReportTakeCells.cell(
        OcptScriptReportTakeCells.number(layout, take.takeNumber, isCircled: take.isCircled),
      ),
      if (hasDayColumn) OcptScriptReportTakeCells.textCell(layout, dayTagOf(take.dayNumber)),
      OcptScriptReportTakeCells.textCell(layout, ocptScriptReportClockOf(take.recordedAt)),
      OcptScriptReportTakeCells.textCell(layout, _lengthText(take.durationMs)),
      OcptScriptReportTakeCells.textCell(
        layout,
        ocptScriptReportVerdictText(layout.labels, take.verdict),
      ),
      for (var index = 0; index < deviceCount; index++)
        OcptScriptReportTakeCells.deviceCell(
          layout,
          index < take.cells.length ? take.cells[index] : null,
        ),
      OcptScriptReportTakeCells.textCell(
        layout,
        _notesText(layout, take.tags, take.photoCount, noSound: take.isNoSoundInNotes),
      ),
    ],
  );

  /// Build the title cell of a sound-only take, the title in a ring when it is circled.
  static pw.Widget _soundTitleCell(OcptScriptReportLayout layout, OcptScriptReportSoundTake take) {
    final text = pw.Text(take.title, style: layout.style(ocptScriptReportBodyFontSizePt));

    return OcptScriptReportTakeCells.cell(
      take.isCircled
          ? pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: pw.BoxDecoration(
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(width: 0.9),
              ),
              child: text,
            )
          : text,
    );
  }

  /// Get the text of the notes of a take: the no sound mention if asked, the tags joined by ` ; `,
  /// then the number of photos.
  static String _notesText(
    OcptScriptReportLayout layout,
    List<String> tags,
    int photoCount, {
    bool noSound = false,
  }) => [
    if (noSound) layout.labels.wordNoSound,
    if (tags.isNotEmpty) tags.join(" ; "),
    if (photoCount > 0) layout.labels.photosLabel(photoCount),
  ].join(" ; ");

  /// Get the length of a take as the clock of a slate shows it, nothing while it is not timed.
  static String _lengthText(int? durationMs) =>
      durationMs == null ? "" : ocptFormatTakeDuration(Duration(milliseconds: durationMs));

  /// Get what a sound-only take is attached to, in words, or the not attached mention.
  static String _attachmentText(
    OcptScriptReportLayout layout,
    OcptScriptReportAttachment attachment,
  ) {
    final labels = layout.labels;

    if (attachment.isEmpty) {
      return labels.wordNotAttached;
    }

    return [
      if (attachment.sceneNumbers.isNotEmpty)
        "${labels.wordSequence} ${attachment.sceneNumbers.join(", ")}",
      if (attachment.shotCode != null) "${labels.wordShot} ${attachment.shotCode}",
      if (attachment.locationName != null) "${labels.wordLocation} ${attachment.locationName}",
      if (attachment.setName != null) "${labels.wordSet} ${attachment.setName}",
    ].join(" · ");
  }

  /// Get the rules of a table: horizontal ones only, so that a heading can run across its columns.
  static pw.TableBorder _border() {
    const side = pw.BorderSide(width: ocptScriptReportRuleWidthPt);
    return const pw.TableBorder(top: side, bottom: side, horizontalInside: side);
  }

  /// Get the flex of the notes column: three device columns' worth while there are few devices.
  static double _notesFlexOf(int deviceCount) => deviceCount <= 3 ? 3 : 2;

  /// Get the widths of the columns of a shot's table: the number, the day, the time, the length and
  /// the verdict fixed and narrow, the devices and the notes sharing the rest, the notes wider.
  static Map<int, pw.TableColumnWidth> _columnWidths(int deviceCount, bool hasDayColumn) {
    final widths = <pw.TableColumnWidth>[
      const pw.FixedColumnWidth(ocptScriptReportNumberWidthPt),
      if (hasDayColumn) const pw.FixedColumnWidth(ocptScriptReportDayWidthPt),
      const pw.FixedColumnWidth(ocptScriptReportTimeWidthPt),
      const pw.FixedColumnWidth(ocptScriptReportLengthWidthPt),
      const pw.FixedColumnWidth(ocptScriptReportScriptWidthPt),
      for (var index = 0; index < deviceCount; index++) const pw.FlexColumnWidth(),
      pw.FlexColumnWidth(_notesFlexOf(deviceCount)),
    ];

    return {for (final (index, width) in widths.indexed) index: width};
  }
}
