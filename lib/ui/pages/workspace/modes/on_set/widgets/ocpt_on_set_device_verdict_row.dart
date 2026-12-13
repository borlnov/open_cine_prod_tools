// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_verdict_button.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_device_opinion_mark.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_verdict_mark.dart';

/// The row of one recording device of a take in the body of a role: the square of the device
/// coloured by its opinion, the `Good` and `No good` buttons giving the opinion on its file, and,
/// when the role notes per device, the button of its note.
///
/// The row is [OcptOnSetMetrics.large] high, since it carries buttons that decide. Under a
/// read-only preview, [onOpinionSelected] is null and the buttons give way to the mark of the
/// opinion.
class OcptOnSetDeviceVerdictRow extends StatelessWidget {
  /// The side of the square of the device, in logical pixels.
  static const double squareSize = 40;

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

  /// Build the row as a [SizedBox] holding a [Row].
  @override
  Widget build(BuildContext context) {
    final metrics = OcptOnSetMetrics.of(context);
    final select = onOpinionSelected;

    return SizedBox(
      height: metrics.large,
      child: Row(
        spacing: metrics.gap,
        children: [
          OcptDeviceOpinionMark(
            icon: kind == OcptRecordingDeviceKind.soundRecorder ? Icons.mic : Icons.videocam,
            opinion: opinion,
            size: squareSize,
            label: label,
          ),
          if (select == null)
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: OcptVerdictMark(verdict: opinion),
              ),
            )
          else
            for (final verdict in const [OcptTakeVerdict.good, OcptTakeVerdict.noGood])
              Expanded(
                child: OcptOnSetVerdictButton(
                  verdict: verdict,
                  isOn: opinion == verdict,
                  onPressed: () => select(verdict),
                ),
              ),
          ?noteButton,
        ],
      ),
    );
  }
}
