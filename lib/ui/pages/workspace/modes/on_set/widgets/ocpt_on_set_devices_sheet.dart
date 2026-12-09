// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';

/// The sheet of the recording devices of a take: a card per camera, then the button adding one.
///
/// A callback taking a device id is null to withhold the gesture it stands for, which the
/// read-only preview does for every one of them.
class OcptOnSetDevicesSheet extends StatelessWidget {
  /// The number of the take the sheet is about.
  final int takeNumber;

  /// The id of the take the sheet is about.
  final String takeId;

  /// The devices, their reels and their lines.
  final OcptOnSetMedia media;

  /// What the last verification did, as the line to show under the cards, or null.
  final String? verificationText;

  /// Called to lower the number of a device's line.
  final ValueChanged<String>? onNumberLowered;

  /// Called to raise the number of a device's line.
  final ValueChanged<String>? onNumberRaised;

  /// Called to type the number of a device's line.
  final ValueChanged<String>? onNumberTyping;

  /// Called to verify the number of a device's line or open its lock.
  final ValueChanged<String>? onLockPressed;

  /// Called with the device and the opinion pressed.
  final void Function(String deviceId, OcptTakeVerdict verdict)? onOpinionSelected;

  /// Called to open a new reel of a device.
  final ValueChanged<String>? onNewReelRequested;

  /// Called to type the lens of a device.
  final ValueChanged<String>? onLensRequested;

  /// Called to rename a device.
  final ValueChanged<String>? onRenameRequested;

  /// Called to take a device off the take.
  final ValueChanged<String>? onRemoveRequested;

  /// Called to add a camera to the take, or null to withhold the button.
  final VoidCallback? onAddCameraRequested;

  /// Called to take the last verification back.
  final VoidCallback? onVerificationUndone;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetDevicesSheet({
    super.key,
    required this.takeNumber,
    required this.takeId,
    required this.media,
    required this.verificationText,
    required this.onNumberLowered,
    required this.onNumberRaised,
    required this.onNumberTyping,
    required this.onLockPressed,
    required this.onOpinionSelected,
    required this.onNewReelRequested,
    required this.onLensRequested,
    required this.onRenameRequested,
    required this.onRemoveRequested,
    required this.onAddCameraRequested,
    required this.onVerificationUndone,
    required this.onClosed,
  });

  /// Build the sheet as a [Column]: the header, the scrolling cards and the transient line.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final lines = media.linesOf(takeId);
    final text = verificationText;

    return Column(
      children: [
        OcptOnSetSheetHeader(title: tr.onSetDevicesTitle(takeNumber), onClosed: onClosed),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            children: [
              if (lines.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: metrics.large),
                  child: Center(
                    child: Text(
                      tr.onSetDevicesLineNoCamera,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              for (final line in lines)
                if (media.deviceOf(line.deviceId) case final device?)
                  Padding(
                    padding: EdgeInsets.only(bottom: metrics.gap),
                    child: OcptOnSetDeviceCard(
                      device: device,
                      line: line,
                      reelLabel: media.loadOf(line.loadId)?.label,
                      onNumberLowered: _bind(onNumberLowered, device.id),
                      onNumberRaised: _bind(onNumberRaised, device.id),
                      onNumberTyping: _bind(onNumberTyping, device.id),
                      onLockPressed: _bind(onLockPressed, device.id),
                      onOpinionSelected: onOpinionSelected == null
                          ? null
                          : (verdict) => onOpinionSelected!(device.id, verdict),
                      onNewReelRequested: _bind(onNewReelRequested, device.id),
                      onLensRequested: _bind(onLensRequested, device.id),
                      onRenameRequested: _bind(onRenameRequested, device.id),
                      onRemoveRequested: _bind(onRemoveRequested, device.id),
                    ),
                  ),
              if (onAddCameraRequested != null)
                OutlinedButton.icon(
                  onPressed: onAddCameraRequested,
                  icon: const Icon(Icons.videocam_outlined),
                  label: Text(tr.onSetDevicesAddCamera),
                ),
            ],
          ),
        ),
        if (text != null)
          Material(
            color: theme.colorScheme.surfaceContainerHigh,
            child: SizedBox(
              height: metrics.large,
              child: Padding(
                padding: const EdgeInsets.only(left: 16, right: 8),
                child: Row(
                  children: [
                    Expanded(child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis)),
                    if (onVerificationUndone != null)
                      TextButton(
                        onPressed: onVerificationUndone,
                        child: Text(tr.onSetVerificationUndo),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// Bind [callback] to [deviceId], or null when the gesture is withheld.
  VoidCallback? _bind(ValueChanged<String>? callback, String deviceId) =>
      callback == null ? null : () => callback(deviceId);
}
