// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_new_shot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_duration_format.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_all_shots_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_all_shots_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_sound_only_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_sound_only_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_square_mark.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_next_up_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sound_only_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_notes.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_takes_sheet.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';

/// The log of the takes of the shot shown, wired to the mode: the takes of the shot, the other
/// shots of its sequence that have takes, and the sound-only takes of the day.
///
/// A [isDocked] panel is a column of the mode, or sits under the body of a role, rather than a
/// sheet that opens: it has no close button.
class OcptOnSetTakesPanel extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Whether the panel is a column of the mode and never closes.
  final bool isDocked;

  /// Whether the panel lists the takes of the shot shown alone, with no segment: under the body of
  /// the wide layout, whose right column holds the whole log.
  final bool isShotOnly;

  /// Class constructor
  const OcptOnSetTakesPanel({
    super.key,
    required this.state,
    this.isDocked = false,
    this.isShotOnly = false,
  });

  /// Build the sheet of the takes of the shot shown.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final modeBloc = context.read<OcptOnSetBloc>();
    final takesBloc = context.read<OcptOnSetTakesBloc>();
    final shown = state.shownShot;
    final takes = shown == null ? const <OcptTake>[] : state.takesOf(shown.id);

    return OcptOnSetTakesSheet(
      isOpenedOnSounds: state.isTakesOnSounds,
      shotCode: shown == null ? '' : ocptShotCodeLabelOf(tr, shown),
      takeRows: _takeRows(
        tr,
        state,
        takes,
        takesState: context.watch<OcptOnSetTakesBloc>().state,
        isSoundOnlyShot: shown?.isSoundOnly ?? false,
      ),
      sequenceRows: _sequenceRows(tr, state, modeBloc),
      soundOnlyRows: [
        for (final take in state.soundOnlyTakesOfDay.map(
          context.watch<OcptOnSetSoundOnlyBloc>().state.takeAsStopped,
        ))
          (
            title: tr.onSetSoundOnlyTitleWithKind(
              tr.onSetSoundOnlyTitle(take.takeNumber),
              take.soundOnlyKind == null ? '' : ocptSoundOnlyKindLabel(tr, take.soundOnlyKind!),
            ),
            duration: take.durationMs == null
                ? null
                : ocptFormatTakeDuration(Duration(milliseconds: take.durationMs!)),
            attachedTo: ocptOnSetSoundOnlyAttachedLine(tr, state, take),
            label: take.label.isEmpty ? null : take.label,
            onTap: () => context.read<OcptOnSetSoundOnlyBloc>().add(
              OcptOnSetSoundOnlyOpenedEvent(takeId: take.id),
            ),
          ),
      ],
      onNewSoundOnlyRequested: state.isReadOnly
          ? null
          : () => context.read<OcptOnSetSoundOnlyBloc>().add(
              const OcptOnSetSoundOnlyKindsRequestedEvent(),
            ),
      onTakeSelected: (takeNumber) {
        takesBloc.add(OcptOnSetTakeReviewedEvent(takeNumber: takeNumber));
        if (!isDocked) {
          modeBloc.add(const OcptOnSetPanelClosedEvent());
        }
      },
      onLegendRequested: () =>
          modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.legend)),
      onAllShotsRequested: () =>
          context.read<OcptOnSetAllShotsBloc>().add(const OcptOnSetAllShotsOpenedEvent()),
      onClosed: isDocked ? null : () => modeBloc.add(const OcptOnSetPanelClosedEvent()),
      hasSegments: !isShotOnly,
    );
  }
}

/// The list of what the day still holds, wired to the mode: a shot line looks at the shot, and the
/// last line adds one.
///
/// A [isDocked] panel is the left column of the wide layout rather than a sheet that opens: it has
/// no close button.
class OcptOnSetNextUpPanel extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Whether the panel is a column of the mode and never closes.
  final bool isDocked;

  /// Class constructor
  const OcptOnSetNextUpPanel({super.key, required this.state, this.isDocked = false});

  /// Build the list of the day.
  @override
  Widget build(BuildContext context) {
    final modeBloc = context.read<OcptOnSetBloc>();

    return OcptOnSetNextUpSheet(
      lines: state.lines,
      liveShotId: state.liveShot?.id,
      onShotSelected: (shotId) => modeBloc.add(OcptOnSetShotConsultedEvent(shotId: shotId)),
      onNewShotRequested:
          state.isReadOnly || ocptOnSetDaySequences(state.shotLists, state.lines).isEmpty
          ? null
          : () => context.read<OcptOnSetNewShotBloc>().add(const OcptOnSetNewShotRequestedEvent()),
      onClosed: isDocked ? null : () => modeBloc.add(const OcptOnSetPanelClosedEvent()),
    );
  }
}

/// Get the other shots of the sequence of the shot shown that have takes, as lines of the takes
/// sheet.
List<OcptOnSetSequenceShotRow> _sequenceRows(Tr tr, OcptOnSetState state, OcptOnSetBloc modeBloc) {
  final shown = state.shownShot;
  final sceneId = shown?.sceneId;
  if (shown == null || sceneId == null) {
    return const [];
  }

  return [
    for (final list in state.shotLists)
      for (final sequence in list.sequences)
        if (sequence is OcptSceneShotSequence && sequence.sceneId == sceneId)
          for (final shot in sequence.shots)
            if (shot.id != shown.id && state.takesOf(shot.id).isNotEmpty)
              _sequenceRow(tr, state, modeBloc, shot),
  ];
}

/// Build the line of [shot] for the sequence segment of the takes sheet.
OcptOnSetSequenceShotRow _sequenceRow(
  Tr tr,
  OcptOnSetState state,
  OcptOnSetBloc modeBloc,
  OcptShot shot,
) {
  final takes = state.takesOf(shot.id);
  final circled = takes.where((take) => take.isCircled).toList();
  final count = tr.onSetTakesSequenceSummary(takes.length);

  return (
    code: ocptShotCodeLabelOf(tr, shot),
    value: ocptShotSizeOrNatureOf(tr, shot),
    status: switch (shot.status) {
      OcptShotStatus.shot => tr.onSetStatusValidated,
      OcptShotStatus.retake => tr.onSetRedoShot,
      OcptShotStatus.toShoot => tr.onSetStatusInProgress,
    },
    summary: circled.isEmpty ? count : tr.onSetTakesSequenceCircled(count, circled.last.takeNumber),
    onTap: () => modeBloc.add(OcptOnSetShotConsultedEvent(shotId: shot.id)),
  );
}

/// Build the rows of the takes of the shot shown, the take looked at being the one reviewed, else
/// the last.
List<OcptOnSetTakeRowData> _takeRows(
  Tr tr,
  OcptOnSetState state,
  List<OcptTake> takes, {
  required OcptOnSetTakesState takesState,
  required bool isSoundOnlyShot,
}) {
  final viewedNumber =
      takesState.reviewedTakeNumber ?? (takes.isEmpty ? null : takes.last.takeNumber);

  return [
    for (final take in takes.map(takesState.takeAsStopped))
      (
        take: take,
        isTiming: take.durationMs == null && takesState.startedAtByTakeId.containsKey(take.id),
        isViewed: take.takeNumber == viewedNumber,
        hasVerdict: !isSoundOnlyShot,
        squares: _deviceSquares(state.media, take, soundOnly: isSoundOnlyShot),
        tagsText: ocptOnSetTagsJoined(tr, state, take),
        identityText: _identityText(state.media, take),
      ),
  ];
}

/// Get the squares of the devices of [take], the recorders alone for a sound-only shot.
List<OcptOnSetDeviceSquare> _deviceSquares(
  OcptOnSetMedia media,
  OcptTake take, {
  required bool soundOnly,
}) => [
  for (final line in media.linesOf(take.id))
    if (media.deviceOf(line.deviceId) case final device?)
      if (!soundOnly || device.kind == OcptRecordingDeviceKind.soundRecorder)
        (label: device.label, opinion: line.verdict),
];

/// Get what identifies [take] when it has no tag: its lenses, its reels and its file numbers.
String _identityText(OcptOnSetMedia media, OcptTake take) {
  final parts = <String>[];
  for (final line in media.linesOf(take.id)) {
    for (final part in [line.lens, media.loadOf(line.loadId)?.label ?? '', line.fileNumber]) {
      if (part.isNotEmpty && !parts.contains(part)) {
        parts.add(part);
      }
    }
  }

  return parts.join(' · ');
}
