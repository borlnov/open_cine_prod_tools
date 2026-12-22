// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_media_card.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card_alert.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card_state.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_cards_summary.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_recorder_numbering.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_prefill.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_age.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_alert_level.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_cards_summary_level.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';

/// The placeholder of the number in the pattern [ocptNextMediaCardLabel] is given.
const ocptMediaCardNumberPlaceholder = '{number}';

/// How many copies a reel needs before its card may be reused: the double backup is the minimum.
const _ocptReusableCopies = 2;

/// Tell whether the reel [a] was opened after the reel [b]: by the time it entered the device, and
/// by its id when two reels carry the same time, so that every replica orders them alike.
bool _ocptReelIsLater(OcptMediaLoad a, OcptMediaLoad b) {
  final byTime = a.mountedAt.compareTo(b.mountedAt);

  return byTime != 0 ? byTime > 0 : a.id.compareTo(b.id) > 0;
}

/// Get the latest reel of [loads], or null when there is none.
OcptMediaLoad? ocptLatestReel(Iterable<OcptMediaLoad> loads) {
  OcptMediaLoad? latest;
  for (final load in loads) {
    if (latest == null || _ocptReelIsLater(load, latest)) {
      latest = load;
    }
  }

  return latest;
}

/// Get the reels of [loads] from the latest to the earliest.
List<OcptMediaLoad> ocptReelsLatestFirst(Iterable<OcptMediaLoad> loads) =>
    loads.toList()..sort((a, b) => _ocptReelIsLater(a, b) ? -1 : 1);

/// Get the latest reel the device [deviceId] has among [loads], offloaded or not, or null when it
/// has none.
OcptMediaLoad? ocptLatestReelOf(String deviceId, Iterable<OcptMediaLoad> loads) =>
    ocptLatestReel(loads.where((load) => load.deviceId == deviceId));

/// Get the reel the device [deviceId] is shooting: its latest reel, unless that reel is offloaded,
/// in which case the device has no current reel and the next take opens the following one.
OcptMediaLoad? ocptCurrentReelOf(String deviceId, Iterable<OcptMediaLoad> loads) {
  final latest = ocptLatestReelOf(deviceId, loads);

  return latest == null || latest.offloadedAt != null ? null : latest;
}

/// Get the reel a device goes on with for a take when one was mounted since the last take it
/// recorded: its latest reel among [loads] (its live reels) when that one is still open and was
/// mounted after [lastLineRecordedAt], the time of the take of its last line, otherwise null.
///
/// A device that has no line yet ([lastLineRecordedAt] null) goes on with its latest reel when it
/// is open. The caller tells whether the reel is the one its last line already sits on.
OcptMediaLoad? ocptReelMountedAfterLastLine({
  required Iterable<OcptMediaLoad> loads,
  required DateTime? lastLineRecordedAt,
}) {
  final latest = ocptLatestReel(loads);
  if (latest == null || latest.offloadedAt != null) {
    return null;
  }

  return lastLineRecordedAt == null || latest.mountedAt.isAfter(lastLineRecordedAt) ? latest : null;
}

/// Get the label of the reel a device carries on with after [latestLabel], passing over the labels
/// of [usedLabels] since a reel number is never reused: [nextLabelOf] gives the label after
/// another.
String ocptNextFreeReelLabel({
  required String latestLabel,
  required Iterable<String> usedLabels,
  required String Function(String label) nextLabelOf,
}) {
  final used = usedLabels.toSet();
  var label = nextLabelOf(latestLabel);
  while (used.contains(label)) {
    label = nextLabelOf(label);
  }

  return label;
}

/// Get where [card] stands, read from its latest reel among [loads]. Only the reels that carry the
/// card are looked at.
///
/// - never used: reusable;
/// - its latest reel is the one its device is shooting: in the device;
/// - its latest reel is out of the device, not offloaded and has no shooting day, so that no take
///   ever wrote to it: reusable, since there is nothing on it to offload;
/// - its latest reel is out of the device and not offloaded: to offload;
/// - offloaded once: a single copy; offloaded twice or more: reusable.
///
/// A device that is gone holds no card.
OcptMediaCardState ocptMediaCardStateOf({
  required OcptMediaCard card,
  required Iterable<OcptMediaLoad> loads,
  required Iterable<OcptRecordingDevice> devices,
}) {
  final reel = ocptLatestReel(loads.where((load) => load.cardId == card.id));
  if (reel == null) {
    return OcptMediaCardState(
      card: card,
      status: OcptMediaCardStatus.reusable,
      reel: null,
      device: null,
    );
  }

  final device = devices.where((device) => device.id == reel.deviceId).firstOrNull;
  final OcptMediaCardStatus status;
  if (reel.offloadedAt != null) {
    status = reel.backupCount >= _ocptReusableCopies
        ? OcptMediaCardStatus.reusable
        : OcptMediaCardStatus.singleCopy;
  } else if (device != null && ocptCurrentReelOf(device.id, loads)?.id == reel.id) {
    status = OcptMediaCardStatus.inDevice;
  } else if (reel.shootingDayId == null) {
    status = OcptMediaCardStatus.reusable;
  } else {
    status = OcptMediaCardStatus.toOffload;
  }

  return OcptMediaCardState(card: card, status: status, reel: reel, device: device);
}

/// Get the state of every card of [cards], in the order the card list shows them: what asks for
/// something first (to offload, then a single copy), then the cards in a device, then the reusable
/// ones, each group by the sort key of the card.
List<OcptMediaCardState> ocptMediaCardStates({
  required Iterable<OcptMediaCard> cards,
  required Iterable<OcptMediaLoad> loads,
  required Iterable<OcptRecordingDevice> devices,
}) {
  final states = [
    for (final card in cards) ocptMediaCardStateOf(card: card, loads: loads, devices: devices),
  ];

  return states..sort((a, b) {
    final byStatus = a.status.index.compareTo(b.status.index);
    if (byStatus != 0) {
      return byStatus;
    }
    final byKey = a.card.sortKey.compareTo(b.card.sortKey);

    return byKey != 0 ? byKey : a.card.id.compareTo(b.card.id);
  });
}

/// Count the cards of [states] that are to be offloaded: the cards of [kind] when it is given, all
/// of them otherwise.
int ocptMediaCardsToOffloadCount(
  Iterable<OcptMediaCardState> states, {
  OcptRecordingDeviceKind? kind,
}) => states
    .where(
      (state) =>
          state.status == OcptMediaCardStatus.toOffload &&
          (kind == null || state.card.kind == kind),
    )
    .length;

/// Get the alert the script supervisor and the director read, or null when there is none.
///
/// It rises in two cases only, and never while the option is off ([tracksMediaOffload]):
///
/// - a reel of a shooting day earlier than [currentDayId] is not offloaded (the earlier-day level),
///   which wins over the other;
/// - the last shot of the day is validated ([isLastShotValidated]) and a reel of [currentDayId] is
///   not offloaded (the end-of-day level). A card still in its device counts, since it is to be
///   offloaded before leaving.
///
/// Nothing rises during the shoot: a card in the camera is no alert. Only the reels that carry a
/// card count, so that turning the option on in the middle of a shoot does not raise the reels
/// from before, and only the latest reel of each card: a card put back in service without being
/// offloaded leaves its old reel out of the alert. [dayDates] gives the date of each shooting day
/// by id; a reel with no day, or of a day it does not know, is left out.
OcptMediaCardAlert? ocptMediaCardAlert({
  required bool tracksMediaOffload,
  required Iterable<OcptMediaLoad> loads,
  required String? currentDayId,
  required Map<String, DateTime> dayDates,
  required bool isLastShotValidated,
}) {
  final currentDate = currentDayId == null ? null : dayDates[currentDayId];
  if (!tracksMediaOffload || currentDayId == null || currentDate == null) {
    return null;
  }

  // A card is read from its latest reel, as the row and the list of cards read it: a card put
  // back in service without being offloaded leaves its old reel behind for good.
  final latestOfCard = <String, OcptMediaLoad>{};
  for (final load in loads) {
    final cardId = load.cardId;
    final latest = cardId == null ? null : latestOfCard[cardId];
    if (cardId != null && (latest == null || _ocptReelIsLater(load, latest))) {
      latestOfCard[cardId] = load;
    }
  }
  final pending = [
    for (final load in latestOfCard.values)
      if (load.offloadedAt == null) load,
  ]..sort((a, b) => _ocptReelIsLater(a, b) ? 1 : -1);
  OcptMediaCardAlertLevel? levelOf(OcptMediaLoad load) => _ocptReelAlertLevelOf(
    load,
    currentDayId: currentDayId,
    currentDate: currentDate,
    dayDates: dayDates,
    isLastShotValidated: isLastShotValidated,
  );
  final earlier = [
    for (final load in pending)
      if (levelOf(load) == OcptMediaCardAlertLevel.earlierDay) load,
  ];
  if (earlier.isNotEmpty) {
    return OcptMediaCardAlert(level: OcptMediaCardAlertLevel.earlierDay, reels: earlier);
  }

  final today = [
    for (final load in pending)
      if (levelOf(load) == OcptMediaCardAlertLevel.endOfDay) load,
  ];

  return today.isEmpty
      ? null
      : OcptMediaCardAlert(level: OcptMediaCardAlertLevel.endOfDay, reels: today);
}

/// Get the level at which the reel [load], not offloaded and carried by a card, calls for an alert,
/// or null while it does not: it is of a day before [currentDayId] (dated before [currentDate]), or
/// of [currentDayId] once the last shot of the day is validated ([isLastShotValidated]).
///
/// The alert and the cards row of a role read this one answer.
OcptMediaCardAlertLevel? _ocptReelAlertLevelOf(
  OcptMediaLoad load, {
  required String currentDayId,
  required DateTime currentDate,
  required Map<String, DateTime> dayDates,
  required bool isLastShotValidated,
}) {
  if (load.shootingDayId != currentDayId && _ocptIsOnDayBefore(load, currentDate, dayDates)) {
    return OcptMediaCardAlertLevel.earlierDay;
  }

  return isLastShotValidated && load.shootingDayId == currentDayId
      ? OcptMediaCardAlertLevel.endOfDay
      : null;
}

/// Tell whether [load] was opened on a shooting day dated before [currentDate].
bool _ocptIsOnDayBefore(OcptMediaLoad load, DateTime currentDate, Map<String, DateTime> dayDates) {
  final dayId = load.shootingDayId;
  final date = dayId == null ? null : dayDates[dayId];

  return date != null && date.isBefore(currentDate);
}

/// Tell whether the card of [state], still in its device, rings the alert of the script supervisor:
/// its reel is not offloaded and is of a day before [currentDayId], or of that day once its last
/// shot is validated ([isLastShotValidated]).
///
/// A card out of its device is not concerned: it is to be offloaded whatever the day. The cards
/// row of a role and the list of the cards both read this answer.
bool ocptIsMediaCardAlerting(
  OcptMediaCardState state, {
  required String? currentDayId,
  required DateTime? currentDate,
  required Map<String, DateTime> dayDates,
  required bool isLastShotValidated,
}) {
  final reel = state.reel;
  if (state.status != OcptMediaCardStatus.inDevice ||
      reel == null ||
      reel.offloadedAt != null ||
      currentDayId == null ||
      currentDate == null) {
    return false;
  }

  return _ocptReelAlertLevelOf(
        reel,
        currentDayId: currentDayId,
        currentDate: currentDate,
        dayDates: dayDates,
        isLastShotValidated: isLastShotValidated,
      ) !=
      null;
}

/// Sum up what the cards of [kind] ask of the crew, among the [states] of every card, in one
/// reading the body of a role shows.
///
/// - no card of that kind: [OcptMediaCardsSummaryLevel.none];
/// - some are out of their device and not offloaded, or still in it with a reel that rings the
///   alert of the script supervisor ([currentDayId], [isLastShotValidated]: a day before, or the
///   day itself once its last shot is validated): to offload, with how many, and how old the
///   oldest reel is against [currentDate], the date of the day followed ([dayDates] gives the date
///   of each shooting day by id): nothing when every reel is of that day, yesterday when the ones
///   older than it were opened the calendar day before, earlier otherwise;
/// - none to offload and some on a single copy: single copy, with how many;
/// - otherwise quiet.
///
/// The other trade's cards count for nothing.
OcptMediaCardsSummary ocptMediaCardsSummaryOf(
  Iterable<OcptMediaCardState> states, {
  required OcptRecordingDeviceKind kind,
  required Map<String, DateTime> dayDates,
  required DateTime? currentDate,
  required String? currentDayId,
  required bool isLastShotValidated,
}) {
  final own = [
    for (final state in states)
      if (state.card.kind == kind) state,
  ];
  if (own.isEmpty) {
    return OcptMediaCardsSummary.none;
  }

  final toOffload = [
    for (final state in own)
      if (state.status == OcptMediaCardStatus.toOffload ||
          ocptIsMediaCardAlerting(
            state,
            currentDayId: currentDayId,
            currentDate: currentDate,
            dayDates: dayDates,
            isLastShotValidated: isLastShotValidated,
          ))
        state,
  ];
  if (toOffload.isNotEmpty) {
    final older = [
      for (final state in toOffload)
        if (state.reel != null &&
            currentDate != null &&
            _ocptIsOnDayBefore(state.reel!, currentDate, dayDates))
          state.reel!,
    ];
    final age = older.isEmpty
        ? null
        : older.every((load) => ocptIsReelOfYesterday(load, currentDate!, dayDates))
        ? OcptMediaCardAge.yesterday
        : OcptMediaCardAge.earlier;

    return OcptMediaCardsSummary(
      level: OcptMediaCardsSummaryLevel.toOffload,
      count: toOffload.length,
      age: age,
    );
  }

  final singleCopy = own.where((state) => state.status == OcptMediaCardStatus.singleCopy).length;
  if (singleCopy > 0) {
    return OcptMediaCardsSummary(level: OcptMediaCardsSummaryLevel.singleCopy, count: singleCopy);
  }

  return const OcptMediaCardsSummary(level: OcptMediaCardsSummaryLevel.quiet, count: 0);
}

/// Get the label the next new card is proposed: the first number from 1 that none of [usedLabels]
/// carries, case apart, written in [pattern].
///
/// [pattern] is the already translated text of the label with [ocptMediaCardNumberPlaceholder]
/// where the number goes (`Carte {number}`), since no model sees a translation. It is the number
/// alone by default.
String ocptNextMediaCardLabel(
  Iterable<String> usedLabels, {
  String pattern = ocptMediaCardNumberPlaceholder,
}) {
  final used = usedLabels.map((label) => label.trim().toLowerCase()).toSet();
  var number = 1;
  String labelOf(int n) => pattern.replaceAll(ocptMediaCardNumberPlaceholder, '$n');
  while (used.contains(labelOf(number).trim().toLowerCase())) {
    number++;
  }

  return labelOf(number);
}

/// Tell whether the trimmed [label] is the label of a card of [cards] other than [exceptCardId],
/// case apart: a label is unique among the live cards of the project, whatever their kind.
bool ocptIsMediaCardLabelTaken(
  String label,
  Iterable<OcptMediaCard> cards, {
  String? exceptCardId,
}) {
  final wanted = label.trim().toLowerCase();

  return cards.any((card) => card.id != exceptCardId && card.label.trim().toLowerCase() == wanted);
}

/// Get the label of the reel a card is proposed to be put on in [device], once it was changed.
///
/// The reel the device is shooting ([ocptCurrentReelOf] among [loads]) is kept when it has no card
/// or, when the card is changed [isBetweenTakes] (from the list of cards, no take at hand), when no
/// live line of [lines] sits on it yet: changing the card of an empty reel corrects it. Otherwise
/// it is the next free label after the device's latest reel, passing over the labels the device
/// already carries ([ocptNextFreeReelLabel]); the first reel of a camera when it has none.
///
/// A recorder's reels are the folders of the day, labelled from [dayFolderLabel] (empty when the
/// day is not known): the folder of the day when it has none yet, the next of the day otherwise.
String ocptReelProposedForCardChange({
  required OcptRecordingDevice device,
  required Iterable<OcptMediaLoad> loads,
  required Iterable<OcptTakeMedia> lines,
  required bool isBetweenTakes,
  String dayFolderLabel = '',
}) {
  final isRecorder = device.kind == OcptRecordingDeviceKind.soundRecorder;
  final own = loads.where((load) => load.deviceId == device.id).toList();
  final current = ocptCurrentReelOf(device.id, own);
  if (current != null &&
      (current.cardId == null ||
          (isBetweenTakes && !lines.any((line) => line.loadId == current.id)))) {
    return current.label;
  }

  final latest = ocptLatestReel(own);
  if (latest == null) {
    return isRecorder ? dayFolderLabel : ocptFirstReelLabel(device.label);
  }

  final used = [for (final load in own) load.label];
  if (!isRecorder) {
    return ocptNextFreeReelLabel(
      latestLabel: latest.label,
      usedLabels: used,
      nextLabelOf: ocptNextReelLabel,
    );
  }

  final isOfTheDay = ocptDayFolderBase(latest.label) == dayFolderLabel;
  if (!isOfTheDay && dayFolderLabel.isNotEmpty && !used.contains(dayFolderLabel)) {
    return dayFolderLabel;
  }

  return ocptNextFreeReelLabel(
    latestLabel: isOfTheDay || dayFolderLabel.isEmpty ? latest.label : dayFolderLabel,
    usedLabels: used,
    nextLabelOf: ocptNextDayFolderLabel,
  );
}

/// Tell whether the reel [load] was opened on the calendar day before [currentDate], the date of
/// the day followed. [dayDates] gives the date of each shooting day by id.
bool ocptIsReelOfYesterday(
  OcptMediaLoad load,
  DateTime currentDate,
  Map<String, DateTime> dayDates,
) {
  final dayId = load.shootingDayId;
  final date = dayId == null ? null : dayDates[dayId];
  if (date == null) {
    return false;
  }

  final reelDay = DateTime.utc(date.year, date.month, date.day);
  final today = DateTime.utc(currentDate.year, currentDate.month, currentDate.day);

  return today.difference(reelDay).inDays == 1;
}

/// Tell whether every reel of [alert] was opened on the calendar day before [currentDate]: the
/// alert then says "yesterday" rather than "a past day".
bool ocptIsMediaCardAlertFromYesterday(
  OcptMediaCardAlert alert,
  DateTime currentDate,
  Map<String, DateTime> dayDates,
) => alert.reels.every((load) => ocptIsReelOfYesterday(load, currentDate, dayDates));
