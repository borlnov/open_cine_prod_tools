// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_new_shot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sound_only_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_duration_format.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_number.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_all_shots_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_all_shots_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_sheet_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_sheet_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_sound_only_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_sound_only_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_sound_only_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_all_shots_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_attachments.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_bottom_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_card_tracking_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_cards_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_cards_rows.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_cinematographer_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_continuity_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_day_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_devices_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_director_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_duplicate_alert.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_floor_plan_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_hair_makeup_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_legend_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_live_band.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_new_shot_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_next_up_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_no_day_screen.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_note_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_notes_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_photo_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_photo_source_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_photo_viewer_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_production_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_set_props_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_sheet_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_skip_take_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sound_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sound_only_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_storyboard_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_devices_line.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_notes.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_takes_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_text_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_event.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

/// The centre of the on-set mode: a phone-shaped column, at most [maxWidth] wide and centred on a
/// wider screen, holding either the shot being shot over its body, or a sheet (the day, what is
/// next up), and the bottom bar under it.
///
/// It is public so that its widget tests pump it with a stubbed bloc.
class OcptOnSetView extends StatelessWidget {
  /// The widest the column grows, in logical pixels; beyond it the column stays centred.
  static const double maxWidth = 480;

  /// The control heights of the mode, chosen by the pointer of the platform.
  final OcptOnSetMetrics metrics;

  /// Class constructor
  const OcptOnSetView({super.key, required this.metrics});

  /// Build the view as a centred, width-limited [BlocBuilder].
  @override
  Widget build(BuildContext context) => BlocBuilder<OcptOnSetBloc, OcptOnSetState>(
    builder: (context, state) {
      if (state.isLoading) {
        return const Center(child: CircularProgressIndicator());
      }

      final mediaQuery = MediaQuery.of(context);

      return MediaQuery(
        data: mediaQuery.copyWith(textScaler: TextScaler.linear(state.textSize.scale)),
        child: Theme(
          data: ocptOnSetThemeOf(Theme.of(context), metrics),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: maxWidth),
              child: state.selectedDayId == null
                  ? OcptOnSetNoDayScreen(
                      onOpenScheduleRequested: () => context.read<OcptWorkspaceBloc>().add(
                        const OcptWorkspaceModeSelectedEvent(mode: OcptWorkspaceMode.schedule),
                      ),
                    )
                  : _OcptOnSetDayColumn(state: state),
            ),
          ),
        ),
      );
    },
  );
}

/// The column of a followed day: the area above the bottom bar, then the bar.
class _OcptOnSetDayColumn extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const _OcptOnSetDayColumn({required this.state});

  /// Build the column, following the takes bloc for the take looked at and its timer.
  @override
  Widget build(BuildContext context) => BlocBuilder<OcptOnSetTakesBloc, OcptOnSetTakesState>(
    builder: (context, takesState) {
      final tr = Tr.of(context);
      final modeBloc = context.read<OcptOnSetBloc>();
      final shotBloc = context.read<OcptOnSetShotBloc>();
      final takesBloc = context.read<OcptOnSetTakesBloc>();
      final isReadOnly = state.isReadOnly;
      final liveShot = state.liveShot;
      final next = liveShot == null ? null : ocptOnSetShotAfter(state.lines, liveShot.id);
      final isProgressOffered =
          !state.isConsulting && liveShot?.status == OcptShotStatus.shot && next != null;
      final nextTakeNumber = ocptNextTakeNumber(
        liveNumbers: [
          if (liveShot != null)
            for (final take in state.takesOf(liveShot.id)) take.takeNumber,
        ],
        skipTo: takesState.skipToNumber,
      );

      final String? gestureLabel;
      final IconData? gestureIcon;
      final VoidCallback? onGesture;
      if (state.isConsulting) {
        gestureLabel = tr.onSetBackToLive;
        gestureIcon = null;
        onGesture = () => modeBloc.add(const OcptOnSetLiveRestoredEvent());
      } else if (isProgressOffered &&
          !isReadOnly &&
          (state.role == OcptOnSetRole.scriptSupervisor || state.role == OcptOnSetRole.director)) {
        gestureLabel = tr.onSetProgressGesture(state.validatedShotCount, state.dayShots.length);
        gestureIcon = null;
        onGesture = () => shotBloc.add(OcptOnSetShotDesignatedEvent(shotId: next.id));
      } else if (liveShot != null && !isReadOnly) {
        switch (state.role) {
          case OcptOnSetRole.scriptSupervisor || OcptOnSetRole.director:
            gestureLabel = liveShot.isSoundOnly
                ? tr.onSetSoundOnlyGesture
                : tr.onSetAddTake(nextTakeNumber);
            gestureIcon = Icons.add;
            onGesture = () => takesBloc.add(const OcptOnSetTakeAddedEvent());
          case OcptOnSetRole.cinematographer ||
              OcptOnSetRole.production ||
              OcptOnSetRole.hairMakeUpCostume ||
              OcptOnSetRole.setAndProps:
            gestureLabel = tr.onSetContinuityPhoto;
            gestureIcon = Icons.photo_camera_outlined;
            onGesture = () =>
                context.read<OcptOnSetPhotosBloc>().add(const OcptOnSetPhotoRequestedEvent());
          case OcptOnSetRole.sound:
            gestureLabel = tr.onSetSoundOnlyGesture;
            gestureIcon = Icons.mic_none;
            onGesture = liveShot.isSoundOnly
                ? () => takesBloc.add(const OcptOnSetTakeAddedEvent())
                : () => context.read<OcptOnSetSoundOnlyBloc>().add(
                    const OcptOnSetSoundOnlyKindsRequestedEvent(),
                  );
        }
      } else {
        gestureLabel = null;
        gestureIcon = null;
        onGesture = null;
      }

      return Column(
        children: [
          Expanded(
            child: switch (state.panel) {
              OcptOnSetPanel.day => OcptOnSetDaySheet(
                days: state.days,
                selectedDayId: state.selectedDayId,
                role: state.role,
                textSize: state.textSize,
                onDaySelected: (dayId) => modeBloc.add(OcptOnSetDaySelectedEvent(dayId: dayId)),
                onRoleSelected: (role) => modeBloc.add(OcptOnSetRoleSelectedEvent(role: role)),
                onTextSizeSelected: (size) =>
                    modeBloc.add(OcptOnSetTextSizeSelectedEvent(textSize: size)),
                isTrackingCards: state.tracksMediaOffload,
                onCardTrackingRequested: () => modeBloc.add(
                  const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.cardTracking),
                ),
                onClosed: () => modeBloc.add(const OcptOnSetPanelClosedEvent()),
              ),
              OcptOnSetPanel.nextUp => OcptOnSetNextUpSheet(
                lines: state.lines,
                liveShotId: liveShot?.id,
                onShotSelected: (shotId) =>
                    modeBloc.add(OcptOnSetShotConsultedEvent(shotId: shotId)),
                onNewShotRequested:
                    isReadOnly || ocptOnSetDaySequences(state.shotLists, state.lines).isEmpty
                    ? null
                    : () => context.read<OcptOnSetNewShotBloc>().add(
                        const OcptOnSetNewShotRequestedEvent(),
                      ),
                onClosed: () => modeBloc.add(const OcptOnSetPanelClosedEvent()),
              ),
              OcptOnSetPanel.takes => OcptOnSetTakesSheet(
                isOpenedOnSounds: state.isTakesOnSounds,
                shotCode: state.shownShot == null ? '' : ocptShotCodeLabelOf(tr, state.shownShot!),
                takes: state.shownShot == null ? const [] : state.takesOf(state.shownShot!.id),
                tagTextsByTakeId: {
                  for (final take
                      in state.shownShot == null
                          ? const <OcptTake>[]
                          : state.takesOf(state.shownShot!.id))
                    take.id: ocptOnSetTagsJoined(tr, state, take),
                },
                sequenceRows: _sequenceRows(tr, state, modeBloc),
                soundOnlyRows: [
                  for (final take in state.soundOnlyTakesOfDay)
                    (
                      title: tr.onSetSoundOnlyTitleWithKind(
                        tr.onSetSoundOnlyTitle(take.takeNumber),
                        take.soundOnlyKind == null
                            ? ''
                            : ocptSoundOnlyKindLabel(tr, take.soundOnlyKind!),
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
                onNewSoundOnlyRequested: isReadOnly
                    ? null
                    : () => context.read<OcptOnSetSoundOnlyBloc>().add(
                        const OcptOnSetSoundOnlyKindsRequestedEvent(),
                      ),
                onTakeSelected: (takeNumber) {
                  takesBloc.add(OcptOnSetTakeReviewedEvent(takeNumber: takeNumber));
                  modeBloc.add(const OcptOnSetPanelClosedEvent());
                },
                onLegendRequested: () =>
                    modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.legend)),
                onAllShotsRequested: () =>
                    context.read<OcptOnSetAllShotsBloc>().add(const OcptOnSetAllShotsOpenedEvent()),
                onClosed: () => modeBloc.add(const OcptOnSetPanelClosedEvent()),
              ),
              OcptOnSetPanel.legend => OcptOnSetLegendSheet(
                onClosed: () => modeBloc.add(const OcptOnSetPanelClosedEvent()),
              ),
              OcptOnSetPanel.devices => OcptOnSetDevicesPanel(state: state),
              OcptOnSetPanel.soundOnlyKinds ||
              OcptOnSetPanel.soundOnly => OcptOnSetSoundOnlyPanel(state: state),
              OcptOnSetPanel.notes => OcptOnSetNotesPanel(state: state),
              OcptOnSetPanel.newShot => OcptOnSetNewShotPanel(state: state),
              OcptOnSetPanel.shotSheet => OcptOnSetShotSheetPanel(state: state),
              OcptOnSetPanel.text => Stack(
                children: [
                  Positioned.fill(
                    child: _OcptOnSetShotArea(
                      state: state,
                      takesState: takesState,
                      shot: state.shownShot,
                      liveShot: liveShot,
                      isReadOnly: isReadOnly,
                    ),
                  ),
                  OcptOnSetTextPanel(state: state),
                ],
              ),
              OcptOnSetPanel.continuity => OcptOnSetContinuityPanel(state: state),
              OcptOnSetPanel.note => OcptOnSetNotePanel(state: state),
              OcptOnSetPanel.photoSource => OcptOnSetPhotoSourceSheet(
                onSourceSelected: (source) => context.read<OcptOnSetPhotosBloc>().add(
                  OcptOnSetPhotoSourceChosenEvent(source: source),
                ),
                onClosed: () => context.read<OcptOnSetPhotosBloc>().add(
                  const OcptOnSetPhotoSourceClosedEvent(),
                ),
              ),
              OcptOnSetPanel.photo => OcptOnSetPhotoPanel(state: state),
              OcptOnSetPanel.photoViewer => OcptOnSetPhotoViewerPanel(state: state),
              OcptOnSetPanel.allShots => OcptOnSetAllShotsPanel(state: state),
              OcptOnSetPanel.floorPlan => OcptOnSetFloorPlanPanel(state: state),
              OcptOnSetPanel.storyboard => OcptOnSetStoryboardPanel(state: state),
              OcptOnSetPanel.cardTracking => OcptOnSetCardTrackingPanel(state: state),
              OcptOnSetPanel.cards => OcptOnSetCardsPanel(state: state),
              OcptOnSetPanel.none => _OcptOnSetShotArea(
                state: state,
                takesState: takesState,
                shot: state.shownShot,
                liveShot: liveShot,
                isReadOnly: isReadOnly,
              ),
            },
          ),
          OcptOnSetBottomBar(
            gestureLabel: gestureLabel,
            gestureIcon: gestureIcon,
            onGestureRequested: onGesture,
            isTakesOpen: state.panel == OcptOnSetPanel.takes,
            onTakesRequested: () =>
                modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.takes)),
            isTextOpen: state.panel == OcptOnSetPanel.text,
            onTextRequested: () =>
                modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.text)),
            isContinuityOpen:
                state.panel == OcptOnSetPanel.continuity || state.panel == OcptOnSetPanel.note,
            onContinuityRequested: () {
              final isOpen =
                  state.panel == OcptOnSetPanel.continuity || state.panel == OcptOnSetPanel.note;
              context.read<OcptOnSetNotesBloc>().add(
                isOpen ? const OcptOnSetNotesClosedEvent() : const OcptOnSetNotesOpenedEvent(),
              );
            },
            isNextUpOpen: state.panel == OcptOnSetPanel.nextUp,
            onNextUpRequested: () =>
                modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.nextUp)),
          ),
        ],
      );
    },
  );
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

/// Tell whether [role] prepares what follows (production, costume, hair and make-up, set and
/// props) rather than following the take.
bool _isPreparationRole(OcptOnSetRole role) => switch (role) {
  OcptOnSetRole.production || OcptOnSetRole.hairMakeUpCostume || OcptOnSetRole.setAndProps => true,
  OcptOnSetRole.scriptSupervisor ||
  OcptOnSetRole.cinematographer ||
  OcptOnSetRole.director ||
  OcptOnSetRole.sound => false,
};

/// The body of a role that prepares what follows, which needs no shot.
class _OcptOnSetPreparationBody extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const _OcptOnSetPreparationBody({required this.state});

  /// Build the body of the role of the state.
  @override
  Widget build(BuildContext context) => switch (state.role) {
    OcptOnSetRole.hairMakeUpCostume => OcptOnSetHairMakeUpBody(state: state),
    OcptOnSetRole.setAndProps => OcptOnSetSetPropsBody(state: state),
    _ => OcptOnSetProductionBody(state: state),
  };
}

/// The shot area: the live band while another shot is viewed, the banner and the body.
class _OcptOnSetShotArea extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// The state of the takes view.
  final OcptOnSetTakesState takesState;

  /// The shot shown, or null while there is none.
  final OcptShot? shot;

  /// The shot being shot, or null while there is none.
  final OcptShot? liveShot;

  /// Whether what writes is withheld.
  final bool isReadOnly;

  /// Class constructor
  const _OcptOnSetShotArea({
    required this.state,
    required this.takesState,
    required this.shot,
    required this.liveShot,
    required this.isReadOnly,
  });

  /// Build the area.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final modeBloc = context.read<OcptOnSetBloc>();
    final shotBloc = context.read<OcptOnSetShotBloc>();
    final takesBloc = context.read<OcptOnSetTakesBloc>();
    final current = shot;
    final hasAlert =
        state.mediaCardAlert != null &&
        (state.role == OcptOnSetRole.scriptSupervisor || state.role == OcptOnSetRole.director);

    if (current == null) {
      // What the trades prepare starts from the first sequence of the day: it needs no shot.
      if (_isPreparationRole(state.role)) {
        return _OcptOnSetPreparationBody(state: state);
      }

      final noShot = Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Text(
                tr.onSetNoCurrentShot,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge,
              ),
              Text(
                tr.onSetNoCurrentShotHint,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );

      return hasAlert
          ? Column(
              children: [
                OcptOnSetCardAlertRow(state: state),
                Expanded(child: noShot),
              ],
            )
          : noShot;
    }

    final takes = state.takesOf(current.id);
    final reviewedNumber = takesState.reviewedTakeNumber;
    final index = takes.isEmpty
        ? -1
        : (reviewedNumber == null
              ? takes.length - 1
              : takes.indexWhere((take) => take.takeNumber == reviewedNumber));
    final take = index < 0 ? (takes.isEmpty ? null : takes.last) : takes[index];
    final soundBloc = context.read<OcptOnSetSoundOnlyBloc>();
    final soundKind = current.soundOnlyKind;
    final position = take == null ? -1 : takes.indexOf(take);
    final previous = position > 0 ? takes[position - 1] : null;
    final following = position >= 0 && position < takes.length - 1 ? takes[position + 1] : null;

    final onValidate = isReadOnly
        ? null
        : () => shotBloc.add(OcptOnSetShotValidatedEvent(shotId: current.id));
    final onUndo = isReadOnly
        ? null
        : () => shotBloc.add(OcptOnSetShotValidationUndoneEvent(shotId: current.id));
    final onRedo = isReadOnly
        ? null
        : () => shotBloc.add(OcptOnSetShotRedoRequestedEvent(shotId: current.id));
    final onMakeCurrent = isReadOnly
        ? null
        : () => shotBloc.add(OcptOnSetShotDesignatedEvent(shotId: current.id));
    final onCircled = isReadOnly || take == null
        ? null
        : () => takesBloc.add(OcptOnSetTakeCircledToggledEvent(takeId: take.id));
    void onLegend() => modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.legend));
    final onNext = following == null
        ? null
        : () => takesBloc.add(OcptOnSetTakeReviewedEvent(takeNumber: following.takeNumber));

    return Column(
      children: [
        if (state.isConsulting)
          OcptOnSetLiveBand(
            liveShot: liveShot,
            onRestored: () => modeBloc.add(const OcptOnSetLiveRestoredEvent()),
          ),
        OcptOnSetShotBanner(
          shot: current,
          isConsulted: state.isConsulting,
          onTap: () => context.read<OcptOnSetShotSheetBloc>().add(
            OcptOnSetShotSheetOpenedEvent(shotId: current.id),
          ),
        ),
        if (hasAlert) OcptOnSetCardAlertRow(state: state),
        OcptOnSetDuplicateAlert(state: state),
        BlocBuilder<OcptOnSetSoundOnlyBloc, OcptOnSetSoundOnlyState>(
          builder: (context, soundState) {
            if (hasAlert) {
              return const SizedBox.shrink();
            }

            final running = state.soundOnlyTakesOfDay.where(
              (candidate) =>
                  candidate.durationMs == null &&
                  soundState.startedAtByTakeId.containsKey(candidate.id),
            );
            final runningTake = running.isEmpty ? null : running.last;
            if (runningTake == null) {
              return const SizedBox.shrink();
            }

            return SizedBox(
              height: OcptOnSetMetrics.of(context).medium,
              child: ListTile(
                leading: const Icon(Icons.mic_none),
                title: Text(
                  tr.onSetSoundOnlyRunning(
                    ocptOnSetSoundOnlyListTitle(tr, state, runningTake),
                    runningTake.soundOnlyKind == null
                        ? ''
                        : ocptSoundOnlyKindLabel(tr, runningTake.soundOnlyKind!),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => soundBloc.add(OcptOnSetSoundOnlyOpenedEvent(takeId: runningTake.id)),
              ),
            );
          },
        ),
        Expanded(
          child: switch (state.role) {
            OcptOnSetRole.scriptSupervisor => OcptOnSetBody(
              shot: current,
              isConsulted: state.isConsulting,
              take: take,
              previousTakeNumber: previous?.takeNumber,
              nextTakeNumber: following?.takeNumber,
              timerStartedAt: take == null ? null : takesState.startedAtByTakeId[take.id],
              hasCircledTake: takes.any((candidate) => candidate.isCircled),
              devicesLine: take == null ? null : OcptOnSetTakeDevicesLine(state: state, take: take),
              notes: take == null ? null : OcptOnSetTakeNotes(state: state, take: take),
              soundOnlyTitle: !current.isSoundOnly || take == null
                  ? null
                  : tr.onSetSoundOnlyTakeTitle(
                      tr.onSetSoundOnlyTitle(take.takeNumber),
                      take.takeNumber,
                    ),
              soundOnlySubtitle: !current.isSoundOnly || soundKind == null
                  ? null
                  : tr.onSetSoundOnlyNoImage(ocptSoundOnlyKindLabel(tr, soundKind)),
              hasVerdict: !current.isSoundOnly || ocptSoundOnlyHasVerdict(soundKind),
              attachments: !current.isSoundOnly || take == null
                  ? null
                  : OcptOnSetAttachments(
                      chips: [
                        for (final label in ocptOnSetSoundOnlyAttachmentTexts(tr, state, take))
                          (label: label, onRemoved: null),
                      ],
                      onAttachRequested: null,
                    ),
              onPreviousRequested: previous == null
                  ? null
                  : () =>
                        takesBloc.add(OcptOnSetTakeReviewedEvent(takeNumber: previous.takeNumber)),
              onNextRequested: onNext,
              // Starting a take timed already shoots the next take of the shot being shot, which a
              // shot only looked at cannot do.
              onTimerStartRequested:
                  isReadOnly || take == null || (state.isConsulting && take.durationMs != null)
                  ? null
                  : () => takesBloc.add(OcptOnSetTakeTimerStartedEvent(takeId: take.id)),
              onTimerStopRequested: isReadOnly || take == null
                  ? null
                  : () => takesBloc.add(OcptOnSetTakeTimerStoppedEvent(takeId: take.id)),
              onVerdictSelected: isReadOnly || take == null
                  ? null
                  : (verdict) => takesBloc.add(
                      OcptOnSetTakeVerdictSelectedEvent(takeId: take.id, verdict: verdict),
                    ),
              onCircledToggled: onCircled,
              onLegendRequested: onLegend,
              onSkipRequested: isReadOnly || state.isConsulting
                  ? null
                  : () => _requestSkip(context, takes, takesBloc),
              onDeleteRequested: isReadOnly || take == null
                  ? null
                  : () => _requestDeletion(context, take, takesBloc),
              onValidateRequested: onValidate,
              onUndoRequested: onUndo,
              onRedoRequested: onRedo,
              onMakeCurrentRequested: onMakeCurrent,
            ),
            OcptOnSetRole.cinematographer => OcptOnSetCinematographerBody(
              state: state,
              shot: current,
              take: take,
              nextTakeNumber: following?.takeNumber,
              onNextRequested: onNext,
            ),
            OcptOnSetRole.director => OcptOnSetDirectorBody(
              state: state,
              shot: current,
              isConsulted: state.isConsulting,
              take: take,
              nextTakeNumber: following?.takeNumber,
              timerStartedAt: take == null ? null : takesState.startedAtByTakeId[take.id],
              onNextRequested: onNext,
              onCircledToggled: onCircled,
              onLegendRequested: onLegend,
              onValidateRequested: onValidate,
              onUndoRequested: onUndo,
              onRedoRequested: onRedo,
              onMakeCurrentRequested: onMakeCurrent,
              onNewShotRequested:
                  isReadOnly || ocptOnSetDaySequences(state.shotLists, state.lines).isEmpty
                  ? null
                  : () => context.read<OcptOnSetNewShotBloc>().add(
                      const OcptOnSetNewShotRequestedEvent(),
                    ),
            ),
            OcptOnSetRole.sound => OcptOnSetSoundBody(
              state: state,
              shot: current,
              take: take,
              nextTakeNumber: following?.takeNumber,
              onNextRequested: onNext,
            ),
            OcptOnSetRole.production ||
            OcptOnSetRole.hairMakeUpCostume ||
            OcptOnSetRole.setAndProps => _OcptOnSetPreparationBody(state: state),
          },
        ),
      ],
    );
  }

  /// Ask which number the next take carries, then tell the takes bloc.
  Future<void> _requestSkip(
    BuildContext context,
    List<OcptTake> takes,
    OcptOnSetTakesBloc takesBloc,
  ) async {
    final nextNumber = ocptNextTakeNumber(liveNumbers: [for (final take in takes) take.takeNumber]);
    final number = await OcptOnSetSkipTakeDialog.show(context, nextNumber: nextNumber);
    if (number == null) {
      return;
    }

    takesBloc.add(OcptOnSetTakeSkipRequestedEvent(takeNumber: number));
  }

  /// Ask `OcptConfirmDialog` whether [take] really is to be deleted, then tell the takes bloc.
  Future<void> _requestDeletion(
    BuildContext context,
    OcptTake take,
    OcptOnSetTakesBloc takesBloc,
  ) async {
    final tr = Tr.of(context);
    final confirmed = await OcptConfirmDialog.show(
      context,
      title: tr.onSetDeleteTakeTitle(take.takeNumber),
      message: tr.onSetDeleteTakeMessage,
      cancelLabel: tr.onSetCancelAction,
      confirmLabel: tr.onSetDeleteTakeAction,
    );
    if (confirmed != true) {
      return;
    }

    takesBloc.add(OcptOnSetTakeDeletedEvent(takeId: take.id));
  }
}
