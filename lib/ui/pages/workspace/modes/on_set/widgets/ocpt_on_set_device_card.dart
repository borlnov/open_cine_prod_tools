// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_surfaces.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_verdict_button.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_device_opinion_mark.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_file_number_mark.dart';

/// The card of a camera on a take: its square, its name and reel, the number of the file it
/// recorded with its lock, and its opinion on the file.
///
/// Every callback is nullable: a null one withholds the gesture, and a card whose callbacks are all
/// null (the read-only preview) only shows.
class OcptOnSetDeviceCard extends StatelessWidget {
  /// The camera.
  final OcptRecordingDevice device;

  /// What the camera recorded of the take.
  final OcptTakeMedia line;

  /// The label of the reel the camera recorded on, or of the day folder of the recorder, or null
  /// when it names none.
  final String? reelLabel;

  /// How many microphones the device declares, which a sound recorder's subtitle counts.
  final int microphoneCount;

  /// Called to lower the number, or null to withhold the gesture.
  final VoidCallback? onNumberLowered;

  /// Called to raise the number, or null to withhold the gesture.
  final VoidCallback? onNumberRaised;

  /// Called to type the number, or null to withhold the gesture.
  final VoidCallback? onNumberTyping;

  /// Called to verify the number or open its lock, or null to withhold the gesture.
  final VoidCallback? onLockPressed;

  /// Called with the opinion pressed, or null to withhold the gesture.
  final ValueChanged<OcptTakeVerdict>? onOpinionSelected;

  /// Called to open a new reel or a new folder, or null to withhold the entry of the menu.
  final VoidCallback? onNewReelRequested;

  /// Called to choose how the device names its files, or null to withhold the entry of the menu.
  final VoidCallback? onNumberingRequested;

  /// Called to open the microphones of a sound recorder, or null to withhold the entry of the menu.
  final VoidCallback? onMicrophonesRequested;

  /// Called to type the lens mounted, or null to withhold the entry of the menu.
  final VoidCallback? onLensRequested;

  /// The name of the body of the camera, said after the lens, or null when it has none.
  final String? cameraBodyName;

  /// Called to choose the body of the camera, or null to withhold the entry of the menu.
  final VoidCallback? onCameraBodyRequested;

  /// Called to rename the camera, or null to withhold the entry of the menu.
  final VoidCallback? onRenameRequested;

  /// Called to take the camera off the take, or null to withhold the entry of the menu.
  final VoidCallback? onRemoveRequested;

  /// The label of the card the reel sits on, said before the reel, or null when the crew does not
  /// track its cards or the reel has none.
  final String? cardLabel;

  /// Called to change the card of the device, replacing the entry opening a new reel, or null when
  /// the crew does not track its cards or the gesture is withheld.
  final VoidCallback? onChangeCardRequested;

  /// Class constructor
  const OcptOnSetDeviceCard({
    super.key,
    required this.device,
    required this.line,
    required this.reelLabel,
    required this.microphoneCount,
    required this.onNumberLowered,
    required this.onNumberRaised,
    required this.onNumberTyping,
    required this.onLockPressed,
    required this.onOpinionSelected,
    required this.onNewReelRequested,
    required this.onNumberingRequested,
    required this.onMicrophonesRequested,
    required this.onLensRequested,
    this.cameraBodyName,
    this.onCameraBodyRequested,
    required this.onRenameRequested,
    required this.onRemoveRequested,
    this.cardLabel,
    this.onChangeCardRequested,
  });

  /// Build the card as a [Column] of its three rows.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);
    final select = onOpinionSelected;
    final hasMenu =
        onNewReelRequested != null ||
        onChangeCardRequested != null ||
        onNumberingRequested != null ||
        onMicrophonesRequested != null ||
        onLensRequested != null ||
        onCameraBodyRequested != null ||
        onRenameRequested != null ||
        onRemoveRequested != null;
    final isRecorder = device.kind == OcptRecordingDeviceKind.soundRecorder;
    final isEditable = !line.isVerified && onNumberLowered != null && onNumberRaised != null;
    final isStepped = isEditable && device.numbering == OcptFileNumbering.sequential;
    final subtitle = _subtitle(tr, isRecorder);
    final squareStyle = ocptOnSetLargeButtonStyle(metrics, typography).copyWith(
      minimumSize: WidgetStatePropertyAll(Size(metrics.large, metrics.large)),
      maximumSize: WidgetStatePropertyAll(Size.square(metrics.large)),
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    );

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: metrics.gap,
          children: [
            SizedBox(
              height: metrics.medium,
              child: Row(
                spacing: metrics.gap,
                children: [
                  OcptDeviceOpinionMark(
                    icon: isRecorder ? Icons.mic : Icons.videocam,
                    opinion: line.verdict,
                    size: 40,
                    label: device.label,
                  ),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isRecorder ? device.label : tr.onSetCameraName(device.label),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall
                              ?.merge(typography.listFigure)
                              .copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  if (hasMenu)
                    PopupMenuButton<VoidCallback>(
                      tooltip: tr.onSetDeviceMenuTooltip,
                      icon: const Icon(Icons.more_horiz),
                      style: ocptOnSetSquareButtonStyle(theme.colorScheme, side: metrics.small),
                      padding: EdgeInsets.zero,
                      onSelected: (action) => action(),
                      itemBuilder: (context) => [
                        if (onNewReelRequested != null)
                          PopupMenuItem(
                            value: onNewReelRequested,
                            child: Text(
                              isRecorder ? tr.onSetDeviceMenuNewFolder : tr.onSetDeviceMenuNewReel,
                            ),
                          ),
                        if (onChangeCardRequested != null)
                          PopupMenuItem(
                            value: onChangeCardRequested,
                            child: Text(tr.onSetCardsMenuChange),
                          ),
                        if (onLensRequested != null)
                          PopupMenuItem(
                            value: onLensRequested,
                            child: Text(tr.onSetDeviceMenuLens),
                          ),
                        if (onCameraBodyRequested != null)
                          PopupMenuItem(
                            value: onCameraBodyRequested,
                            child: Text(tr.onSetDeviceMenuCameraBody),
                          ),
                        if (onNumberingRequested != null)
                          PopupMenuItem(
                            value: onNumberingRequested,
                            child: Text(tr.onSetDeviceMenuNumbering),
                          ),
                        if (onMicrophonesRequested != null)
                          PopupMenuItem(
                            value: onMicrophonesRequested,
                            child: Text(tr.onSetDeviceMenuMicrophones),
                          ),
                        if (onRenameRequested != null)
                          PopupMenuItem(
                            value: onRenameRequested,
                            child: Text(tr.onSetDeviceMenuRename),
                          ),
                        if (onRemoveRequested != null)
                          PopupMenuItem(
                            value: onRemoveRequested,
                            child: Text(tr.onSetDeviceMenuRemove),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            SizedBox(
              height: metrics.large,
              child: Row(
                spacing: metrics.gap,
                children: [
                  if (isStepped)
                    Tooltip(
                      message: tr.onSetFileNumberLessTooltip,
                      child: OutlinedButton(
                        style: squareStyle,
                        onPressed: onNumberLowered,
                        child: const Icon(Icons.remove),
                      ),
                    ),
                  Expanded(
                    child: Tooltip(
                      message: tr.onSetFileNumberEditTooltip,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(OcptFileNumberMark.radius),
                        onTap: isEditable ? onNumberTyping : null,
                        child: OcptFileNumberMark(
                          fileNumber: line.fileNumber,
                          isVerified: line.isVerified,
                          height: metrics.large,
                          style: typography.timer,
                        ),
                      ),
                    ),
                  ),
                  if (isStepped)
                    Tooltip(
                      message: tr.onSetFileNumberMoreTooltip,
                      child: OutlinedButton(
                        style: squareStyle,
                        onPressed: onNumberRaised,
                        child: const Icon(Icons.add),
                      ),
                    ),
                  if (onLockPressed != null)
                    Tooltip(
                      message: line.isVerified
                          ? tr.onSetFileNumberUnlockTooltip
                          : tr.onSetFileNumberLockTooltip,
                      child: OutlinedButton(
                        style: squareStyle,
                        onPressed: onLockPressed,
                        child: Icon(line.isVerified ? Icons.lock : Icons.lock_open),
                      ),
                    ),
                ],
              ),
            ),
            Row(
              spacing: metrics.gap,
              children: [
                for (final verdict in ocptTakeVerdictChoices)
                  Expanded(
                    child: OcptOnSetVerdictButton(
                      verdict: verdict,
                      isOn: line.verdict == verdict,
                      onPressed: select == null ? null : () => select(verdict),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Get the grey line under the name: the reel of a camera with the lens mounted and the body, or
  /// the day folder of a recorder with the count of its microphones.
  String _subtitle(Tr tr, bool isRecorder) {
    final reel = reelLabel;
    final card = cardLabel == null ? '' : '$cardLabel · ';
    if (!isRecorder) {
      final lens = line.lens.trim();

      return card +
          (reel == null ? tr.onSetReelNone : tr.onSetReelName(reel)) +
          (lens.isEmpty ? '' : ' · $lens') +
          (cameraBodyName == null ? '' : ' · $cameraBodyName');
    }

    final folder = reel == null ? tr.onSetRecorderFolderNone : tr.onSetRecorderFolder(reel);

    return card +
        (microphoneCount == 0 ? folder : '$folder · ${tr.onSetMicrophoneCount(microphoneCount)}');
  }
}
