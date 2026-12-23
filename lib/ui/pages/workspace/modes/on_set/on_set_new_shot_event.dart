// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';

/// The events of `OcptOnSetNewShotBloc`: what is done to add a shot during the shoot, and to warn
/// when two devices added one at once.
sealed class OcptOnSetNewShotEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptOnSetNewShotEvent();
}

/// Open the sheet adding a shot, over the sequence of the current shot.
class OcptOnSetNewShotRequestedEvent extends OcptOnSetNewShotEvent {
  /// Class constructor
  const OcptOnSetNewShotRequestedEvent();
}

/// Close the sheet adding a shot without adding any.
class OcptOnSetNewShotClosedEvent extends OcptOnSetNewShotEvent {
  /// Class constructor
  const OcptOnSetNewShotClosedEvent();
}

/// Show the list of the day's sequences, or go back from it.
class OcptOnSetNewShotSequencesToggledEvent extends OcptOnSetNewShotEvent {
  /// Whether the list is to be shown.
  final bool isShown;

  /// Class constructor
  const OcptOnSetNewShotSequencesToggledEvent({required this.isShown});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, isShown];
}

/// Add the shot to the sequence [sceneId] instead of the proposed one, and go back to the sheet.
class OcptOnSetNewShotSequencePickedEvent extends OcptOnSetNewShotEvent {
  /// The id of the sequence picked.
  final String sceneId;

  /// Class constructor
  const OcptOnSetNewShotSequencePickedEvent({required this.sceneId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, sceneId];
}

/// Tick or untick "Take over the current shot".
class OcptOnSetNewShotTakeOverToggledEvent extends OcptOnSetNewShotEvent {
  /// Class constructor
  const OcptOnSetNewShotTakeOverToggledEvent();
}

/// Add the shot. With [isShotNow] it also becomes the current shot, otherwise it only waits after
/// the current one.
class OcptOnSetNewShotCreatedEvent extends OcptOnSetNewShotEvent {
  /// Whether the new shot becomes the current shot.
  final bool isShotNow;

  /// Class constructor
  const OcptOnSetNewShotCreatedEvent({required this.isShotNow});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, isShotNow];
}

/// Read again who added the shots still to be completed, to tell the ones that just arrived from
/// another device.
class OcptOnSetNewShotOriginsRefreshedEvent extends OcptOnSetNewShotEvent {
  /// Class constructor
  const OcptOnSetNewShotOriginsRefreshedEvent();
}

/// Keep both shots: stop warning about the shot [shotId] another device added.
class OcptOnSetNewShotDuplicateKeptEvent extends OcptOnSetNewShotEvent {
  /// The id of the shot of the other device.
  final String shotId;

  /// Class constructor
  const OcptOnSetNewShotDuplicateKeptEvent({required this.shotId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, shotId];
}

/// Delete the shot this device added, [ownShotId], in favour of [keptShotId], which another device
/// added. The caller has asked for the confirmation.
class OcptOnSetNewShotOwnDeletedEvent extends OcptOnSetNewShotEvent {
  /// The id of the shot this device added.
  final String ownShotId;

  /// The id of the shot of the other device, which stays.
  final String keptShotId;

  /// Class constructor
  const OcptOnSetNewShotOwnDeletedEvent({required this.ownShotId, required this.keptShotId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, ownShotId, keptShotId];
}

/// Dismiss the write error the view showed.
class OcptOnSetNewShotWriteErrorDismissedEvent extends OcptOnSetNewShotEvent {
  /// Class constructor
  const OcptOnSetNewShotWriteErrorDismissedEvent();
}
