// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_attach_step.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// The events of `OcptOnSetSoundOnlyBloc`: what is done to the sound-only takes improvised on set.
sealed class OcptOnSetSoundOnlyEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptOnSetSoundOnlyEvent();
}

/// Ask for the nature of a new sound-only take.
class OcptOnSetSoundOnlyKindsRequestedEvent extends OcptOnSetSoundOnlyEvent {
  /// Class constructor
  const OcptOnSetSoundOnlyKindsRequestedEvent();
}

/// Create a sound-only take of nature [kind] on the day followed, start its timer and open its
/// sheet.
class OcptOnSetSoundOnlyCreatedEvent extends OcptOnSetSoundOnlyEvent {
  /// The nature chosen.
  final OcptSoundOnlyKind kind;

  /// Class constructor
  const OcptOnSetSoundOnlyCreatedEvent({required this.kind});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, kind];
}

/// Open the sheet of the sound-only take [takeId].
class OcptOnSetSoundOnlyOpenedEvent extends OcptOnSetSoundOnlyEvent {
  /// The id of the take.
  final String takeId;

  /// Class constructor
  const OcptOnSetSoundOnlyOpenedEvent({required this.takeId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId];
}

/// Close the sheet of the sound-only take.
class OcptOnSetSoundOnlyClosedEvent extends OcptOnSetSoundOnlyEvent {
  /// Class constructor
  const OcptOnSetSoundOnlyClosedEvent();
}

/// Start timing the sound-only take [takeId].
class OcptOnSetSoundOnlyTimerStartedEvent extends OcptOnSetSoundOnlyEvent {
  /// The id of the take.
  final String takeId;

  /// Class constructor
  const OcptOnSetSoundOnlyTimerStartedEvent({required this.takeId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId];
}

/// Stop timing the sound-only take [takeId] and write how long it ran.
class OcptOnSetSoundOnlyTimerStoppedEvent extends OcptOnSetSoundOnlyEvent {
  /// The id of the take.
  final String takeId;

  /// Class constructor
  const OcptOnSetSoundOnlyTimerStoppedEvent({required this.takeId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId];
}

/// Judge the wild-lines take [takeId] with [verdict], or take the verdict back when it is the one
/// it carries.
class OcptOnSetSoundOnlyVerdictSelectedEvent extends OcptOnSetSoundOnlyEvent {
  /// The id of the take.
  final String takeId;

  /// The verdict pressed.
  final OcptTakeVerdict verdict;

  /// Class constructor
  const OcptOnSetSoundOnlyVerdictSelectedEvent({required this.takeId, required this.verdict});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId, verdict];
}

/// Circle the wild-lines take [takeId], or take its circle off.
class OcptOnSetSoundOnlyCircledToggledEvent extends OcptOnSetSoundOnlyEvent {
  /// The id of the take.
  final String takeId;

  /// Class constructor
  const OcptOnSetSoundOnlyCircledToggledEvent({required this.takeId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId];
}

/// Delete the sound-only take [takeId], once the mode confirmed it.
class OcptOnSetSoundOnlyDeletedEvent extends OcptOnSetSoundOnlyEvent {
  /// The id of the take.
  final String takeId;

  /// Class constructor
  const OcptOnSetSoundOnlyDeletedEvent({required this.takeId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId];
}

/// Type [label] as the label of the sound-only take [takeId]: written once the typing pauses.
class OcptOnSetSoundOnlyLabelChangedEvent extends OcptOnSetSoundOnlyEvent {
  /// The id of the take.
  final String takeId;

  /// The text typed so far.
  final String label;

  /// Class constructor
  const OcptOnSetSoundOnlyLabelChangedEvent({required this.takeId, required this.label});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId, label];
}

/// Write the labels typed and not yet written, when the debounce fires.
class OcptOnSetSoundOnlyLabelFlushRequestedEvent extends OcptOnSetSoundOnlyEvent {
  /// Class constructor
  const OcptOnSetSoundOnlyLabelFlushRequestedEvent();
}

/// Show the short sheet [step] over the body of the sound-only take, or the body when it is none.
class OcptOnSetSoundOnlyAttachStepOpenedEvent extends OcptOnSetSoundOnlyEvent {
  /// The short sheet to show.
  final OcptOnSetAttachStep step;

  /// Class constructor
  const OcptOnSetSoundOnlyAttachStepOpenedEvent({required this.step});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, step];
}

/// Tick or untick the sequence [sceneId] in the list being edited.
class OcptOnSetSoundOnlySceneToggledEvent extends OcptOnSetSoundOnlyEvent {
  /// The id of the sequence.
  final String sceneId;

  /// Class constructor
  const OcptOnSetSoundOnlySceneToggledEvent({required this.sceneId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, sceneId];
}

/// Attach the sound-only take to the sequences ticked.
class OcptOnSetSoundOnlyScenesConfirmedEvent extends OcptOnSetSoundOnlyEvent {
  /// Class constructor
  const OcptOnSetSoundOnlyScenesConfirmedEvent();
}

/// Pick the shot [shotId] in the list: attach the take to it at once when it has no take, and offer
/// its takes otherwise.
class OcptOnSetSoundOnlyShotPickedEvent extends OcptOnSetSoundOnlyEvent {
  /// The id of the shot.
  final String shotId;

  /// Class constructor
  const OcptOnSetSoundOnlyShotPickedEvent({required this.shotId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, shotId];
}

/// Attach the sound-only take to the shot picked, and to its take [relatedTakeId] when it is not
/// null.
class OcptOnSetSoundOnlyShotTakePickedEvent extends OcptOnSetSoundOnlyEvent {
  /// The id of the take chosen, or null for any take of the shot.
  final String? relatedTakeId;

  /// Class constructor
  const OcptOnSetSoundOnlyShotTakePickedEvent({required this.relatedTakeId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, relatedTakeId];
}

/// Attach the sound-only take to the location [locationId].
class OcptOnSetSoundOnlyLocationPickedEvent extends OcptOnSetSoundOnlyEvent {
  /// The id of the location.
  final String locationId;

  /// Class constructor
  const OcptOnSetSoundOnlyLocationPickedEvent({required this.locationId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, locationId];
}

/// Attach the sound-only take to the set [setId].
class OcptOnSetSoundOnlySetPickedEvent extends OcptOnSetSoundOnlyEvent {
  /// The id of the set.
  final String setId;

  /// Class constructor
  const OcptOnSetSoundOnlySetPickedEvent({required this.setId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, setId];
}

/// What a chip of the "Attached to" line takes off.
enum OcptOnSetAttachmentKind {
  /// The shot, and the take of it.
  shot,

  /// One sequence, named by the id of the event.
  scene,

  /// The location.
  location,

  /// The set.
  set,
}

/// Take one attachment off the sound-only take, which its chip's cross asks for.
class OcptOnSetSoundOnlyAttachmentRemovedEvent extends OcptOnSetSoundOnlyEvent {
  /// The id of the take.
  final String takeId;

  /// Which attachment goes.
  final OcptOnSetAttachmentKind attachment;

  /// The id of the sequence, when [attachment] is a sequence.
  final String? sceneId;

  /// Class constructor
  const OcptOnSetSoundOnlyAttachmentRemovedEvent({
    required this.takeId,
    required this.attachment,
    this.sceneId,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, takeId, attachment, sceneId];
}

/// Dismiss the write error.
class OcptOnSetSoundOnlyWriteErrorDismissedEvent extends OcptOnSetSoundOnlyEvent {
  /// Class constructor
  const OcptOnSetSoundOnlyWriteErrorDismissedEvent();
}
