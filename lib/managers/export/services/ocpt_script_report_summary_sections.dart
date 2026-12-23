// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_layout.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_style.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_text_rules.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_device_reels.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_reel.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_summary.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_duration_format.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_script_report_reel_state.dart';
import 'package:pdf/widgets.dart' as pw;

/// The summary of a day of the script supervisor's report: the figures of the day, the shots and
/// the sequences that name codes, and the reels.
abstract final class OcptScriptReportSummarySections {
  /// Build the summary of a day: its items side by side, then the lists, then the reels.
  ///
  /// An item the model dropped (a count of zero, a list with nothing in it) is simply not there.
  static pw.Widget summary(OcptScriptReportLayout layout, OcptScriptReportSummary summary) {
    final labels = layout.labels;
    final items = <(String, String)>[
      if (summary.firstTake != null)
        (labels.summaryFirstTake, ocptScriptReportClockOf(summary.firstTake!)),
      if (summary.lastTake != null)
        (labels.summaryLastTake, ocptScriptReportClockOf(summary.lastTake!)),
      if (summary.takeCount > 0) (labels.summaryTakes, "${summary.takeCount}"),
      if (summary.shotsShot > 0) (labels.summaryShotsShot, "${summary.shotsShot}"),
      if (summary.shotsRetaken > 0) (labels.summaryShotsRetaken, "${summary.shotsRetaken}"),
      if (summary.shotsToRedo > 0) (labels.summaryShotsToRedo, "${summary.shotsToRedo}"),
      if (summary.shotsStarted > 0) (labels.summaryShotsStarted, "${summary.shotsStarted}"),
      if (summary.hasUsefulTime) (labels.summaryUsefulTime, _usefulText(layout, summary)),
      if (summary.falseStartCount > 0) (labels.summaryFalseStarts, "${summary.falseStartCount}"),
      if (summary.incompleteCount > 0) (labels.summaryIncompletes, "${summary.incompleteCount}"),
      if (summary.soundOnlyCount > 0) (labels.summarySoundOnly, "${summary.soundOnlyCount}"),
      if (summary.addedOnSetCount > 0) (labels.summaryAddedOnSet, "${summary.addedOnSetCount}"),
      if (summary.unverifiedCount > 0) (labels.summaryUnverified, "${summary.unverifiedCount}"),
    ];

    final lists = <(String, List<String>)>[
      (labels.summaryPlannedNotShot, summary.plannedNotShot),
      (labels.summarySequencesFinished, summary.sequencesFinished),
      (labels.summarySequencesStarted, summary.sequencesStarted),
    ].where((list) => list.$2.isNotEmpty).toList();

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        if (items.isNotEmpty)
          pw.Wrap(
            spacing: 18,
            runSpacing: 3,
            children: [for (final item in items) _item(layout, item.$1, item.$2)],
          ),
        for (final list in lists) ...[
          pw.SizedBox(height: 3),
          _item(layout, list.$1, list.$2.join(", ")),
        ],
        if (summary.reels.any((device) => device.reels.isNotEmpty)) ...[
          pw.SizedBox(height: 3),
          _reels(layout, summary),
        ],
        if (summary.tracksMediaOffload && summary.reelsToOffloadCount > 0) ...[
          pw.SizedBox(height: 4),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.9)),
            child: pw.Text(
              labels.reelAlertLabel(summary.reelsToOffloadCount),
              style: layout.style(ocptScriptReportBodyFontSizePt, isBold: true),
            ),
          ),
        ],
      ],
    );
  }

  /// Build one `label value` item, the value in bold.
  static pw.Widget _item(OcptScriptReportLayout layout, String label, String value) => pw.RichText(
    text: pw.TextSpan(
      style: layout.style(ocptScriptReportBodyFontSizePt),
      children: [
        pw.TextSpan(text: "$label  "),
        pw.TextSpan(text: value, style: layout.style(ocptScriptReportBodyFontSizePt, isBold: true)),
      ],
    ),
  );

  /// Get the useful time of a day against its planned time, which is left out when nothing was
  /// planned.
  static String _usefulText(OcptScriptReportLayout layout, OcptScriptReportSummary summary) {
    final useful = ocptFormatTakeDuration(Duration(milliseconds: summary.usefulMs));
    final planned = summary.plannedMs;

    return planned == null
        ? useful
        : "$useful / ${layout.labels.wordPlanned} "
              "${ocptFormatTakeDuration(Duration(milliseconds: planned))}";
  }

  /// Build the reels of the day, one line per device.
  static pw.Widget _reels(OcptScriptReportLayout layout, OcptScriptReportSummary summary) =>
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          for (final device in summary.reels.where((device) => device.reels.isNotEmpty))
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 1),
              child: _reelLine(layout, device, isTracking: summary.tracksMediaOffload),
            ),
        ],
      );

  /// Build the line of a device: its name, then its reels (its folders, for a recorder), each with
  /// its card and its state while the offload is tracked.
  static pw.Widget _reelLine(
    OcptScriptReportLayout layout,
    OcptScriptReportDeviceReels device, {
    required bool isTracking,
  }) {
    final labels = layout.labels;
    final word = device.kind == OcptRecordingDeviceKind.soundRecorder
        ? labels.wordFolder
        : labels.wordReel;

    final reels = [
      for (final reel in device.reels) "$word ${_reelText(layout, reel, isTracking: isTracking)}",
    ].join("  ;  ");

    return pw.RichText(
      text: pw.TextSpan(
        style: layout.style(ocptScriptReportBodyFontSizePt),
        children: [
          pw.TextSpan(
            text: "${device.deviceLabel}  ",
            style: layout.style(ocptScriptReportBodyFontSizePt, isBold: true),
          ),
          pw.TextSpan(text: reels),
        ],
      ),
    );
  }

  /// Get the text of a reel: its name, then its card and its state while the offload is tracked.
  static String _reelText(
    OcptScriptReportLayout layout,
    OcptScriptReportReel reel, {
    required bool isTracking,
  }) {
    final labels = layout.labels;

    return [
      reel.label,
      if (isTracking && reel.cardLabel != null) reel.cardLabel!,
      if (isTracking && reel.state != null)
        switch (reel.state!) {
          OcptScriptReportReelState.inDevice => labels.reelInDevice,
          OcptScriptReportReelState.toOffload => labels.reelToOffload,
          OcptScriptReportReelState.offloaded =>
            reel.copyCount > 1 ? labels.reelCopiesLabel(reel.copyCount) : labels.reelOffloaded,
        },
    ].join(" · ");
  }
}
