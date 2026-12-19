// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_number.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_sound_only_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_sound_only_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_state.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';

/// The one gesture that moves the shoot on, as its bar or its head shows it: the words, the icon
/// and what it does.
typedef OcptOnSetCentralGesture = ({String label, IconData? icon, VoidCallback onPressed});

/// Tell whether [role] decides where the shoot stands, and so designates the shot being shot.
bool ocptOnSetRoleDesignates(OcptOnSetRole role) =>
    role == OcptOnSetRole.scriptSupervisor || role == OcptOnSetRole.director;

/// Get the central gesture of the role for the state, or null while there is none: starting the
/// first take, then the next take for the script supervisor and the director, a photo for the
/// trades, a sound-only take for the sound, the next shot once the shot is validated, shooting the
/// first shot left (or the one looked at) while none is being shot, and back to the current shot
/// while another one is looked at. It is absent, never greyed, under a read-only preview.
OcptOnSetCentralGesture? ocptOnSetCentralGestureOf(
  BuildContext context,
  OcptOnSetState state,
  OcptOnSetTakesState takesState,
) {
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

  if (state.isConsulting) {
    if (liveShot == null) {
      // Nothing is being shot: looking at a shot offers to shoot it, and there is nothing to go
      // back to.
      final viewed = state.consultedShot;

      return viewed == null || isReadOnly || !ocptOnSetRoleDesignates(state.role)
          ? null
          : _shootGesture(tr, shotBloc, viewed);
    }

    return (
      label: tr.onSetBackToLive,
      icon: Icons.sensors,
      onPressed: () => modeBloc.add(const OcptOnSetLiveRestoredEvent()),
    );
  }

  if (isProgressOffered && !isReadOnly && ocptOnSetRoleDesignates(state.role)) {
    return (
      label: tr.onSetProgressGesture(state.validatedShotCount, state.dayShots.length),
      icon: Icons.skip_next,
      onPressed: () => shotBloc.add(OcptOnSetShotDesignatedEvent(shotId: next.id)),
    );
  }

  if (liveShot == null) {
    final toShoot = state.firstShotToShoot;

    return toShoot == null || isReadOnly || !ocptOnSetRoleDesignates(state.role)
        ? null
        : _shootGesture(tr, shotBloc, toShoot);
  }

  if (isReadOnly) {
    return null;
  }

  final pending = state.shownPendingTake;

  return switch (state.role) {
    OcptOnSetRole.scriptSupervisor || OcptOnSetRole.director when pending != null => (
      label: tr.onSetTimerStart,
      icon: Icons.timer_outlined,
      onPressed: () => takesBloc.add(OcptOnSetTakeTimerStartedEvent(takeId: pending.take.id)),
    ),
    OcptOnSetRole.scriptSupervisor || OcptOnSetRole.director => (
      label: liveShot.isSoundOnly ? tr.onSetSoundOnlyGesture : tr.onSetAddTake(nextTakeNumber),
      icon: Icons.add,
      onPressed: () => takesBloc.add(const OcptOnSetTakeAddedEvent()),
    ),
    OcptOnSetRole.cinematographer ||
    OcptOnSetRole.production ||
    OcptOnSetRole.hairMakeUpCostume ||
    OcptOnSetRole.setAndProps => (
      label: tr.onSetContinuityPhoto,
      icon: Icons.photo_camera_outlined,
      onPressed: () =>
          context.read<OcptOnSetPhotosBloc>().add(const OcptOnSetPhotoRequestedEvent()),
    ),
    OcptOnSetRole.sound => (
      label: tr.onSetSoundOnlyGesture,
      icon: Icons.mic_none,
      onPressed: liveShot.isSoundOnly
          ? () => takesBloc.add(const OcptOnSetTakeAddedEvent())
          : () => context.read<OcptOnSetSoundOnlyBloc>().add(
              const OcptOnSetSoundOnlyKindsRequestedEvent(),
            ),
    ),
  };
}

/// Get the gesture that makes [shot] the shot being shot.
OcptOnSetCentralGesture _shootGesture(Tr tr, OcptOnSetShotBloc shotBloc, OcptShot shot) => (
  label: tr.onSetShootGesture(ocptShotCodeLabelOf(tr, shot)),
  icon: Icons.videocam_outlined,
  onPressed: () => shotBloc.add(OcptOnSetShotDesignatedEvent(shotId: shot.id)),
);
