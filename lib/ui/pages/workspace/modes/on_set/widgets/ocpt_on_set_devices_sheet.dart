// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_list_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sound_control.dart';

/// The sheet of the recording devices of a take: a card per camera, then the button adding one.
///
/// A sheet [scope]d to one kind of device holds that trade's cards alone (and the sound control
/// only when the scope is the recorders'), adds a device of that kind straight away, and ends with
/// a row naming what the other trade holds, which widens the sheet to every device.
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

  /// Whether the take has sound.
  final bool hasSound;

  /// Whether the shot of the take is planned without sound in the shot list.
  final bool isPlannedWithoutSound;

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

  /// Called with `true` to give the take sound or `false` to take it away, or null to withhold the
  /// control.
  final ValueChanged<bool>? onSoundChanged;

  /// Called to open a new reel, or a new folder, of a device.
  final ValueChanged<String>? onNewReelRequested;

  /// Called to choose how a device names its files.
  final ValueChanged<String>? onNumberingRequested;

  /// Called to open the microphones of a sound recorder.
  final ValueChanged<String>? onMicrophonesRequested;

  /// Called to type the lens of a device.
  final ValueChanged<String>? onLensRequested;

  /// Called to choose the body of a camera.
  final ValueChanged<String>? onCameraBodyRequested;

  /// The name of each element a camera line may name, by id.
  final Map<String, String> cameraBodyNameById;

  /// Called to rename a device.
  final ValueChanged<String>? onRenameRequested;

  /// Called to take a device off the take.
  final ValueChanged<String>? onRemoveRequested;

  /// Called to add a device to the take, or null to withhold the button.
  final VoidCallback? onAddDeviceRequested;

  /// Called to take the last verification back.
  final VoidCallback? onVerificationUndone;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// The kind of device the sheet is narrowed to, or null while it shows every device.
  final OcptRecordingDeviceKind? scope;

  /// Called to show every device, or null to leave out the row that does.
  final VoidCallback? onScopeWidened;

  /// Whether the take records sound alone: the control giving it sound or taking it away is then
  /// not shown.
  final bool isSoundOnly;

  /// The label of the card a device's reel sits on, by the reel's id, when the crew tracks its
  /// cards; empty otherwise.
  final Map<String, String> cardLabelByReelId;

  /// Called with a device's id to change its card, replacing the entry opening a new reel, or null
  /// when the crew does not track its cards or the gesture is withheld.
  final ValueChanged<String>? onChangeCardRequested;

  /// The transient line saying a card left its device before it was offloaded, or null.
  final String? departureText;

  /// Class constructor
  const OcptOnSetDevicesSheet({
    super.key,
    required this.takeNumber,
    required this.takeId,
    required this.media,
    required this.hasSound,
    required this.isPlannedWithoutSound,
    required this.verificationText,
    required this.onNumberLowered,
    required this.onNumberRaised,
    required this.onNumberTyping,
    required this.onLockPressed,
    required this.onOpinionSelected,
    required this.onSoundChanged,
    required this.onNewReelRequested,
    required this.onNumberingRequested,
    required this.onMicrophonesRequested,
    required this.onLensRequested,
    required this.onRenameRequested,
    required this.onRemoveRequested,
    required this.onAddDeviceRequested,
    required this.onVerificationUndone,
    required this.onClosed,
    this.scope,
    this.onScopeWidened,
    this.isSoundOnly = false,
    this.cardLabelByReelId = const {},
    this.cameraBodyNameById = const {},
    this.onCameraBodyRequested,
    this.onChangeCardRequested,
    this.departureText,
  });

  /// Build the sheet as a [Column]: the header, the scrolling cards and the transient line.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final allLines = media.linesOf(takeId);
    final lines = [
      for (final line in allLines)
        if (scope == null || media.deviceOf(line.deviceId)?.kind == scope) line,
    ];
    final text = verificationText ?? departureText;
    final otherCount = scope == null ? 0 : allLines.length - lines.length;

    return Column(
      children: [
        OcptOnSetSheetHeader(title: tr.onSetDevicesTitle(takeNumber), onClosed: onClosed),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            children: [
              if (!isSoundOnly && scope != OcptRecordingDeviceKind.camera)
                Padding(
                  padding: EdgeInsets.only(bottom: metrics.gap),
                  child: OcptOnSetSoundControl(
                    hasSound: hasSound,
                    isPlannedWithoutSound: isPlannedWithoutSound,
                    onChanged: onSoundChanged,
                  ),
                ),
              if (lines.isEmpty && scope != OcptRecordingDeviceKind.soundRecorder)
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
                      microphoneCount: media.inputsOf(device.id).length,
                      onNumberLowered: _bind(onNumberLowered, device.id),
                      onNumberRaised: _bind(onNumberRaised, device.id),
                      onNumberTyping: _bind(onNumberTyping, device.id),
                      onLockPressed: _bind(onLockPressed, device.id),
                      onOpinionSelected: onOpinionSelected == null
                          ? null
                          : (verdict) => onOpinionSelected!(device.id, verdict),
                      onNewReelRequested: onChangeCardRequested == null
                          ? _bind(onNewReelRequested, device.id)
                          : null,
                      onChangeCardRequested: _bind(onChangeCardRequested, device.id),
                      cardLabel: line.loadId == null ? null : cardLabelByReelId[line.loadId],
                      onNumberingRequested: _bind(onNumberingRequested, device.id),
                      onMicrophonesRequested: device.kind == OcptRecordingDeviceKind.soundRecorder
                          ? _bind(onMicrophonesRequested, device.id)
                          : null,
                      onLensRequested: device.kind == OcptRecordingDeviceKind.camera
                          ? _bind(onLensRequested, device.id)
                          : null,
                      cameraBodyName: device.kind == OcptRecordingDeviceKind.camera
                          ? cameraBodyNameById[line.elementId]
                          : null,
                      onCameraBodyRequested: device.kind == OcptRecordingDeviceKind.camera
                          ? _bind(onCameraBodyRequested, device.id)
                          : null,
                      onRenameRequested: _bind(onRenameRequested, device.id),
                      onRemoveRequested: _bind(onRemoveRequested, device.id),
                    ),
                  ),
              if (onAddDeviceRequested != null)
                OutlinedButton.icon(
                  onPressed: onAddDeviceRequested,
                  icon: const Icon(Icons.add),
                  label: Text(switch (scope) {
                    OcptRecordingDeviceKind.camera => tr.onSetDevicesAddCamera,
                    OcptRecordingDeviceKind.soundRecorder => tr.onSetAddRecorderTitle,
                    null => tr.onSetDevicesAddDevice,
                  }),
                ),
              if (onScopeWidened != null && scope != null)
                _OcptOnSetOtherTradeRow(
                  scope: scope!,
                  otherCount: otherCount,
                  hasSound: hasSound,
                  onPressed: onScopeWidened!,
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
                    if (verificationText != null && onVerificationUndone != null)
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

/// The row ending a scoped sheet: what the other trade holds on the take, opening the whole
/// sheet. It is left out when the other trade holds nothing to show.
class _OcptOnSetOtherTradeRow extends StatelessWidget {
  /// The kind of device the sheet is narrowed to.
  final OcptRecordingDeviceKind scope;

  /// How many lines of the other kind the take holds.
  final int otherCount;

  /// Whether the take has sound.
  final bool hasSound;

  /// Called to show every device.
  final VoidCallback onPressed;

  /// Class constructor
  const _OcptOnSetOtherTradeRow({
    required this.scope,
    required this.otherCount,
    required this.hasSound,
    required this.onPressed,
  });

  /// Build the row, or nothing when the other trade has no line and the take has nothing to say of
  /// it.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final isPicture = scope == OcptRecordingDeviceKind.soundRecorder;
    if (otherCount == 0 && (isPicture || hasSound)) {
      return const SizedBox.shrink();
    }

    return OcptOnSetListRow(
      sideMargin: 0,
      leading: Icon(isPicture ? Icons.videocam : Icons.mic),
      title: Text(
        isPicture ? tr.onSetDevicesOtherPicture(otherCount) : tr.onSetDevicesOtherSound(otherCount),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: onPressed,
    );
  }
}
