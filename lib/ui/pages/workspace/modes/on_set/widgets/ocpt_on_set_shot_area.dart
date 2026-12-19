// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_new_shot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sound_only_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_number.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_all_shots_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_all_shots_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_event.dart';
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
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_attachments.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_cards_rows.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_cinematographer_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_director_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_duplicate_alert.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_hair_makeup_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_live_band.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_no_current_shot.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_production_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_set_props_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_skip_take_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sound_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sound_only_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_devices_line.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_notes.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_takes_panel.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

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

  /// Whether the body offers its two segments, which the wide layout does not: its right column
  /// holds the continuity, so the body only ever shows what to prepare.
  final bool hasSegments;

  /// Class constructor
  const _OcptOnSetPreparationBody({required this.state, required this.hasSegments});

  /// Build the body of the role of the state.
  @override
  Widget build(BuildContext context) => switch (state.role) {
    OcptOnSetRole.hairMakeUpCostume => OcptOnSetHairMakeUpBody(
      state: state,
      hasSegments: hasSegments,
    ),
    OcptOnSetRole.setAndProps => OcptOnSetSetPropsBody(state: state, hasSegments: hasSegments),
    _ => OcptOnSetProductionBody(state: state),
  };
}

/// The head of the shot area: the banner, and the central gesture of the role to its right when
/// the area is wide enough for both, under it otherwise.
class _OcptOnSetHead extends StatelessWidget {
  /// The width under which the gesture goes under the banner, in logical pixels.
  static const double sideBySideFrom = 440;

  /// The banner of the shot.
  final Widget banner;

  /// The gesture, or null while the bottom bar holds it or there is none.
  final Widget? gesture;

  /// Whether the shot is only viewed, which changes the strip drawn behind both.
  final bool isConsulted;

  /// Class constructor
  const _OcptOnSetHead({
    super.key,
    required this.banner,
    required this.gesture,
    required this.isConsulted,
  });

  /// Build the banner alone, beside the gesture or over it.
  @override
  Widget build(BuildContext context) {
    final head = gesture;
    if (head == null) {
      return banner;
    }

    final strip = OcptOnSetShotBanner.stripOf(
      Theme.of(context).colorScheme,
      isConsulted: isConsulted,
    );

    return DecoratedBox(
      decoration: strip,
      child: LayoutBuilder(
        builder: (context, constraints) => constraints.maxWidth >= sideBySideFrom
            ? IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: banner),
                    head,
                  ],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  banner,
                  Align(alignment: Alignment.centerRight, child: head),
                ],
              ),
      ),
    );
  }
}

/// The shot area: the live band while another shot is viewed, the banner and the body.
///
/// In the [isWide] layout the banner shares its row with [headGesture], the central gesture of the
/// role that the bottom bar holds elsewhere, the body of the cinematographer is split in two
/// halves, a body of the preparing roles shows what to prepare alone, and the script supervisor and
/// the director have the log of the takes of the shot under their body.
class OcptOnSetShotArea extends StatelessWidget {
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

  /// Whether the area is the centre of the wide layout, which has no bottom bar.
  final bool isWide;

  /// The central gesture of the role, drawn at the head of the area, or null while there is none
  /// or the bottom bar holds it.
  final Widget? headGesture;

  /// The key of the head of the area, which holds the banner, so that a sheet drawn over the area
  /// can stop under it, or null for none.
  final GlobalKey? bannerKey;

  /// The width a drawer holds at the right of the area, which the body under the head leaves free,
  /// or 0 while none is open.
  final double bodyEndInset;

  /// Tell whether the log of the takes of the shot sits under the body: in the wide layout, for the
  /// roles that follow the takes.
  bool get _hasTakesLog =>
      isWide &&
      (state.role == OcptOnSetRole.scriptSupervisor || state.role == OcptOnSetRole.director);

  /// Class constructor
  const OcptOnSetShotArea({
    super.key,
    required this.state,
    required this.takesState,
    required this.shot,
    required this.liveShot,
    required this.isReadOnly,
    this.isWide = false,
    this.headGesture,
    this.bannerKey,
    this.bodyEndInset = 0,
  });

  /// Build the area.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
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
        return Padding(
          padding: EdgeInsets.only(right: bodyEndInset),
          child: _OcptOnSetPreparationBody(state: state, hasSegments: !isWide),
        );
      }

      final noShot = OcptOnSetNoCurrentShot(state: state, isWide: isWide);

      return Padding(
        padding: EdgeInsets.only(right: bodyEndInset),
        child: hasAlert
            ? Column(
                children: [
                  OcptOnSetCardAlertRow(state: state),
                  Expanded(child: noShot),
                ],
              )
            : noShot,
      );
    }

    final takes = state.takesOf(current.id);
    final reviewedNumber = takesState.reviewedTakeNumber;
    final index = takes.isEmpty
        ? -1
        : (reviewedNumber == null
              ? takes.length - 1
              : takes.indexWhere((take) => take.takeNumber == reviewedNumber));
    final savedTake = index < 0 ? (takes.isEmpty ? null : takes.last) : takes[index];
    // A shot with no take shows the first one ready, written by nothing until a gesture is made.
    final pendingTake = savedTake == null ? state.shownPendingTake?.take : null;
    final take = savedTake ?? pendingTake;
    final soundBloc = context.read<OcptOnSetSoundOnlyBloc>();
    final soundKind = current.soundOnlyKind;
    final position = savedTake == null ? -1 : takes.indexOf(savedTake);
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
        // With no current shot there is nothing to go back to: the band is absent.
        if (state.isConsulting && liveShot != null)
          OcptOnSetLiveBand(
            liveShot: liveShot,
            onRestored: () => modeBloc.add(const OcptOnSetLiveRestoredEvent()),
          ),
        _OcptOnSetHead(
          key: bannerKey,
          gesture: headGesture,
          isConsulted: state.isConsulting,
          banner: OcptOnSetShotBanner(
            hasOwnStrip: headGesture == null,
            shot: current,
            isConsulted: state.isConsulting,
            onTap: () => context.read<OcptOnSetShotSheetBloc>().add(
              OcptOnSetShotSheetOpenedEvent(shotId: current.id),
            ),
            onAllShotsRequested: () =>
                context.read<OcptOnSetAllShotsBloc>().add(const OcptOnSetAllShotsOpenedEvent()),
            // Only the script supervisor and the director decide where a shot stands.
            statusChoices:
                state.isConsulting ||
                    (state.role != OcptOnSetRole.scriptSupervisor &&
                        state.role != OcptOnSetRole.director)
                ? const []
                : switch (current.status) {
                    OcptShotStatus.shot => [
                      if (onUndo != null) (label: tr.onSetUndoValidation, onPressed: onUndo),
                      if (onRedo != null) (label: tr.onSetRedoShot, onPressed: onRedo),
                    ],
                    OcptShotStatus.retake => [
                      if (onValidate != null)
                        (
                          label: current.isSoundOnly
                              ? tr.onSetSoundOnlyValidate
                              : tr.onSetValidateShot,
                          onPressed: onValidate,
                        ),
                    ],
                    OcptShotStatus.toShoot => const [],
                  },
          ),
        ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: bodyEndInset),
            child: Column(
              children: [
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
                        onTap: () =>
                            soundBloc.add(OcptOnSetSoundOnlyOpenedEvent(takeId: runningTake.id)),
                      ),
                    );
                  },
                ),
                Expanded(
                  flex: _hasTakesLog ? 3 : 1,
                  child: switch (state.role) {
                    OcptOnSetRole.scriptSupervisor => OcptOnSetBody(
                      shot: current,
                      isConsulted: state.isConsulting,
                      take: take,
                      previousTakeNumber: previous?.takeNumber,
                      nextTakeNumber: following?.takeNumber,
                      timerStartedAt: take == null ? null : takesState.startedAtByTakeId[take.id],
                      // The hint asks for a circled take among saved ones: a shot with none has
                      // nothing to circle yet, whatever the ready take shown.
                      isCircleAsked: takes.isNotEmpty && !takes.any((take) => take.isCircled),
                      devicesLine: take == null
                          ? null
                          : OcptOnSetTakeDevicesLine(state: state, take: take),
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
                                for (final label in ocptOnSetSoundOnlyAttachmentTexts(
                                  tr,
                                  state,
                                  take,
                                ))
                                  (label: label, onRemoved: null),
                              ],
                              onAttachRequested: null,
                            ),
                      onPreviousRequested: previous == null
                          ? null
                          : () => takesBloc.add(
                              OcptOnSetTakeReviewedEvent(takeNumber: previous.takeNumber),
                            ),
                      onNextRequested: onNext,
                      // Starting a take timed already shoots the next take of the shot being shot,
                      // which a shot only looked at cannot do.
                      onTimerStartRequested:
                          isReadOnly ||
                              take == null ||
                              (state.isConsulting && take.durationMs != null)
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
                      onDeleteRequested: isReadOnly || savedTake == null
                          ? null
                          : () => _requestDeletion(context, savedTake, takesBloc),
                      onValidateRequested: onValidate,
                      onUndoRequested: onUndo,
                      onRedoRequested: onRedo,
                      onMakeCurrentRequested: onMakeCurrent,
                      hasNoLiveShot: liveShot == null,
                    ),
                    OcptOnSetRole.cinematographer => OcptOnSetCinematographerBody(
                      state: state,
                      shot: current,
                      take: take,
                      nextTakeNumber: following?.takeNumber,
                      onNextRequested: onNext,
                      isSplit: isWide,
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
                      hasNoLiveShot: liveShot == null,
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
                    OcptOnSetRole.setAndProps => _OcptOnSetPreparationBody(
                      state: state,
                      hasSegments: !isWide,
                    ),
                  },
                ),
                if (_hasTakesLog) ...[
                  const Divider(height: 1),
                  Expanded(
                    flex: 2,
                    child: OcptOnSetTakesPanel(state: state, isDocked: true, isShotOnly: true),
                  ),
                ],
              ],
            ),
          ),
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
