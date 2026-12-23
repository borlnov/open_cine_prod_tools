// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card_alert.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card_state.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_cards_summary.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_media_card_rules.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_age.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_alert_level.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_cards_summary_level.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';

/// Get the name of a reel inside a sentence: `reel A003` for a camera, `folder 261208` for the day
/// folder of a recorder.
String ocptOnSetReelPlaceOf(Tr tr, OcptRecordingDeviceKind kind, String label) =>
    kind == OcptRecordingDeviceKind.soundRecorder
    ? tr.onSetCardsFolderWord(label)
    : tr.onSetCardsReelWord(label);

/// Get why the card of [state] can be reused or not, in a few words: `never used`, `backed up`,
/// `single copy`, `to offload`, `in camera B`.
String ocptOnSetCardReasonOf(Tr tr, OcptMediaCardState state) {
  final reel = state.reel;

  return switch (state.status) {
    OcptMediaCardStatus.toOffload => tr.onSetCardsReasonToOffload,
    OcptMediaCardStatus.singleCopy => tr.onSetCardsReasonSingleCopy,
    OcptMediaCardStatus.inDevice =>
      state.card.kind == OcptRecordingDeviceKind.soundRecorder
          ? tr.onSetCardsReasonInRecorder
          : tr.onSetCardsReasonInCamera(state.device?.label ?? ''),
    OcptMediaCardStatus.reusable =>
      reel == null
          ? tr.onSetCardsReasonNeverUsed
          : (reel.offloadedAt == null ? tr.onSetCardsReasonReusable : tr.onSetCardsReasonBackedUp),
  };
}

/// Get the sentence the list of the cards says of the card of [state]: its state, then the reel it
/// is about, and when it is to be offloaded from a day before the followed one, which day.
///
/// [currentDate] is the date of the day followed, and [dayDates] the date of each shooting day by
/// id: a reel to offload that was opened the day before reads `yesterday`, an older one `an earlier
/// day`. A card still in its device that rings the alert ([isAlerting]) reads as to offload and
/// names the device it is in.
String ocptOnSetCardStateLineOf(
  Tr tr,
  OcptMediaCardState state, {
  required DateTime? currentDate,
  required Map<String, DateTime> dayDates,
  bool isAlerting = false,
}) {
  final reel = state.reel;
  if (reel == null) {
    return tr.onSetCardsReasonNeverUsed;
  }

  var place = ocptOnSetReelPlaceOf(tr, state.card.kind, reel.label);
  switch (state.status) {
    case OcptMediaCardStatus.reusable:
      return tr.onSetCardsReasonReusable;
    case OcptMediaCardStatus.toOffload:
      place = _ocptPlaceWithDay(tr, place, reel, currentDate, dayDates);
    case OcptMediaCardStatus.inDevice when isAlerting:
      place = _ocptPlaceWithDay(tr, place, reel, currentDate, dayDates);

      return tr.onSetCardsStateLine(
        '${tr.onSetCardsReasonToOffload}, ${ocptOnSetCardReasonOf(tr, state)}',
        place,
      );
    case OcptMediaCardStatus.singleCopy:
    case OcptMediaCardStatus.inDevice:
      break;
  }

  return tr.onSetCardsStateLine(ocptOnSetCardReasonOf(tr, state), place);
}

/// Get [place] followed by the day [reel] was opened on when that day is before the day followed.
String _ocptPlaceWithDay(
  Tr tr,
  String place,
  OcptMediaLoad reel,
  DateTime? currentDate,
  Map<String, DateTime> dayDates,
) {
  final dayId = reel.shootingDayId;
  final date = dayId == null ? null : dayDates[dayId];
  if (currentDate == null || date == null || !date.isBefore(currentDate)) {
    return place;
  }

  return ocptIsReelOfYesterday(reel, currentDate, dayDates)
      ? tr.onSetCardsPlaceYesterday(place)
      : tr.onSetCardsPlaceEarlier(place);
}

/// Get the sentence of the alert [alert]: the cards of yesterday, of a past day, or to offload
/// before leaving.
String ocptOnSetCardAlertTextOf(
  Tr tr,
  OcptMediaCardAlert alert, {
  required DateTime? currentDate,
  required Map<String, DateTime> dayDates,
}) {
  final count = alert.cardCount;

  return switch (alert.level) {
    OcptMediaCardAlertLevel.endOfDay => tr.onSetCardsAlertEndOfDay(count),
    OcptMediaCardAlertLevel.earlierDay =>
      currentDate != null && ocptIsMediaCardAlertFromYesterday(alert, currentDate, dayDates)
          ? tr.onSetCardsAlertYesterday(count)
          : tr.onSetCardsAlertEarlier(count),
  };
}

/// Get the phrase of the cards row of a trade: nothing declared, nothing to offload, how many are
/// to offload (and from which day when it is not today), or how many are on a single copy.
String ocptOnSetCardsSummaryTextOf(Tr tr, OcptMediaCardsSummary summary) {
  final count = summary.count;

  return switch (summary.level) {
    OcptMediaCardsSummaryLevel.none => tr.onSetCardsRowNone,
    OcptMediaCardsSummaryLevel.quiet => tr.onSetCardsRowQuiet,
    OcptMediaCardsSummaryLevel.singleCopy => tr.onSetCardsRowSingleCopy(count),
    OcptMediaCardsSummaryLevel.toOffload => switch (summary.age) {
      OcptMediaCardAge.yesterday => tr.onSetCardsRowYesterday(count),
      OcptMediaCardAge.earlier => tr.onSetCardsRowEarlier(count),
      null => tr.onSetCardsRowToOffload(count),
    },
  };
}
