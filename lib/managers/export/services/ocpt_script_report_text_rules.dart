// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_style.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_report_labels.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// Cut [text] into lines of at most [maxChars] characters, at its spaces; a word longer than a
/// line is cut where the line ends.
List<String> ocptScriptReportWrap(String text, int maxChars) {
  final lines = <String>[];
  var current = "";

  for (final word in text.split(" ").where((word) => word.isNotEmpty)) {
    var rest = word;
    while (rest.length > maxChars) {
      if (current.isNotEmpty) {
        lines.add(current);
        current = "";
      }
      lines.add(rest.substring(0, maxChars));
      rest = rest.substring(maxChars);
    }
    if (current.isEmpty) {
      current = rest;
    } else if (current.length + 1 + rest.length <= maxChars) {
      current = "$current $rest";
    } else {
      lines.add(current);
      current = rest;
    }
  }

  if (current.isNotEmpty) {
    lines.add(current);
  }

  return lines;
}

/// Get how many monospaced characters of [fontSizePt] fit in [widthPt] points, at least one.
int ocptScriptReportCharsIn(double widthPt, double fontSizePt) {
  final chars = (widthPt / (fontSizePt * ocptScriptReportGlyphWidthEm)).floor();
  return chars < 1 ? 1 : chars;
}

/// Get the letters the script supervisor writes for [verdict]: the labels' good, partly good and
/// no good words, and nothing while it is undecided.
String ocptScriptReportVerdictText(OcptScriptReportLabels labels, OcptTakeVerdict verdict) =>
    switch (verdict) {
      OcptTakeVerdict.good => labels.wordGood,
      OcptTakeVerdict.partial => labels.wordPartial,
      OcptTakeVerdict.noGood => labels.wordNoGood,
      OcptTakeVerdict.undecided => "",
    };

/// Get the clock time of [time] as `09:42`.
String ocptScriptReportClockOf(DateTime time) =>
    "${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}";
