// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_verdict_button.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_device_opinion_mark.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_verdict_mark.dart';

/// The row of one recording device of a take in the body of a role: the square of the device
/// coloured by its opinion, the three opinion buttons giving the opinion on its file, and,
/// when the role notes per device, the button of its note. A column too narrow for all of them
/// puts the buttons on a line of their own.
///
/// The row is [OcptOnSetMetrics.large] high, since it carries buttons that decide. Under a
/// read-only preview, [onOpinionSelected] is null and the buttons give way to the mark of the
/// opinion.
class OcptOnSetDeviceVerdictRow extends StatelessWidget {
  /// The side of the square of the device, in logical pixels.
  static const double squareSize = 40;

  /// The room an opinion button takes around its word, its side paddings and its 2 px borders,
  /// with a little slack against a rounding.
  static const double _buttonPadding = 2 * ocptOnSetVerdictButtonSidePadding + 4 + 4;

  /// The kind of the device: its square carries a camera or a microphone.
  final OcptRecordingDeviceKind kind;

  /// The short name of the device, written in its square.
  final String label;

  /// The opinion given on the device's file.
  final OcptTakeVerdict opinion;

  /// Called with the opinion pressed, or null to withhold the gesture.
  final ValueChanged<OcptTakeVerdict>? onOpinionSelected;

  /// The button of the note of the device, shown after the opinion buttons, or null for none.
  final Widget? noteButton;

  /// Class constructor
  const OcptOnSetDeviceVerdictRow({
    super.key,
    required this.kind,
    required this.label,
    required this.opinion,
    required this.onOpinionSelected,
    this.noteButton,
  });

  /// Build the row as a [SizedBox] holding a [Row], or as two of them when the room does not let
  /// the square, the three opinions and the note button share one line.
  @override
  Widget build(BuildContext context) {
    final metrics = OcptOnSetMetrics.of(context);
    final select = onOpinionSelected;
    final square = OcptDeviceOpinionMark(
      icon: kind == OcptRecordingDeviceKind.soundRecorder ? Icons.mic : Icons.videocam,
      opinion: opinion,
      size: squareSize,
      label: label,
    );
    if (select == null) {
      return SizedBox(
        height: metrics.large,
        child: Row(
          spacing: metrics.gap,
          children: [
            square,
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: OcptVerdictMark(verdict: opinion),
              ),
            ),
            ?noteButton,
          ],
        ),
      );
    }

    final tr = Tr.of(context);
    final style = OcptOnSetTypography.of(context).largeLabel.merge(ocptOnSetBoldLabel);
    final scaler = OcptOnSetTypography.largeScalerOf(context);
    var wanted = 0.0;
    for (final verdict in ocptTakeVerdictChoices) {
      for (final word in ocptTakeVerdictLabel(tr, verdict).split(' ')) {
        wanted = math.max(wanted, ocptOnSetTextWidthOf(word, style, scaler) + _buttonPadding);
      }
    }
    final buttons = [
      for (final verdict in ocptTakeVerdictChoices)
        Expanded(
          child: OcptOnSetVerdictButton(
            verdict: verdict,
            isOn: opinion == verdict,
            onPressed: () => select(verdict),
          ),
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final noteWidth = noteButton == null ? 0.0 : metrics.large + metrics.gap;
        final oneLine =
            squareSize +
            metrics.gap +
            ocptTakeVerdictChoices.length * wanted +
            (ocptTakeVerdictChoices.length - 1) * metrics.gap +
            noteWidth;
        if (oneLine <= constraints.maxWidth) {
          return SizedBox(
            height: metrics.large,
            child: Row(spacing: metrics.gap, children: [square, ...buttons, ?noteButton]),
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: metrics.gap,
          children: [
            SizedBox(
              height: metrics.large,
              child: Row(spacing: metrics.gap, children: [square, const Spacer(), ?noteButton]),
            ),
            SizedBox(
              height: metrics.large,
              child: Row(spacing: metrics.gap, children: buttons),
            ),
          ],
        );
      },
    );
  }
}
