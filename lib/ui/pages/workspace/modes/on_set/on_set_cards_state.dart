// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_cards_sub_sheet.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';

/// A card that left its device before it was offloaded, kept so that the screen can say so once.
class OcptOnSetCardDeparture extends Equatable {
  /// The label of the card.
  final String cardLabel;

  /// The label of the reel the card left with.
  final String reelLabel;

  /// The kind of device the card left.
  final OcptRecordingDeviceKind kind;

  /// The id of the take the change was made for, or null when it was made between two takes.
  final String? takeId;

  /// Class constructor
  const OcptOnSetCardDeparture({
    required this.cardLabel,
    required this.reelLabel,
    required this.kind,
    required this.takeId,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [cardLabel, reelLabel, kind, takeId];
}

/// The state of `OcptOnSetCardsBloc`: the segment of the list of the cards, the sheet open over it
/// and what that sheet is about, the choice made in the change of card, who offloaded the reels as
/// it is typed, and the card that just left a device.
class OcptOnSetCardsState extends BlocStateForMixin<OcptOnSetCardsState> {
  /// The kind of device whose cards the list shows.
  final OcptRecordingDeviceKind segment;

  /// Whether the list only shows: no card opens and none is added.
  final bool isListReadOnly;

  /// The sheet shown in place of the list.
  final OcptOnSetCardsSubSheet subSheet;

  /// The id of the card the record, the rename or the deletion is about, or null.
  final String? cardId;

  /// The id of the device the change of card is about, or null.
  final String? deviceId;

  /// The id of the take the change of card is about, or null between two takes.
  final String? takeId;

  /// Whether the sheet declaring a card was opened from the change of card, which chooses the card
  /// once it is declared.
  final bool isAddingFromChange;

  /// The id of the card chosen in the change of card, or null.
  final String? chosenCardId;

  /// Whether no card at all was chosen in the change of card.
  final bool isNoCardChosen;

  /// Whether the card chosen went back in its device not formatted.
  final bool isNotFormatted;

  /// Whether the cards that are not to be reused are unfolded.
  final bool isOthersOpen;

  /// Who offloaded each reel as typed and not written yet, by the reel's id.
  final Map<String, String> pendingOffloadedBy;

  /// The card that left its device before it was offloaded, or null.
  final OcptOnSetCardDeparture? departure;

  /// The id of this device, or empty while it was not read.
  final String ownDeviceId;

  /// The names the devices of the crew gave themselves, by device id.
  final Map<String, String> deviceNames;

  /// Whether a write failed and the view has not told the person yet.
  final bool hasWriteError;

  /// Get whether the change of card is open for the list of the cards, between two takes.
  bool get isChangingBetweenTakes => subSheet == OcptOnSetCardsSubSheet.change && takeId == null;

  /// Class constructor
  const OcptOnSetCardsState({
    required this.segment,
    required this.isListReadOnly,
    required this.subSheet,
    required this.cardId,
    required this.deviceId,
    required this.takeId,
    required this.isAddingFromChange,
    required this.chosenCardId,
    required this.isNoCardChosen,
    required this.isNotFormatted,
    required this.isOthersOpen,
    required this.pendingOffloadedBy,
    required this.departure,
    required this.ownDeviceId,
    required this.deviceNames,
    required this.hasWriteError,
  });

  /// Build the state of a bloc whose list is on the picture segment and shows no sheet.
  const OcptOnSetCardsState.init()
    : segment = OcptRecordingDeviceKind.camera,
      isListReadOnly = false,
      subSheet = OcptOnSetCardsSubSheet.none,
      cardId = null,
      deviceId = null,
      takeId = null,
      isAddingFromChange = false,
      chosenCardId = null,
      isNoCardChosen = false,
      isNotFormatted = false,
      isOthersOpen = false,
      pendingOffloadedBy = const {},
      departure = null,
      ownDeviceId = '',
      deviceNames = const {},
      hasWriteError = false;

  /// Get whether the change of card is open for the sheet of the devices of the take [takeId].
  bool isChangingForTake(String takeId) =>
      subSheet == OcptOnSetCardsSubSheet.change && this.takeId == takeId;

  /// Copy this state, replacing the given fields. A nullable field is cleared by its `force…Value`
  /// flag, since null alone means "keep".
  @override
  OcptOnSetCardsState copyWith({
    OcptRecordingDeviceKind? segment,
    bool? isListReadOnly,
    OcptOnSetCardsSubSheet? subSheet,
    String? cardId,
    bool forceCardIdValue = false,
    String? deviceId,
    bool forceDeviceIdValue = false,
    String? takeId,
    bool forceTakeIdValue = false,
    bool? isAddingFromChange,
    String? chosenCardId,
    bool forceChosenCardIdValue = false,
    bool? isNoCardChosen,
    bool? isNotFormatted,
    bool? isOthersOpen,
    Map<String, String>? pendingOffloadedBy,
    OcptOnSetCardDeparture? departure,
    bool forceDepartureValue = false,
    String? ownDeviceId,
    Map<String, String>? deviceNames,
    bool? hasWriteError,
  }) => OcptOnSetCardsState(
    segment: segment ?? this.segment,
    isListReadOnly: isListReadOnly ?? this.isListReadOnly,
    subSheet: subSheet ?? this.subSheet,
    cardId: forceCardIdValue ? cardId : (cardId ?? this.cardId),
    deviceId: forceDeviceIdValue ? deviceId : (deviceId ?? this.deviceId),
    takeId: forceTakeIdValue ? takeId : (takeId ?? this.takeId),
    isAddingFromChange: isAddingFromChange ?? this.isAddingFromChange,
    chosenCardId: forceChosenCardIdValue ? chosenCardId : (chosenCardId ?? this.chosenCardId),
    isNoCardChosen: isNoCardChosen ?? this.isNoCardChosen,
    isNotFormatted: isNotFormatted ?? this.isNotFormatted,
    isOthersOpen: isOthersOpen ?? this.isOthersOpen,
    pendingOffloadedBy: pendingOffloadedBy ?? this.pendingOffloadedBy,
    departure: forceDepartureValue ? departure : (departure ?? this.departure),
    ownDeviceId: ownDeviceId ?? this.ownDeviceId,
    deviceNames: deviceNames ?? this.deviceNames,
    hasWriteError: hasWriteError ?? this.hasWriteError,
  );

  /// Copy this state with the list open on [kind], showing nothing over it and holding nothing of
  /// an earlier use.
  OcptOnSetCardsState copyWithListOpened({
    required OcptRecordingDeviceKind kind,
    required bool isReadOnly,
  }) => copyWith(
    segment: kind,
    isListReadOnly: isReadOnly,
    subSheet: OcptOnSetCardsSubSheet.none,
    forceCardIdValue: true,
    forceDeviceIdValue: true,
    forceTakeIdValue: true,
    isAddingFromChange: false,
    forceChosenCardIdValue: true,
    isNoCardChosen: false,
    isNotFormatted: false,
    isOthersOpen: false,
    forceDepartureValue: true,
  );

  /// Copy this state with the sheet [subSheet] shown over the list, about the card [cardId].
  OcptOnSetCardsState copyWithSubSheet({
    required OcptOnSetCardsSubSheet subSheet,
    String? cardId,
    bool isAddingFromChange = false,
  }) => copyWith(
    subSheet: subSheet,
    cardId: cardId,
    forceCardIdValue: true,
    isAddingFromChange: isAddingFromChange,
  );

  /// Copy this state with the change of card open for [deviceId], which holds no choice yet but
  /// [cardId] when it comes from the record of a card.
  OcptOnSetCardsState copyWithChange({
    required String deviceId,
    required String? takeId,
    required String? cardId,
  }) => copyWith(
    subSheet: OcptOnSetCardsSubSheet.change,
    deviceId: deviceId,
    takeId: takeId,
    forceTakeIdValue: true,
    chosenCardId: cardId,
    forceChosenCardIdValue: true,
    isNoCardChosen: false,
    isNotFormatted: false,
    isOthersOpen: false,
    isAddingFromChange: false,
    cardId: cardId,
    forceCardIdValue: true,
  );

  /// Copy this state with the cards of [kind] listed.
  OcptOnSetCardsState copyWithSegment(OcptRecordingDeviceKind kind) => copyWith(segment: kind);

  /// Copy this state with the sheet declaring a card open from the change of card.
  OcptOnSetCardsState copyWithAddingFromChange() =>
      copyWith(subSheet: OcptOnSetCardsSubSheet.add, isAddingFromChange: true);

  /// Copy this state back on the change of card, the sheet declaring a card closed.
  OcptOnSetCardsState copyWithAddingClosed() =>
      copyWith(subSheet: OcptOnSetCardsSubSheet.change, isAddingFromChange: false);

  /// Copy this state with the card [cardId] chosen in the change of card, formatted until said
  /// otherwise.
  OcptOnSetCardsState copyWithCardChosen(String? cardId) => copyWith(
    chosenCardId: cardId,
    forceChosenCardIdValue: true,
    isNoCardChosen: false,
    isNotFormatted: false,
  );

  /// Copy this state with no card at all chosen in the change of card.
  OcptOnSetCardsState copyWithNoCardChosen() =>
      copyWith(forceChosenCardIdValue: true, isNoCardChosen: true, isNotFormatted: false);

  /// Copy this state with the chosen card said to be formatted or not.
  OcptOnSetCardsState copyWithNotFormatted({required bool isNotFormatted}) =>
      copyWith(isNotFormatted: isNotFormatted);

  /// Copy this state with the cards that are not to be reused unfolded, or folded again.
  OcptOnSetCardsState copyWithOthersToggled() => copyWith(isOthersOpen: !isOthersOpen);

  /// Copy this state with [pending] as the names typed and not written yet.
  OcptOnSetCardsState copyWithPendingOffloadedBy(Map<String, String> pending) =>
      copyWith(pendingOffloadedBy: pending);

  /// Copy this state with the card that just left its device, or with none to tell about.
  OcptOnSetCardsState copyWithDeparture(OcptOnSetCardDeparture? departure) =>
      copyWith(departure: departure, forceDepartureValue: true);

  /// Copy this state with the id of this device and the names of the devices of the crew, kept as
  /// they are when they could not be read.
  OcptOnSetCardsState copyWithDevices({String? ownDeviceId, Map<String, String>? deviceNames}) =>
      copyWith(ownDeviceId: ownDeviceId, deviceNames: deviceNames);

  /// Copy this state with the write failed.
  OcptOnSetCardsState copyToWriteFailed() => copyWith(hasWriteError: true);

  /// Copy this state with the write error told.
  OcptOnSetCardsState copyWithWriteErrorDismissed() => copyWith(hasWriteError: false);

  /// Copy this state with no sheet over the list and the change of card forgotten.
  OcptOnSetCardsState copyWithSheetClosed() => copyWith(
    subSheet: OcptOnSetCardsSubSheet.none,
    forceCardIdValue: true,
    forceDeviceIdValue: true,
    forceTakeIdValue: true,
    isAddingFromChange: false,
    forceChosenCardIdValue: true,
    isNoCardChosen: false,
    isNotFormatted: false,
    isOthersOpen: false,
  );

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    segment,
    isListReadOnly,
    subSheet,
    cardId,
    deviceId,
    takeId,
    isAddingFromChange,
    chosenCardId,
    isNoCardChosen,
    isNotFormatted,
    isOthersOpen,
    pendingOffloadedBy,
    departure,
    ownDeviceId,
    deviceNames,
    hasWriteError,
  ];
}
