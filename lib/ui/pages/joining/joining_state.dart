// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_relay_invite.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/join_failure.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/join_step.dart';

/// The state of `OcptJoiningBloc`.
///
/// The page has nothing of its own to load on entry — unlike `OcptSharingState`, there is no
/// project open yet to read a pairing off — so this state carries only what a join in progress
/// needs: whether one is running and which phase it is in, whether it just succeeded and is
/// waiting for the user to explicitly enter the project, and whether the last one failed.
class OcptJoiningState extends BlocStateForMixin<OcptJoiningState> {
  /// Whether a join is currently in flight — the blocking modal's own busy state.
  final bool isJoining;

  /// Whether the last join attempt failed — cleared the moment a new one starts.
  ///
  /// A bare flag rather than the raised exception's own message: this bloc has no `Tr` to word
  /// one with (`docs/architecture/foundations.md`), so the page reads this and shows its own
  /// generic, localized wording — exactly `OcptSharingState.pairingFailed`'s own reasoning.
  final bool joinFailed;

  /// The phase [isJoining] is currently in — null before a join starts and once it ends, whether
  /// by success, failure or cancellation.
  final OcptJoinStep? joinStep;

  /// Whether the last join succeeded and the freshly joined project already sits on disk, open and
  /// ready: the page shows a success state and waits for the user's explicit "Ouvrir" rather than
  /// navigating to the workspace on its own (`OcptJoiningOpenRequestedEvent`).
  final bool joinSucceeded;

  /// Whether the user cancelled the join in flight, set by `OcptJoiningCancelledEvent`'s handler
  /// and checked by the join after every `await` along its path, to bail out — without navigating
  /// and without reporting success — the moment the user asks to cancel. Cleared the moment a new
  /// join starts.
  ///
  /// This is a best-effort UI abandon only: `dart:io` gives no way to actually cancel an in-flight
  /// snapshot fetch or materialisation already under way, so a cancelled join may still finish
  /// writing a `.ocpt` to disk after this flag is set — that file is simply never opened or shown,
  /// which is an acceptable cost for how rarely a cancel lands mid-write.
  final bool isCancelled;

  /// Whether no name is stored for this device yet, which the page asks for before it joins.
  final bool isDeviceNameMissing;

  /// Whether the system's secure storage can keep the joined project's token: when false, the page
  /// shows a card saying joining cannot work on this device instead of its forms.
  final bool isSecureStorageAvailable;

  /// Whether the download failed for lack of a network and is about to be tried again: the busy
  /// overlay then says so under the downloading step. Only ever true while [joinStep] is the
  /// downloading one.
  final bool isRetrying;

  /// Why the last join attempt failed, shown by the overlay until it is closed or tried again, or
  /// null when none did — and for a pasted or scanned text that is not an invite at all, which
  /// sets [joinFailed] only and is told with a short notice instead.
  final OcptJoinFailure? joinFailure;

  /// The invite the join in flight, or the one that just failed, was started from, kept for
  /// "Try again" to run it again; null when no join was started.
  final OcptRelayInvite? invite;

  /// The project file already on this device that the project being joined is a copy of, set when
  /// the join stopped to ask whether to open it or to replace it; null otherwise.
  final String? existingProjectPath;

  /// Class constructor
  const OcptJoiningState({
    required this.isJoining,
    required this.joinFailed,
    required this.joinStep,
    required this.joinSucceeded,
    required this.isCancelled,
    this.isDeviceNameMissing = false,
    this.isSecureStorageAvailable = true,
    this.isRetrying = false,
    this.joinFailure,
    this.invite,
    this.existingProjectPath,
  });

  /// The initial state, shown before the user has submitted anything.
  const OcptJoiningState.init()
    : isJoining = false,
      joinFailed = false,
      joinStep = null,
      joinSucceeded = false,
      isCancelled = false,
      isDeviceNameMissing = false,
      isSecureStorageAvailable = true,
      isRetrying = false,
      joinFailure = null,
      invite = null,
      existingProjectPath = null;

  /// {@macro act_flutter_utility.BlocStateForMixin.copyWith}
  ///
  /// [joinStep] legitimately goes back to null once a join ends, so it has its own
  /// `forceJoinStepValue` flag rather than a bare nullable parameter, which could never tell "leave
  /// it alone" apart from "clear it" — exactly `OcptHostingState.forcePresenceRosterValue`'s own
  /// reasoning.
  @override
  OcptJoiningState copyWith({
    bool? isJoining,
    bool? joinFailed,
    OcptJoinStep? joinStep,
    bool forceJoinStepValue = false,
    bool? joinSucceeded,
    bool? isCancelled,
    bool? isDeviceNameMissing,
    bool? isSecureStorageAvailable,
    bool? isRetrying,
    OcptJoinFailure? joinFailure,
    bool forceJoinFailureValue = false,
    OcptRelayInvite? invite,
    bool forceInviteValue = false,
    String? existingProjectPath,
    bool forceExistingProjectPathValue = false,
  }) => OcptJoiningState(
    isJoining: isJoining ?? this.isJoining,
    joinFailed: joinFailed ?? this.joinFailed,
    joinStep: joinStep ?? (forceJoinStepValue ? null : this.joinStep),
    joinSucceeded: joinSucceeded ?? this.joinSucceeded,
    isCancelled: isCancelled ?? this.isCancelled,
    isDeviceNameMissing: isDeviceNameMissing ?? this.isDeviceNameMissing,
    isSecureStorageAvailable: isSecureStorageAvailable ?? this.isSecureStorageAvailable,
    isRetrying: isRetrying ?? this.isRetrying,
    joinFailure: joinFailure ?? (forceJoinFailureValue ? null : this.joinFailure),
    invite: invite ?? (forceInviteValue ? null : this.invite),
    existingProjectPath:
        existingProjectPath ?? (forceExistingProjectPathValue ? null : this.existingProjectPath),
  );

  /// Copy this state knowing whether the secure storage can keep a project's token.
  OcptJoiningState copyWithSecureStorage({required bool isAvailable}) =>
      copyWith(isSecureStorageAvailable: isAvailable);

  /// Copy this state knowing whether no name is stored for this device yet.
  OcptJoiningState copyWithDeviceNameMissing({required bool isMissing}) =>
      copyWith(isDeviceNameMissing: isMissing);

  /// Copy this state with the scanned code flagged as not being a valid invite.
  OcptJoiningState copyWithInviteRejected() => copyWith(joinFailed: true);

  /// Copy this state with a join of [invite] started, at its first step.
  OcptJoiningState copyWithJoinStarted(OcptRelayInvite invite) => copyWith(
    isJoining: true,
    joinFailed: false,
    joinSucceeded: false,
    isCancelled: false,
    joinStep: OcptJoinStep.connecting,
    invite: invite,
    forceJoinFailureValue: true,
    forceExistingProjectPathValue: true,
  );

  /// Copy this state back to idle: no join under way and no step shown.
  OcptJoiningState copyToIdle() =>
      copyWith(isJoining: false, forceJoinStepValue: true, isRetrying: false);

  /// Copy this state back to idle with the join in flight marked as cancelled by the user.
  OcptJoiningState copyToCancelled() =>
      copyWith(isJoining: false, forceJoinStepValue: true, isCancelled: true, isRetrying: false);

  /// Copy this state with the join at its downloading step.
  OcptJoiningState copyWithDownloading() =>
      copyWith(joinStep: OcptJoinStep.downloading, isRetrying: false);

  /// Copy this state with the download waiting to be tried again.
  OcptJoiningState copyWithRetrying() =>
      copyWith(joinStep: OcptJoinStep.downloading, isRetrying: true);

  /// Copy this state with the join at its opening step.
  OcptJoiningState copyWithOpening() => copyWith(joinStep: OcptJoinStep.opening);

  /// Copy this state with the join ended on a failure, for the reason [failure].
  OcptJoiningState copyWithJoinFailed(OcptJoinFailure failure) => copyWith(
    isJoining: false,
    joinFailed: true,
    forceJoinStepValue: true,
    isRetrying: false,
    joinFailure: failure,
  );

  /// Copy this state with the join ended on a success.
  OcptJoiningState copyWithJoinSucceeded() =>
      copyWith(isJoining: false, joinSucceeded: true, forceJoinStepValue: true);

  /// Copy this state with the join stopped because the project is already on this device, in the
  /// project file [existingProjectPath].
  OcptJoiningState copyWithAlreadyHere(String existingProjectPath) => copyWith(
    isJoining: false,
    forceJoinStepValue: true,
    isRetrying: false,
    existingProjectPath: existingProjectPath,
  );

  /// Copy this state with the join of the project already here started again, from its opening
  /// step: what the overlay asked about is answered.
  OcptJoiningState copyWithExistingProjectOpening() => copyWith(
    isJoining: true,
    joinStep: OcptJoinStep.opening,
    forceExistingProjectPathValue: true,
    isCancelled: false,
  );

  /// Copy this state with the failure flag dismissed, once the page has had its say about it.
  OcptJoiningState copyWithFailureDismissed() => copyWith(joinFailed: false);

  /// Copy this state with the failure, or the question about a project already here, closed: the
  /// overlay goes, and so does the invite kept to try again.
  OcptJoiningState copyWithFailureClosed() => copyWith(
    joinFailed: false,
    forceJoinFailureValue: true,
    forceInviteValue: true,
    forceExistingProjectPathValue: true,
  );

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    isJoining,
    joinFailed,
    joinStep,
    joinSucceeded,
    isCancelled,
    isDeviceNameMissing,
    isSecureStorageAvailable,
    isRetrying,
    joinFailure,
    invite,
    existingProjectPath,
  ];
}
