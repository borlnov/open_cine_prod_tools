// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_cards_rows.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_strip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_verdict_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_role_parts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sound_control.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_tag_chips.dart';

/// The body of the on-set mode for the sound mixer, who asks one question of a take: is its sound
/// good?
///
/// The take says whether it has sound, and each recorder gets its opinion buttons; the button
/// adding a note opens the notes sheet on the sound family, where the microphone is asked. Under
/// each the line of what it records on (card, folder, file number, microphones). Under them the
/// notes on the sound, the state of the cards, what the shot's own sound note says and the
/// sound-only takes of the day. A shot with no take yet says so and keeps what
/// depends on no take. Whatever writes is withheld, not disabled, under a read-only preview.
class OcptOnSetSoundBody extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// The shot the body is about.
  final OcptShot shot;

  /// The take looked at, or null while the shot has none.
  final OcptTake? take;

  /// The number of the take after the one looked at, or null when the last one is looked at.
  final int? nextTakeNumber;

  /// Called to go to the take after the one looked at, or null to withhold the button.
  final VoidCallback? onNextRequested;

  /// Class constructor
  const OcptOnSetSoundBody({
    super.key,
    required this.state,
    required this.shot,
    required this.take,
    required this.nextTakeNumber,
    required this.onNextRequested,
  });

  /// Build the body as a scrolling [OcptOnSetRoleColumn].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final current = take;
    final isReadOnly = state.isReadOnly;
    final soundNote = shot.sound.trim();

    return OcptOnSetRoleColumn(
      children: [
        if (current == null)
          const OcptOnSetRoleNoTake()
        else ...[
          OcptOnSetRoleTitle(
            title: ocptOnSetRoleTakeTitle(tr, shot, current),
            nextTakeNumber: nextTakeNumber,
            onNextRequested: onNextRequested,
          ),
          if (!shot.isSoundOnly)
            OcptOnSetSoundControl(
              hasSound: !current.isMos,
              isPlannedWithoutSound: shot.isMos,
              onChanged: isReadOnly
                  ? null
                  : (hasSound) => context.read<OcptOnSetMediaBloc>().add(
                      OcptOnSetMediaTakeSoundSetEvent(takeId: current.id, hasSound: hasSound),
                    ),
            ),
          if (!current.isMos)
            for (final line in state.mediaForTake(current.id).linesOf(current.id))
              if (state.mediaForTake(current.id).deviceOf(line.deviceId) case final device?
                  when device.kind == OcptRecordingDeviceKind.soundRecorder)
                _OcptOnSetRecorderRow(state: state, take: current, device: device, line: line),
          if (!isReadOnly)
            OutlinedButton.icon(
              style: ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context)),
              onPressed: () => context.read<OcptOnSetTagsBloc>().add(
                OcptOnSetTagsOpenedEvent(takeId: current.id, family: OcptTakeTagFamily.sound),
              ),
              icon: const Icon(Icons.edit_note),
              label: Text(tr.onSetNotesAdd),
            ),
          if (state.tagsOf(current.id).any((tag) => tag.family == OcptTakeTagFamily.sound))
            OcptOnSetTakeTagChips(state: state, take: current, family: OcptTakeTagFamily.sound),
        ],
        OcptOnSetCardsRoleRow(state: state, kind: OcptRecordingDeviceKind.soundRecorder),
        if (soundNote.isNotEmpty)
          SizedBox(
            height: metrics.medium,
            child: Row(
              spacing: metrics.gap,
              children: [
                Icon(Icons.mic_none, color: theme.colorScheme.onSurfaceVariant),
                Expanded(child: Text(soundNote, maxLines: 2, overflow: TextOverflow.ellipsis)),
              ],
            ),
          ),
        OcptOnSetRoleRow(
          label: tr.onSetRoleSoundOnlyOfDay(state.soundOnlyTakesOfDay.length),
          onPressed: () =>
              context.read<OcptOnSetBloc>().add(const OcptOnSetSoundOnlyListOpenedEvent()),
        ),
      ],
    );
  }
}

/// The part of one recorder of the take: its opinion buttons, then the line of what it records on
/// (its card, its day folder, the number of its file and its microphones).
class _OcptOnSetRecorderRow extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// The take judged.
  final OcptTake take;

  /// The recorder.
  final OcptRecordingDevice device;

  /// What the recorder recorded of the take.
  final OcptTakeMedia line;

  /// Class constructor
  const _OcptOnSetRecorderRow({
    required this.state,
    required this.take,
    required this.device,
    required this.line,
  });

  /// Build the part, with no gesture at all under a read-only preview.
  @override
  Widget build(BuildContext context) {
    final metrics = OcptOnSetMetrics.of(context);
    final isReadOnly = state.isReadOnly;
    final media = state.mediaForTake(take.id);
    final reel = media.loadOf(line.loadId);
    final card = state.tracksMediaOffload ? media.cardOf(reel?.cardId) : null;
    final mediaBloc = context.read<OcptOnSetMediaBloc>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: metrics.gap,
      children: [
        OcptOnSetDeviceVerdictRow(
          kind: device.kind,
          label: device.label,
          opinion: line.verdict,
          onOpinionSelected: isReadOnly
              ? null
              : (verdict) => mediaBloc.add(
                  OcptOnSetMediaVerdictSelectedEvent(
                    takeId: take.id,
                    deviceId: device.id,
                    verdict: verdict,
                  ),
                ),
        ),
        OcptOnSetDeviceStrip(
          kind: device.kind,
          cameraBody: null,
          onCameraBodyRequested: null,
          lens: '',
          plannedLens: '',
          isLensGapShown: false,
          cardLabel: card?.label,
          reelLabel: reel?.label,
          fileNumber: line.fileNumber,
          isVerified: line.isVerified,
          microphoneCount: media.inputsOf(device.id).length,
          onLensRequested: null,
          onNumbersRequested: isReadOnly
              ? null
              : () => mediaBloc.add(
                  OcptOnSetMediaSheetOpenedEvent(
                    takeId: take.id,
                    scope: OcptRecordingDeviceKind.soundRecorder,
                  ),
                ),
        ),
      ],
    );
  }
}
