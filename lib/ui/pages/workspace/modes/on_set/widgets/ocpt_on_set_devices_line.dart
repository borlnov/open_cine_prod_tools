// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_device_opinion_mark.dart';

/// The line of the recording devices of a take, on the take screen: one button, as high as a
/// deciding control, holding a square per device coloured by its opinion, one sentence and a
/// chevron. Pressing it opens the sheet of the devices.
class OcptOnSetDevicesLine extends StatelessWidget {
  /// The short names of the devices of the take, in order.
  final List<String> deviceLabels;

  /// The kind of each device, in the order of [deviceLabels]: its square carries a camera or a
  /// microphone.
  final List<OcptRecordingDeviceKind> deviceKinds;

  /// The opinion given on each device's file, in the order of [deviceLabels].
  final List<OcptTakeVerdict> opinions;

  /// Whether the take has no sound: the words `Without sound` then take the place of the square of
  /// a sound recorder.
  final bool isWithoutSound;

  /// How many file numbers of the take are still to be verified.
  final int toVerifyCount;

  /// Called when the line is pressed.
  final VoidCallback onPressed;

  /// Class constructor
  const OcptOnSetDevicesLine({
    super.key,
    required this.deviceLabels,
    required this.deviceKinds,
    required this.opinions,
    required this.isWithoutSound,
    required this.toVerifyCount,
    required this.onPressed,
  });

  /// Build the line as an [OutlinedButton] holding a [Row].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final sentence = deviceLabels.isEmpty
        ? tr.onSetDevicesLineNoCamera
        : (toVerifyCount > 0
              ? tr.onSetDevicesLineToVerify(toVerifyCount)
              : tr.onSetDevicesLineVerified);

    return OutlinedButton(
      style: ocptOnSetLargeButtonStyle(
        metrics,
        OcptOnSetTypography.of(context),
      ).copyWith(padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12))),
      onPressed: onPressed,
      child: Row(
        spacing: metrics.gap,
        children: [
          for (var index = 0; index < deviceLabels.length; index++)
            OcptDeviceOpinionMark(
              icon: deviceKinds[index] == OcptRecordingDeviceKind.soundRecorder
                  ? Icons.mic
                  : Icons.videocam,
              opinion: opinions[index],
              size: 40,
              label: deviceLabels[index],
            ),
          if (isWithoutSound) Text(tr.onSetSoundWithout, style: ocptOnSetBoldLabel),
          Expanded(child: Text(sentence, maxLines: 2, overflow: TextOverflow.ellipsis)),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}
