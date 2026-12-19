// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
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
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_verdict_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_role_parts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sound_control.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_tag_chips.dart';

/// The body of the on-set mode for the sound mixer, who asks one question of a take: is its sound
/// good?
///
/// The take says whether it has sound, and each recorder gets its opinion buttons; the button
/// adding a note opens the notes sheet on the sound family, where the microphone is asked. Under
/// them the notes on the sound, what the shot's own sound note says, the sound-only takes of the
/// day and the numbers and microphones of the take. A shot with no take yet says so and keeps what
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
                OcptOnSetDeviceVerdictRow(
                  kind: device.kind,
                  label: device.label,
                  opinion: line.verdict,
                  onOpinionSelected: isReadOnly
                      ? null
                      : (verdict) => context.read<OcptOnSetMediaBloc>().add(
                          OcptOnSetMediaVerdictSelectedEvent(
                            takeId: current.id,
                            deviceId: device.id,
                            verdict: verdict,
                          ),
                        ),
                ),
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
        if (current != null)
          OcptOnSetRoleRow(
            label: tr.onSetRoleNumbersAndMics,
            onPressed: () => context.read<OcptOnSetMediaBloc>().add(
              OcptOnSetMediaSheetOpenedEvent(takeId: current.id),
            ),
          ),
        OcptOnSetCardsRoleRow(state: state, kind: OcptRecordingDeviceKind.soundRecorder),
      ],
    );
  }
}
