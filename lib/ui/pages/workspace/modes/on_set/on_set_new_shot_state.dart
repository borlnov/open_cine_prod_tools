// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_new_shot.dart';

/// The state of `OcptOnSetNewShotBloc`: the choices made on the sheet adding a shot, the shots this
/// device added and the ones other devices added that arrived since the mode opened.
class OcptOnSetNewShotState extends BlocStateForMixin<OcptOnSetNewShotState> {
  /// The id of the sequence picked instead of the proposed one, or null.
  final String? chosenSceneId;

  /// Whether "Take over the current shot" was ticked or unticked by hand, or null while it follows
  /// its default.
  final bool? isTakeOverChosen;

  /// Whether the list of the day's sequences is shown over the sheet.
  final bool isPickingSequence;

  /// The shots this device added, by id.
  final Map<String, OcptOnSetOwnCreation> ownCreations;

  /// The shots another device added that arrived since the mode opened, oldest first.
  final List<OcptOnSetArrival> arrivals;

  /// The ids of the shots of other devices already seen, arrived or there from the start.
  final Set<String> knownOtherShotIds;

  /// Whether the shots there from the start were read, so that what comes next is an arrival.
  final bool hasBaseline;

  /// The ids of the arrivals the person said to keep.
  final Set<String> dismissedShotIds;

  /// The name each device of the project goes by, by device id.
  final Map<String, String> deviceNames;

  /// The id of the shot just added that is to become the current shot, or null.
  final String? shotToDesignateId;

  /// The id of the shot just added, whose sheet opens so that it can be filled in, or null.
  final String? createdShotId;

  /// Whether a write failed and the view has not told the person yet.
  final bool hasWriteError;

  /// Class constructor
  const OcptOnSetNewShotState({
    required this.chosenSceneId,
    required this.isTakeOverChosen,
    required this.isPickingSequence,
    required this.ownCreations,
    required this.arrivals,
    required this.knownOtherShotIds,
    required this.hasBaseline,
    required this.dismissedShotIds,
    required this.deviceNames,
    required this.shotToDesignateId,
    required this.createdShotId,
    required this.hasWriteError,
  });

  /// Build the state of a bloc that has added nothing and seen nothing.
  const OcptOnSetNewShotState.init()
    : chosenSceneId = null,
      isTakeOverChosen = null,
      isPickingSequence = false,
      ownCreations = const {},
      arrivals = const [],
      knownOtherShotIds = const {},
      hasBaseline = false,
      dismissedShotIds = const {},
      deviceNames = const {},
      shotToDesignateId = null,
      createdShotId = null,
      hasWriteError = false;

  /// Copy this state, replacing the given fields. A nullable field is cleared by its `force…Value`
  /// flag, since null alone means "keep".
  @override
  OcptOnSetNewShotState copyWith({
    String? chosenSceneId,
    bool forceChosenSceneIdValue = false,
    bool? isTakeOverChosen,
    bool forceIsTakeOverChosenValue = false,
    bool? isPickingSequence,
    Map<String, OcptOnSetOwnCreation>? ownCreations,
    List<OcptOnSetArrival>? arrivals,
    Set<String>? knownOtherShotIds,
    bool? hasBaseline,
    Set<String>? dismissedShotIds,
    Map<String, String>? deviceNames,
    String? shotToDesignateId,
    bool forceShotToDesignateIdValue = false,
    String? createdShotId,
    bool forceCreatedShotIdValue = false,
    bool? hasWriteError,
  }) => OcptOnSetNewShotState(
    chosenSceneId: forceChosenSceneIdValue ? chosenSceneId : (chosenSceneId ?? this.chosenSceneId),
    isTakeOverChosen: forceIsTakeOverChosenValue
        ? isTakeOverChosen
        : (isTakeOverChosen ?? this.isTakeOverChosen),
    isPickingSequence: isPickingSequence ?? this.isPickingSequence,
    ownCreations: ownCreations ?? this.ownCreations,
    arrivals: arrivals ?? this.arrivals,
    knownOtherShotIds: knownOtherShotIds ?? this.knownOtherShotIds,
    hasBaseline: hasBaseline ?? this.hasBaseline,
    dismissedShotIds: dismissedShotIds ?? this.dismissedShotIds,
    deviceNames: deviceNames ?? this.deviceNames,
    shotToDesignateId: forceShotToDesignateIdValue
        ? shotToDesignateId
        : (shotToDesignateId ?? this.shotToDesignateId),
    createdShotId: forceCreatedShotIdValue ? createdShotId : (createdShotId ?? this.createdShotId),
    hasWriteError: hasWriteError ?? this.hasWriteError,
  );

  /// Copy this state with the sheet back to its proposals: the proposed sequence, the default of
  /// the take-over line, no list shown, and no shot waiting to become current or to be filled in.
  OcptOnSetNewShotState copyWithSheetReset() => copyWith(
    forceChosenSceneIdValue: true,
    forceIsTakeOverChosenValue: true,
    isPickingSequence: false,
    forceShotToDesignateIdValue: true,
    forceCreatedShotIdValue: true,
  );

  /// Copy this state adding to the sequence [sceneId], the take-over line back to its default.
  OcptOnSetNewShotState copyWithSequencePicked({required String sceneId}) =>
      copyWith(chosenSceneId: sceneId, forceIsTakeOverChosenValue: true, isPickingSequence: false);

  /// Copy this state with the list of sequences shown or hidden.
  OcptOnSetNewShotState copyWithSequencesShown({required bool isShown}) =>
      copyWith(isPickingSequence: isShown);

  /// Copy this state with the take-over line ticked or unticked by hand.
  OcptOnSetNewShotState copyWithTakeOverChosen({required bool isChosen}) =>
      copyWith(isTakeOverChosen: isChosen);

  /// Copy this state with the shots this device added, the shot just added [createdShotId], and
  /// the shot to make current, if any.
  OcptOnSetNewShotState copyWithCreated({
    required Map<String, OcptOnSetOwnCreation> ownCreations,
    required String createdShotId,
    required String? shotToDesignateId,
  }) => copyWith(
    ownCreations: ownCreations,
    createdShotId: createdShotId,
    shotToDesignateId: shotToDesignateId,
    forceShotToDesignateIdValue: true,
  );

  /// Copy this state with what a read of the origins found: the arrivals, the shots of other
  /// devices seen and the device names. Reading them once is the baseline.
  OcptOnSetNewShotState copyWithOrigins({
    required List<OcptOnSetArrival> arrivals,
    required Set<String> knownOtherShotIds,
    required Map<String, String> deviceNames,
  }) => copyWith(
    arrivals: arrivals,
    knownOtherShotIds: knownOtherShotIds,
    hasBaseline: true,
    deviceNames: deviceNames,
  );

  /// Copy this state no longer warning about the shot [shotId] of another device.
  OcptOnSetNewShotState copyWithDismissed({required String shotId}) =>
      copyWith(dismissedShotIds: {...dismissedShotIds, shotId});

  /// Copy this state once the shot [ownShotId] this device added is deleted in favour of
  /// [keptShotId].
  OcptOnSetNewShotState copyWithOwnDeleted({
    required String ownShotId,
    required String keptShotId,
  }) => copyWith(
    ownCreations: Map.of(ownCreations)..remove(ownShotId),
    dismissedShotIds: {...dismissedShotIds, keptShotId},
  );

  /// Copy this state as one whose write failed.
  OcptOnSetNewShotState copyToWriteFailed() => copyWith(hasWriteError: true);

  /// Copy this state with the write error told.
  OcptOnSetNewShotState copyWithWriteErrorDismissed() => copyWith(hasWriteError: false);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    chosenSceneId,
    isTakeOverChosen,
    isPickingSequence,
    ownCreations,
    arrivals,
    knownOtherShotIds,
    hasBaseline,
    dismissedShotIds,
    deviceNames,
    shotToDesignateId,
    createdShotId,
    hasWriteError,
  ];
}
