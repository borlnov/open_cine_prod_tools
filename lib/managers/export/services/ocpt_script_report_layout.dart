// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_page_painter.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_report_labels.dart';
import 'package:pdf/widgets.dart' as pw;

/// What every section of the script supervisor's report is drawn with: the fonts, the words and
/// the width of a page's content.
class OcptScriptReportLayout {
  /// The painter holding the embedded fonts.
  final OcptScriptPagePainter painter;

  /// The words of the document.
  final OcptScriptReportLabels labels;

  /// The width, in points, of what a page holds between its margins.
  final double contentWidthPt;

  /// The height, in points, of what a page holds between its running head and its foot.
  final double contentHeightPt;

  /// Class constructor
  const OcptScriptReportLayout({
    required this.painter,
    required this.labels,
    required this.contentWidthPt,
    required this.contentHeightPt,
  });

  /// Get the style of a text of [fontSizePt] in the embedded fonts, bold or italic when asked.
  pw.TextStyle style(double fontSizePt, {bool isBold = false, bool isItalic = false}) =>
      pw.TextStyle(
        font: painter.fonts.variant(bold: isBold, italic: isItalic),
        fontSize: fontSizePt,
      );
}
