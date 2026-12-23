// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_attach_step.dart';

/// The state of `OcptOnSetSoundOnlyBloc`: the sound-only take whose sheet is open, the short sheet
/// of its attachments, the labels typed and not yet written, and the takes being timed.
class OcptOnSetSoundOnlyState extends BlocStateForMixin<OcptOnSetSoundOnlyState> {
  /// The id of the take whose sheet is open, or null.
  final String? openedTakeId;

  /// The short sheet shown over the body of the take.
  final OcptOnSetAttachStep attachStep;

  /// The sequences ticked in the list being edited.
  final Set<String> draftSceneIds;

  /// The shot picked in the list, whose takes are offered, or null.
  final String? pickedShotId;

  /// The labels typed and not yet written, by take id.
  final Map<String, String> pendingLabels;

  /// The instant each take being timed started at, by the take's id.
  final Map<String, DateTime> startedAtByTakeId;

  /// How long each take just stopped ran, in milliseconds, by the take's id, until the stored take
  /// carries it.
  final Map<String, int> stoppedDurationMsByTakeId;

  /// Whether a write failed and the view has not told the person yet.
  final bool hasWriteError;

  /// Class constructor
  const OcptOnSetSoundOnlyState({
    required this.openedTakeId,
    required this.attachStep,
    required this.draftSceneIds,
    required this.pickedShotId,
    required this.pendingLabels,
    required this.startedAtByTakeId,
    required this.stoppedDurationMsByTakeId,
    required this.hasWriteError,
  });

  /// Build the state of a bloc with no sheet open, the takes already being timed given.
  const OcptOnSetSoundOnlyState.init({required this.startedAtByTakeId})
    : openedTakeId = null,
      attachStep = OcptOnSetAttachStep.none,
      draftSceneIds = const {},
      pickedShotId = null,
      pendingLabels = const {},
      stoppedDurationMsByTakeId = const {},
      hasWriteError = false;

  /// Copy this state, replacing the given fields. A nullable field is cleared by its `force…Value`
  /// flag, since null alone means "keep".
  @override
  OcptOnSetSoundOnlyState copyWith({
    String? openedTakeId,
    bool forceOpenedTakeIdValue = false,
    OcptOnSetAttachStep? attachStep,
    Set<String>? draftSceneIds,
    String? pickedShotId,
    bool forcePickedShotIdValue = false,
    Map<String, String>? pendingLabels,
    Map<String, DateTime>? startedAtByTakeId,
    Map<String, int>? stoppedDurationMsByTakeId,
    bool? hasWriteError,
  }) => OcptOnSetSoundOnlyState(
    openedTakeId: forceOpenedTakeIdValue ? openedTakeId : (openedTakeId ?? this.openedTakeId),
    attachStep: attachStep ?? this.attachStep,
    draftSceneIds: draftSceneIds ?? this.draftSceneIds,
    pickedShotId: forcePickedShotIdValue ? pickedShotId : (pickedShotId ?? this.pickedShotId),
    pendingLabels: pendingLabels ?? this.pendingLabels,
    startedAtByTakeId: startedAtByTakeId ?? this.startedAtByTakeId,
    stoppedDurationMsByTakeId: stoppedDurationMsByTakeId ?? this.stoppedDurationMsByTakeId,
    hasWriteError: hasWriteError ?? this.hasWriteError,
  );

  /// Copy this state with the sheet of [takeId] open, on its body.
  OcptOnSetSoundOnlyState copyWithOpened({required String? takeId}) => copyWith(
    openedTakeId: takeId,
    forceOpenedTakeIdValue: true,
    attachStep: OcptOnSetAttachStep.none,
    draftSceneIds: const {},
    forcePickedShotIdValue: true,
  );

  /// Copy this state showing [step], with [draftSceneIds] ticked.
  OcptOnSetSoundOnlyState copyWithStep({
    required OcptOnSetAttachStep step,
    Set<String>? draftSceneIds,
    String? pickedShotId,
  }) => copyWith(
    attachStep: step,
    draftSceneIds: draftSceneIds ?? this.draftSceneIds,
    pickedShotId: pickedShotId ?? this.pickedShotId,
    forcePickedShotIdValue: step == OcptOnSetAttachStep.shot || step == OcptOnSetAttachStep.menu,
  );

  /// Copy this state with [draftSceneIds] ticked in the list of sequences.
  OcptOnSetSoundOnlyState copyWithDraft({required Set<String> draftSceneIds}) =>
      copyWith(draftSceneIds: draftSceneIds);

  /// Copy this state with the labels typed and not yet written.
  OcptOnSetSoundOnlyState copyWithLabels({required Map<String, String> pendingLabels}) =>
      copyWith(pendingLabels: pendingLabels);

  /// Copy this state with the takes being timed.
  OcptOnSetSoundOnlyState copyWithTimers({required Map<String, DateTime> startedAtByTakeId}) =>
      copyWith(startedAtByTakeId: startedAtByTakeId);

  /// Copy this state with the durations of the takes just stopped.
  OcptOnSetSoundOnlyState copyWithStopped({required Map<String, int> stoppedDurationMsByTakeId}) =>
      copyWith(stoppedDurationMsByTakeId: stoppedDurationMsByTakeId);

  /// Get [take] as it ran: with the duration just measured while the stored one is not written
  /// yet, else untouched.
  OcptTake takeAsStopped(OcptTake take) {
    final stopped = stoppedDurationMsByTakeId[take.id];

    return stopped == null || take.durationMs != null
        ? take
        : take.copyWithDuration(durationMs: stopped);
  }

  /// Copy this state as one whose write failed.
  OcptOnSetSoundOnlyState copyToWriteFailed() => copyWith(hasWriteError: true);

  /// Copy this state with the write error told.
  OcptOnSetSoundOnlyState copyWithWriteErrorDismissed() => copyWith(hasWriteError: false);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    openedTakeId,
    attachStep,
    draftSceneIds,
    pickedShotId,
    pendingLabels,
    startedAtByTakeId,
    stoppedDurationMsByTakeId,
    hasWriteError,
  ];
}
