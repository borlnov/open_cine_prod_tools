// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_layout.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_style.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_text_rules.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_device_cell.dart';
import 'package:pdf/widgets.dart' as pw;

/// The small widgets a take row of the script supervisor's report is made of.
abstract final class OcptScriptReportTakeCells {
  /// Build a table cell around [child], padded the way every cell of the report is.
  static pw.Widget cell(pw.Widget child, {pw.Alignment alignment = pw.Alignment.centerLeft}) =>
      pw.Container(
        alignment: alignment,
        padding: const pw.EdgeInsets.all(ocptScriptReportCellPaddingPt),
        child: child,
      );

  /// Build a cell holding [text] in the body size.
  static pw.Widget textCell(
    OcptScriptReportLayout layout,
    String text, {
    bool isBold = false,
    pw.Alignment alignment = pw.Alignment.centerLeft,
  }) => cell(
    pw.Text(text, style: layout.style(ocptScriptReportBodyFontSizePt, isBold: isBold)),
    alignment: alignment,
  );

  /// Build the number of a take, drawn in a ring when [isCircled]: a shape, since the font has no
  /// ring glyph and a colour would not survive a photocopy.
  static pw.Widget number(OcptScriptReportLayout layout, int number, {required bool isCircled}) {
    final text = pw.Text(
      "$number",
      style: layout.style(ocptScriptReportBodyFontSizePt, isBold: isCircled),
    );

    if (!isCircled) {
      return text;
    }

    return ring(text);
  }

  /// Build [child] centred in a ring.
  static pw.Widget ring(pw.Widget child) => pw.Container(
    width: ocptScriptReportRingSizePt,
    height: ocptScriptReportRingSizePt,
    alignment: pw.Alignment.center,
    decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all(width: 0.9)),
    child: child,
  );

  /// Build a ring with no number in it, the sample of the legend.
  static pw.Widget ringSample() => pw.Container(
    width: 9,
    height: 9,
    decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, border: pw.Border.all(width: 0.8)),
  );

  /// Build the cell of a device for one take: the reel and the file number, the number in italics
  /// followed by a question mark while it is not verified, then the lens and the device's own
  /// opinion; or the no sound mention of a take shot without sound.
  static pw.Widget deviceCell(OcptScriptReportLayout layout, OcptScriptReportDeviceCell? device) {
    if (device == null) {
      return pw.SizedBox();
    }

    if (device.isNoSound) {
      return cell(
        pw.Text(
          layout.labels.wordNoSound,
          style: layout.style(ocptScriptReportSmallFontSizePt, isItalic: true),
        ),
      );
    }

    final opinion = ocptScriptReportVerdictText(layout.labels, device.opinion);
    final second = [if (device.lens.isNotEmpty) device.lens, if (opinion.isNotEmpty) opinion];
    final body = layout.style(ocptScriptReportBodyFontSizePt);

    return cell(
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.RichText(
            text: pw.TextSpan(
              style: body,
              children: [
                if (device.reel.isNotEmpty) pw.TextSpan(text: "${device.reel} "),
                if (device.number.isNotEmpty)
                  pw.TextSpan(
                    text: device.isVerified ? device.number : "${device.number}?",
                    style: device.isVerified
                        ? null
                        : layout.style(ocptScriptReportBodyFontSizePt, isItalic: true),
                  ),
              ],
            ),
          ),
          if (second.isNotEmpty)
            pw.Text(second.join(" · "), style: layout.style(ocptScriptReportSmallFontSizePt)),
        ],
      ),
    );
  }
}
