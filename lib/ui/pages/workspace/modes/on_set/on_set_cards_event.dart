// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';

/// The events of `OcptOnSetCardsBloc`: what is done to the physical cards and to the option
/// tracking them.
sealed class OcptOnSetCardsEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptOnSetCardsEvent();
}

/// Turn the tracking of the offload of the cards on or off, for the whole crew.
class OcptOnSetCardsTrackingSetEvent extends OcptOnSetCardsEvent {
  /// Whether the crew tracks its cards from now on.
  final bool tracks;

  /// Class constructor
  const OcptOnSetCardsTrackingSetEvent({required this.tracks});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, tracks];
}

/// Open the sheet of the cards on the segment of [kind], read only when [isReadOnly].
class OcptOnSetCardsOpenedEvent extends OcptOnSetCardsEvent {
  /// The kind of device whose cards the sheet opens on.
  final OcptRecordingDeviceKind kind;

  /// Whether the list only shows: no card opens and none is added.
  final bool isReadOnly;

  /// Class constructor
  const OcptOnSetCardsOpenedEvent({required this.kind, this.isReadOnly = false});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, kind, isReadOnly];
}

/// Show the cards of [kind] in the list.
class OcptOnSetCardsSegmentSelectedEvent extends OcptOnSetCardsEvent {
  /// The kind of device whose cards are listed.
  final OcptRecordingDeviceKind kind;

  /// Class constructor
  const OcptOnSetCardsSegmentSelectedEvent({required this.kind});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, kind];
}

/// Close the sheet of the cards.
class OcptOnSetCardsClosedEvent extends OcptOnSetCardsEvent {
  /// Class constructor
  const OcptOnSetCardsClosedEvent();
}

/// Go back from the sheet that is open to the one it was opened from.
class OcptOnSetCardsBackRequestedEvent extends OcptOnSetCardsEvent {
  /// Class constructor
  const OcptOnSetCardsBackRequestedEvent();
}

/// Forget the change of card the sheet of the devices of a take had open, once that sheet is gone.
class OcptOnSetCardsDeviceSheetLeftEvent extends OcptOnSetCardsEvent {
  /// Class constructor
  const OcptOnSetCardsDeviceSheetLeftEvent();
}

/// Open the record of the card [cardId].
class OcptOnSetCardsCardOpenedEvent extends OcptOnSetCardsEvent {
  /// The id of the card.
  final String cardId;

  /// Class constructor
  const OcptOnSetCardsCardOpenedEvent({required this.cardId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, cardId];
}

/// Open the sheet declaring a card, in the segment that is open.
class OcptOnSetCardsAddRequestedEvent extends OcptOnSetCardsEvent {
  /// Class constructor
  const OcptOnSetCardsAddRequestedEvent();
}

/// Open the sheet renaming the card whose record is open.
class OcptOnSetCardsRenameRequestedEvent extends OcptOnSetCardsEvent {
  /// Class constructor
  const OcptOnSetCardsRenameRequestedEvent();
}

/// Declare a card called [label] in the segment that is open.
class OcptOnSetCardsCardAddedEvent extends OcptOnSetCardsEvent {
  /// The name of the card.
  final String label;

  /// Class constructor
  const OcptOnSetCardsCardAddedEvent({required this.label});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, label];
}

/// Rename the card whose record is open.
class OcptOnSetCardsCardRenamedEvent extends OcptOnSetCardsEvent {
  /// The new name of the card.
  final String label;

  /// Class constructor
  const OcptOnSetCardsCardRenamedEvent({required this.label});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, label];
}

/// Delete the card whose record is open, which never held a reel.
class OcptOnSetCardsCardDeletedEvent extends OcptOnSetCardsEvent {
  /// Class constructor
  const OcptOnSetCardsCardDeletedEvent();
}

/// Note that the reel [reelId] was offloaded, by [offloadedBy].
class OcptOnSetCardsReelOffloadedEvent extends OcptOnSetCardsEvent {
  /// The id of the reel.
  final String reelId;

  /// Who offloaded it.
  final String offloadedBy;

  /// Class constructor
  const OcptOnSetCardsReelOffloadedEvent({required this.reelId, required this.offloadedBy});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, reelId, offloadedBy];
}

/// Note one more copy of the reel [reelId].
class OcptOnSetCardsReelCopyAddedEvent extends OcptOnSetCardsEvent {
  /// The id of the reel.
  final String reelId;

  /// Class constructor
  const OcptOnSetCardsReelCopyAddedEvent({required this.reelId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, reelId];
}

/// Take back the last thing noted about the offload of the reel [reelId].
class OcptOnSetCardsLastActionUndoneEvent extends OcptOnSetCardsEvent {
  /// The id of the reel.
  final String reelId;

  /// Class constructor
  const OcptOnSetCardsLastActionUndoneEvent({required this.reelId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, reelId];
}

/// Remember who offloaded the reel [reelId], as it is typed, to be written once the typing pauses.
class OcptOnSetCardsOffloadedByChangedEvent extends OcptOnSetCardsEvent {
  /// The id of the reel.
  final String reelId;

  /// What is typed.
  final String offloadedBy;

  /// Class constructor
  const OcptOnSetCardsOffloadedByChangedEvent({required this.reelId, required this.offloadedBy});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, reelId, offloadedBy];
}

/// Write who offloaded the reels, typed and not yet written: the typing paused, was submitted or
/// left.
class OcptOnSetCardsOffloadedByFlushRequestedEvent extends OcptOnSetCardsEvent {
  /// Class constructor
  const OcptOnSetCardsOffloadedByFlushRequestedEvent();
}

/// Put the card whose record is open in a device: the only one of its kind, or the one to choose.
class OcptOnSetCardsPutInDeviceRequestedEvent extends OcptOnSetCardsEvent {
  /// Class constructor
  const OcptOnSetCardsPutInDeviceRequestedEvent();
}

/// Open the change of the card of the device [deviceId]. The sheet of the devices of the take
/// [takeId] opens it for that take; the list of the cards, for no take, with [cardId] already
/// chosen when it comes from the record of a card.
class OcptOnSetCardsChangeRequestedEvent extends OcptOnSetCardsEvent {
  /// The id of the device.
  final String deviceId;

  /// The id of the take the change is about, or null between two takes.
  final String? takeId;

  /// The id of the card already chosen, or null.
  final String? cardId;

  /// Class constructor
  const OcptOnSetCardsChangeRequestedEvent({required this.deviceId, this.takeId, this.cardId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, deviceId, takeId, cardId];
}

/// Choose the card [cardId] for the device whose card is changed.
class OcptOnSetCardsCardChosenEvent extends OcptOnSetCardsEvent {
  /// The id of the card chosen.
  final String cardId;

  /// Class constructor
  const OcptOnSetCardsCardChosenEvent({required this.cardId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, cardId];
}

/// Choose no card at all for the device whose card is changed.
class OcptOnSetCardsNoCardChosenEvent extends OcptOnSetCardsEvent {
  /// Class constructor
  const OcptOnSetCardsNoCardChosenEvent();
}

/// Say whether the card chosen went back in the device with its files, not formatted.
class OcptOnSetCardsNotFormattedSetEvent extends OcptOnSetCardsEvent {
  /// Whether the card was not formatted.
  final bool isNotFormatted;

  /// Class constructor
  const OcptOnSetCardsNotFormattedSetEvent({required this.isNotFormatted});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, isNotFormatted];
}

/// Unfold or fold the cards that are not to be reused.
class OcptOnSetCardsOthersToggledEvent extends OcptOnSetCardsEvent {
  /// Class constructor
  const OcptOnSetCardsOthersToggledEvent();
}

/// Open the sheet declaring a card from the change of card, to choose it once declared.
class OcptOnSetCardsNewCardRequestedEvent extends OcptOnSetCardsEvent {
  /// Class constructor
  const OcptOnSetCardsNewCardRequestedEvent();
}

/// Confirm the change of card: the device now holds the card chosen, on the reel [reelLabel].
class OcptOnSetCardsCardChangedEvent extends OcptOnSetCardsEvent {
  /// The label of the reel the device shoots on, which a card put back not formatted does not use.
  final String reelLabel;

  /// Class constructor
  const OcptOnSetCardsCardChangedEvent({required this.reelLabel});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, reelLabel];
}

/// Dismiss the write error.
class OcptOnSetCardsWriteErrorDismissedEvent extends OcptOnSetCardsEvent {
  /// Class constructor
  const OcptOnSetCardsWriteErrorDismissedEvent();
}
