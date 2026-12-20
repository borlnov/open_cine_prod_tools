// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day_block.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_slot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_shooting_slot_timeline.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_shooting_timeline_entry.dart';
import 'package:open_cine_prod_tools/types/ocpt_image_rights_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_day_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_slot_anchor_edge.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';

/// The id of the one slot the drawings are about.
const String ocptScheduleHelpSlotId = "help-slot";

/// The id of the other slot of the day, which a block may be moved to.
const String ocptScheduleHelpOtherSlotId = "help-other-slot";

/// The id of the shot the drawings place.
const String ocptScheduleHelpShotId = "help-shot";

/// The minute of the day the sample slot starts at: eight o'clock.
const int ocptScheduleHelpStartMinute = 480;

/// Make the sample shooting day, the first of the shoot.
OcptShootingDay ocptScheduleHelpDay() => OcptShootingDay(
  id: "help-day",
  date: DateTime(2026, 9, 14),
  dayNumber: 1,
  status: OcptShootingDayStatus.planned,
  crewNote: "",
  weatherNote: "",
  notes: "",
);

/// Make the sample slot, whose start is the fixed edge, named as the text of [tr] words it.
OcptShootingSlot ocptScheduleHelpSlot(Tr tr) => OcptShootingSlot(
  id: ocptScheduleHelpSlotId,
  shootingDayId: "help-day",
  label: tr.scheduleHelpSampleSlot,
  locationId: null,
  setId: null,
  anchorEdge: OcptShootingSlotAnchorEdge.start,
  anchorMinute: ocptScheduleHelpStartMinute,
  anchorSlotId: null,
  notes: "",
  crew: const [],
  cast: const [],
  guests: const [],
);

/// Make the sample shot of the slot, as the text of [tr] words it.
OcptShot ocptScheduleHelpShot(Tr tr) => OcptShot(
  id: ocptScheduleHelpShotId,
  screenplayId: "help",
  sceneId: "help-scene",
  orphanedHeading: null,
  position: 1,
  shotSize: tr.scheduleHelpSampleShotSize,
  abbreviation: "",
  framing: "",
  cameraMove: "",
  lens: "",
  recordingFormat: "",
  estimatedDurationMs: null,
  shootingDay: null,
  plannedTakes: null,
  sound: "",
  status: OcptShotStatus.toShoot,
  difficultySet: 1,
  difficultyCamera: 1,
  difficultyActing: 1,
  difficultySound: 1,
  notes: "",
  locationNotes: "",
  needsCheck: false,
  checkReason: null,
  characters: const [],
  coverageRanges: const [],
  code: "2/1",
  averageDifficulty: 1,
);

/// Make a block of the sample slot, of [kind] and pinned at [anchorMinute] when given.
OcptShootingDayBlock ocptScheduleHelpBlock({
  required String id,
  required OcptShootingBlockKind kind,
  int? anchorMinute,
}) => OcptShootingDayBlock(
  id: id,
  shootingDayId: "help-day",
  slotId: ocptScheduleHelpSlotId,
  kind: kind,
  shotId: kind == OcptShootingBlockKind.shot ? ocptScheduleHelpShotId : null,
  sceneId: null,
  candidates: const [],
  label: "",
  durationMinutes: null,
  anchorMinute: anchorMinute,
  notes: "",
  crewNote: "",
);

/// Make the timeline of the sample slot: [firstMinutes] for its first block, from the fixed start,
/// then [secondMinutes] for the second.
OcptShootingSlotTimeline ocptScheduleHelpTimeline({
  required String firstId,
  required int firstMinutes,
  required String secondId,
  required int secondMinutes,
}) {
  const start = ocptScheduleHelpStartMinute;

  return OcptShootingSlotTimeline(
    entries: [
      OcptShootingTimelineEntry(
        blockId: firstId,
        startMinute: start,
        endMinute: start + firstMinutes,
        durationMinutes: firstMinutes,
      ),
      OcptShootingTimelineEntry(
        blockId: secondId,
        startMinute: start + firstMinutes,
        endMinute: start + firstMinutes + secondMinutes,
        durationMinutes: secondMinutes,
      ),
    ],
    overruns: const [],
    startMinute: start,
    endMinute: start + firstMinutes + secondMinutes,
  );
}

/// Make the sample person, as the text of [tr] names them.
OcptPerson ocptScheduleHelpPerson(Tr tr) => OcptPerson(
  id: "help-person",
  firstName: tr.scheduleHelpSamplePerson,
  lastName: "",
  email: "",
  phone: "",
  addressLine1: "",
  addressLine2: "",
  postalCode: "",
  city: "",
  region: "",
  country: "",
  colorIndex: 0,
  birthDate: null,
  minorNotes: "",
  maxDailyPresenceMinutes: null,
  isTransportAutonomous: null,
  accommodationNotes: "",
  travelNotes: "",
  dietaryNotes: "",
  allergies: "",
  measurementHeight: "",
  measurementChest: "",
  measurementWaist: "",
  measurementHips: "",
  sizeTop: "",
  sizeBottom: "",
  sizeShoes: "",
  hmcNotes: "",
  imageRightsStatus: OcptImageRightsStatus.notApplicable,
  imageRightsDate: null,
  imageRightsAssetId: null,
  photoAssetId: null,
  photo: null,
  imageRightsDocument: null,
  notes: "",
  commuteKmMilli: null,
  mileageRateId: null,
  positions: const [],
  skills: const [],
  unavailabilities: const [],
);
