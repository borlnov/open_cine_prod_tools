// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_help_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_central_gesture.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_circled_button.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_strip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_verdict_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_role_parts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_round_button.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_verdict_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_wide_day.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_device_opinion_mark.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_verdict_mark.dart';

/// The drawing of the second page of the help of the on-set mode: what a role sees of a take, drawn
/// with the widgets of its own body.
///
/// The script supervisor gets a take with its timer and its round start button, the three verdicts,
/// one of them lit, and the round `Circled` button. The director gets the title of the take, the
/// verdicts as marks to read, and the `Circled` button. The director of photography and the sound
/// get the row of one of their devices, with the opinion buttons and the line of what is mounted on
/// it. The other roles judge no take:
/// they get the big button that takes a photo.
class OcptOnSetHelpTakeDrawing extends StatelessWidget {
  /// What the page says to the role.
  final OcptOnSetHelpKind kind;

  /// Whether the device drawn is a microphone rather than a camera, for the roles with devices.
  final bool isSound;

  /// The big button of the role, drawn by the roles that judge no take.
  final OcptOnSetCentralGesture gesture;

  /// Class constructor
  const OcptOnSetHelpTakeDrawing({
    super.key,
    required this.kind,
    required this.isSound,
    required this.gesture,
  });

  /// Build the rows of the role.
  @override
  Widget build(BuildContext context) {
    final metrics = OcptOnSetMetrics.of(context);

    return Padding(
      padding: EdgeInsets.all(metrics.gap * 1.5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: metrics.gap * 1.5,
        children: switch (kind) {
          OcptOnSetHelpKind.scriptSupervisor => [
            const _OcptOnSetHelpTakeTitle(isTimerShown: true),
            OcptOnSetVerdictRow(
              verdict: OcptTakeVerdict.good,
              isCircled: false,
              onVerdictSelected: (_) {},
              onCircledToggled: () {},
              onLegendRequested: () {},
            ),
          ],
          OcptOnSetHelpKind.director => [
            const _OcptOnSetHelpTakeTitle(isTimerShown: false),
            SizedBox(
              height: metrics.large,
              child: Row(
                spacing: metrics.gap,
                children: [
                  // The marks shrink rather than push the button out of a narrow dialog.
                  const Expanded(child: _OcptOnSetHelpTakeMarks()),
                  OcptOnSetCircledButton(isCircled: false, onPressed: () {}, onLongPressed: () {}),
                ],
              ),
            ),
          ],
          OcptOnSetHelpKind.devices => [
            OcptOnSetRoleTitle(
              title: Tr.of(context).onSetTakeTitle(2),
              nextTakeNumber: null,
              onNextRequested: null,
            ),
            OcptOnSetDeviceVerdictRow(
              kind: isSound
                  ? OcptRecordingDeviceKind.soundRecorder
                  : OcptRecordingDeviceKind.camera,
              label: isSound ? "S" : "A",
              opinion: OcptTakeVerdict.good,
              onOpinionSelected: (_) {},
            ),
            OcptOnSetDeviceStrip(
              kind: isSound
                  ? OcptRecordingDeviceKind.soundRecorder
                  : OcptRecordingDeviceKind.camera,
              cameraBody: null,
              onCameraBodyRequested: () {},
              lens: isSound ? "" : "35 mm",
              plannedLens: "",
              isLensGapShown: false,
              cardLabel: null,
              reelLabel: isSound ? "261208" : "A001",
              fileNumber: isSound ? "014" : "C002",
              isVerified: false,
              microphoneCount: isSound ? 2 : 0,
              onLensRequested: () {},
              onNumbersRequested: () {},
            ),
          ],
          OcptOnSetHelpKind.trades => [Align(child: OcptOnSetHeadGesture(gesture: gesture))],
        },
      ),
    );
  }
}

/// The verdicts of a take of the help as the director reads them: marks, side by side.
class _OcptOnSetHelpTakeMarks extends StatelessWidget {
  /// Class constructor
  const _OcptOnSetHelpTakeMarks();

  /// Build the marks as a [Row] scaled down to the room it is given.
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: Row(
      spacing: OcptOnSetMetrics.of(context).gap,
      children: const [
        SizedBox(
          height: OcptOnSetDeviceVerdictRow.squareSize,
          child: OcptVerdictMark(verdict: OcptTakeVerdict.good),
        ),
        OcptDeviceOpinionMark(
          icon: Icons.videocam,
          opinion: OcptTakeVerdict.good,
          size: OcptOnSetDeviceVerdictRow.squareSize,
          label: "A",
        ),
        OcptDeviceOpinionMark(
          icon: Icons.mic,
          opinion: OcptTakeVerdict.good,
          size: OcptOnSetDeviceVerdictRow.squareSize,
          label: "S",
        ),
      ],
    ),
  );
}

/// The title row of a take of the help: its name, its time and, when [isTimerShown], the round
/// button that starts its timer.
class _OcptOnSetHelpTakeTitle extends StatelessWidget {
  /// Whether the round start button is drawn.
  final bool isTimerShown;

  /// Class constructor
  const _OcptOnSetHelpTakeTitle({required this.isTimerShown});

  /// Build the title row.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);

    return Row(
      spacing: metrics.gap,
      children: [
        Expanded(
          child: Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                tr.onSetTakeTitle(2),
                style: theme.textTheme.headlineSmall?.merge(typography.takeTitle),
              ),
              Text("0:00", style: theme.textTheme.titleMedium?.merge(typography.timer)),
            ],
          ),
        ),
        if (isTimerShown)
          OcptOnSetRoundButton(label: tr.onSetTimerStart, onPressed: () {}, isRunning: false),
      ],
    );
  }
}
