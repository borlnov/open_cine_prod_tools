// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sound_only_take.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_attach_step.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_sound_only_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_sound_only_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_sound_only_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_attach_scenes_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_attach_shot_takes_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_attachments.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_pick_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sound_only_kinds_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sound_only_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_devices_line.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_notes.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_schedule_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

/// Get the title of the sound-only take [take] as every list says it: with its day tag when the
/// day is known.
String ocptOnSetSoundOnlyListTitle(Tr tr, OcptOnSetState state, OcptTake take) {
  final day = state.schedule?.daysById[take.shootingDayId];

  return ocptImprovisedSoundOnlyTitle(
    tr,
    take.takeNumber,
    dayTag: day == null ? null : ocptScheduleDayTagLabel(tr, day.dayNumber),
  );
}

/// Get the line of what [take] is attached to, as the lists of sound-only takes show it, or null
/// when it is attached to nothing.
String? ocptOnSetSoundOnlyAttachedLine(Tr tr, OcptOnSetState state, OcptTake take) {
  final parts = ocptOnSetSoundOnlyAttachmentTexts(tr, state, take);

  return parts.isEmpty ? null : parts.join(' · ');
}

/// Get the text of each thing [take] is attached to: its shot (and take), its sequences, its
/// location and its set.
List<String> ocptOnSetSoundOnlyAttachmentTexts(Tr tr, OcptOnSetState state, OcptTake take) => [
  for (final chip in _attachmentLabels(tr, state, take)) chip.label,
];

/// Get the attachments of a sound-only take, each with its kind and the text of its chip.
List<({OcptOnSetAttachmentKind kind, String? sceneId, String label})> _attachmentLabels(
  Tr tr,
  OcptOnSetState state,
  OcptTake take,
) {
  final labels = <({OcptOnSetAttachmentKind kind, String? sceneId, String label})>[];
  final shot = take.shotId == null ? null : state.plan?.shotsById[take.shotId];
  if (shot != null) {
    final related = take.relatedTakeId == null ? null : state.takeById(take.relatedTakeId!);
    final code = ocptShotCodeLabelOf(tr, shot);
    labels.add((
      kind: OcptOnSetAttachmentKind.shot,
      sceneId: null,
      label: related == null ? code : '$code · ${tr.onSetSoundOnlyTakeChip(related.takeNumber)}',
    ));
  }
  final sequences = _sequencesOf(state);
  for (final sceneId in take.sceneIds) {
    final sequence = sequences[sceneId];
    labels.add((
      kind: OcptOnSetAttachmentKind.scene,
      sceneId: sceneId,
      label: sequence == null ? sceneId : _sequenceLabel(sequence),
    ));
  }
  final location = state.places.locationNameOf(take.locationId);
  if (location != null) {
    labels.add((kind: OcptOnSetAttachmentKind.location, sceneId: null, label: location));
  }
  final set = state.places.setNameOf(take.setId);
  if (set != null) {
    labels.add((kind: OcptOnSetAttachmentKind.set, sceneId: null, label: set));
  }

  return labels;
}

/// Get the sequences of every shot list the mode holds, by scene id.
Map<String, OcptSceneShotSequence> _sequencesOf(OcptOnSetState state) => {
  for (final list in state.shotLists)
    for (final sequence in list.sequences)
      if (sequence is OcptSceneShotSequence) sequence.sceneId: sequence,
};

/// Get the short name of [sequence]: its number then its heading.
String _sequenceLabel(OcptSceneShotSequence sequence) =>
    '${sequence.displaySceneNumber} · ${sequence.heading}';

/// The sheets of the sound-only takes improvised on set: the nature to choose, and the sheet of a
/// take with the short sheets of its attachments.
class OcptOnSetSoundOnlyPanel extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetSoundOnlyPanel({super.key, required this.state});

  /// Build the sheet the panel asks for.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final modeBloc = context.read<OcptOnSetBloc>();
    final bloc = context.read<OcptOnSetSoundOnlyBloc>();
    final isReadOnly = state.isReadOnly;

    if (state.panel == OcptOnSetPanel.soundOnlyKinds) {
      final next = state.soundOnlyTakesOfDay.fold<int>(
        0,
        (highest, take) => take.takeNumber > highest ? take.takeNumber : highest,
      );

      return OcptOnSetSoundOnlyKindsSheet(
        title: tr.onSetSoundOnlyTitle(next + 1),
        onKindSelected: isReadOnly
            ? null
            : (kind) => bloc.add(OcptOnSetSoundOnlyCreatedEvent(kind: kind)),
        onClosed: () => modeBloc.add(const OcptOnSetPanelClosedEvent()),
      );
    }

    return BlocBuilder<OcptOnSetSoundOnlyBloc, OcptOnSetSoundOnlyState>(
      builder: (context, soundState) {
        final takeId = soundState.openedTakeId;
        final stored = takeId == null ? null : state.takeById(takeId);
        final take = stored == null ? null : soundState.takeAsStopped(stored);
        if (take == null) {
          return const SizedBox.shrink();
        }

        return switch (soundState.attachStep) {
          OcptOnSetAttachStep.none => _OcptOnSetSoundOnlyBody(
            state: state,
            soundState: soundState,
            take: take,
          ),
          _ => _OcptOnSetAttachStepSheet(state: state, soundState: soundState, take: take),
        };
      },
    );
  }
}

/// The body of the sheet of a sound-only take: its timer, devices, label and attachments.
class _OcptOnSetSoundOnlyBody extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// The state of the sound-only view.
  final OcptOnSetSoundOnlyState soundState;

  /// The sound-only take the sheet is about.
  final OcptTake take;

  /// Class constructor
  const _OcptOnSetSoundOnlyBody({
    required this.state,
    required this.soundState,
    required this.take,
  });

  /// Build the sheet.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final bloc = context.read<OcptOnSetSoundOnlyBloc>();
    final isReadOnly = state.isReadOnly;
    final kind = take.soundOnlyKind;
    final hasVerdict = ocptSoundOnlyHasVerdict(kind);
    final kindLabel = kind == null ? '' : ocptSoundOnlyKindLabel(tr, kind);
    final title = tr.onSetSoundOnlyTitleWithKind(
      tr.onSetSoundOnlyTitle(take.takeNumber),
      kindLabel,
    );

    return OcptOnSetSoundOnlySheet(
      key: ValueKey(take.id),
      title: title,
      take: take,
      timerStartedAt: soundState.startedAtByTakeId[take.id],
      hasVerdict: hasVerdict,
      initialLabel: soundState.pendingLabels[take.id] ?? take.label,
      devicesLine: OcptOnSetTakeDevicesLine(state: state, take: take),
      notes: OcptOnSetTakeNotes(state: state, take: take),
      attachments: OcptOnSetAttachments(
        chips: [
          for (final chip in _attachmentLabels(tr, state, take))
            (
              label: chip.label,
              onRemoved: isReadOnly
                  ? null
                  : () => bloc.add(
                      OcptOnSetSoundOnlyAttachmentRemovedEvent(
                        takeId: take.id,
                        attachment: chip.kind,
                        sceneId: chip.sceneId,
                      ),
                    ),
            ),
        ],
        onAttachRequested: isReadOnly
            ? null
            : () => bloc.add(
                const OcptOnSetSoundOnlyAttachStepOpenedEvent(step: OcptOnSetAttachStep.menu),
              ),
      ),
      onTimerStartRequested: isReadOnly || take.durationMs != null
          ? null
          : () => bloc.add(OcptOnSetSoundOnlyTimerStartedEvent(takeId: take.id)),
      onTimerStopRequested: isReadOnly
          ? null
          : () => bloc.add(OcptOnSetSoundOnlyTimerStoppedEvent(takeId: take.id)),
      onVerdictSelected: isReadOnly
          ? null
          : (verdict) =>
                bloc.add(OcptOnSetSoundOnlyVerdictSelectedEvent(takeId: take.id, verdict: verdict)),
      onCircledToggled: isReadOnly
          ? null
          : () => bloc.add(OcptOnSetSoundOnlyCircledToggledEvent(takeId: take.id)),
      onLabelChanged: isReadOnly
          ? null
          : (label) => bloc.add(OcptOnSetSoundOnlyLabelChangedEvent(takeId: take.id, label: label)),
      onDeleteRequested: isReadOnly ? null : () => _requestDeletion(context),
      onClosed: () => bloc.add(const OcptOnSetSoundOnlyClosedEvent()),
    );
  }

  /// Ask `OcptConfirmDialog` whether [take] really is to be deleted, then tell the sound-only bloc.
  Future<void> _requestDeletion(BuildContext context) async {
    final tr = Tr.of(context);
    final bloc = context.read<OcptOnSetSoundOnlyBloc>();
    final confirmed = await OcptConfirmDialog.show(
      context,
      title: tr.onSetSoundOnlyDeleteTitle(ocptOnSetSoundOnlyListTitle(tr, state, take)),
      message: tr.onSetSoundOnlyDeleteMessage,
      cancelLabel: tr.onSetCancelAction,
      confirmLabel: tr.onSetDeleteTakeAction,
    );
    if (confirmed != true) {
      return;
    }

    bloc.add(OcptOnSetSoundOnlyDeletedEvent(takeId: take.id));
  }
}

/// The short sheet of what a sound-only take is attached to, which the attach step names.
class _OcptOnSetAttachStepSheet extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// The state of the sound-only view.
  final OcptOnSetSoundOnlyState soundState;

  /// The sound-only take the sheet is about.
  final OcptTake take;

  /// Class constructor
  const _OcptOnSetAttachStepSheet({
    required this.state,
    required this.soundState,
    required this.take,
  });

  /// Build the sheet.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final bloc = context.read<OcptOnSetSoundOnlyBloc>();
    void back() =>
        bloc.add(const OcptOnSetSoundOnlyAttachStepOpenedEvent(step: OcptOnSetAttachStep.none));
    void open(OcptOnSetAttachStep step) =>
        bloc.add(OcptOnSetSoundOnlyAttachStepOpenedEvent(step: step));
    final sequences = _sequencesOf(state);
    final dayShots = {for (final shot in state.dayShots) shot.sceneId};

    switch (soundState.attachStep) {
      case OcptOnSetAttachStep.menu:
        return OcptOnSetPickSheet(
          title: tr.onSetSoundOnlyAttach,
          emptyText: '',
          entries: [
            (
              label: tr.onSetSoundOnlyAttachSequences,
              subtitle: null,
              isHeader: false,
              onTap: () => open(OcptOnSetAttachStep.scenes),
            ),
            (
              label: tr.onSetSoundOnlyAttachShot,
              subtitle: null,
              isHeader: false,
              onTap: () => open(OcptOnSetAttachStep.shot),
            ),
            (
              label: tr.onSetSoundOnlyAttachLocation,
              subtitle: null,
              isHeader: false,
              onTap: () => open(OcptOnSetAttachStep.location),
            ),
            (
              label: tr.onSetSoundOnlyAttachSet,
              subtitle: null,
              isHeader: false,
              onTap: () => open(OcptOnSetAttachStep.set),
            ),
          ],
          onClosed: back,
        );
      case OcptOnSetAttachStep.scenes:
        final ordered = [
          ...sequences.values.where((sequence) => dayShots.contains(sequence.sceneId)),
          ...sequences.values.where((sequence) => !dayShots.contains(sequence.sceneId)),
        ];

        return OcptOnSetAttachScenesSheet(
          scenes: [
            for (final sequence in ordered) (id: sequence.sceneId, label: _sequenceLabel(sequence)),
          ],
          ticked: soundState.draftSceneIds,
          onSceneToggled: (sceneId) =>
              bloc.add(OcptOnSetSoundOnlySceneToggledEvent(sceneId: sceneId)),
          onConfirmed: () => bloc.add(const OcptOnSetSoundOnlyScenesConfirmedEvent()),
          onClosed: back,
        );
      case OcptOnSetAttachStep.shot:
        return OcptOnSetPickSheet(
          title: tr.onSetSoundOnlyAttachShot,
          emptyText: tr.onSetSoundOnlyNoShots,
          entries: [
            for (final list in state.shotLists)
              for (final sequence in list.sequences)
                if (sequence is OcptSceneShotSequence && sequence.shots.isNotEmpty) ...[
                  (label: _sequenceLabel(sequence), subtitle: null, isHeader: true, onTap: null),
                  for (final shot in sequence.shots)
                    (
                      label: ocptShotCodeLabelOf(tr, shot),
                      subtitle: ocptShotSummaryOf(tr, shot),
                      isHeader: false,
                      onTap: () => bloc.add(OcptOnSetSoundOnlyShotPickedEvent(shotId: shot.id)),
                    ),
                ],
          ],
          onClosed: back,
        );
      case OcptOnSetAttachStep.shotTakes:
        final shotId = soundState.pickedShotId;
        final shot = shotId == null ? null : state.plan?.shotsById[shotId];
        final takes = shotId == null ? const <OcptTake>[] : state.takesOf(shotId);

        return OcptOnSetAttachShotTakesSheet(
          shotCode: shot == null ? '' : ocptShotCodeLabelOf(tr, shot),
          takeNumbers: [for (final candidate in takes) candidate.takeNumber],
          onTakePicked: (number) {
            final picked = number == null
                ? null
                : takes.firstWhere((candidate) => candidate.takeNumber == number).id;
            bloc.add(OcptOnSetSoundOnlyShotTakePickedEvent(relatedTakeId: picked));
          },
          onClosed: () => open(OcptOnSetAttachStep.shot),
        );
      case OcptOnSetAttachStep.location:
        return OcptOnSetPickSheet(
          title: tr.onSetSoundOnlyAttachLocation,
          emptyText: tr.onSetSoundOnlyNoLocations,
          entries: [
            for (final location in state.places.locations)
              (
                label: location.name,
                subtitle: null,
                isHeader: false,
                onTap: () =>
                    bloc.add(OcptOnSetSoundOnlyLocationPickedEvent(locationId: location.id)),
              ),
          ],
          onClosed: back,
        );
      case OcptOnSetAttachStep.set:
        return OcptOnSetPickSheet(
          title: tr.onSetSoundOnlyAttachSet,
          emptyText: tr.onSetSoundOnlyNoSets,
          entries: [
            for (final location in state.places.locations)
              if (state.places.setsOf(location.id).isNotEmpty) ...[
                (label: location.name, subtitle: null, isHeader: true, onTap: null),
                for (final set in state.places.setsOf(location.id))
                  (
                    label: set.name,
                    subtitle: null,
                    isHeader: false,
                    onTap: () => bloc.add(OcptOnSetSoundOnlySetPickedEvent(setId: set.id)),
                  ),
              ],
          ],
          onClosed: back,
        );
      case OcptOnSetAttachStep.none:
        return const SizedBox.shrink();
    }
  }
}
