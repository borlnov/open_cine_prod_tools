// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_episode.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_note.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_photo.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_places.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/ocpt_schedule_plan_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_schedule_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_script_report_labels.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day_block.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_slot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_list_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_tag.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_source.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_wording.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_day_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_slot_anchor_edge.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_check_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// The words the tests build a report with.
const reportWording = OcptScriptReportWording(
  dayTagPrefix: "J",
  soundOnlyWord: "Son seul",
  tagTextById: {
    "tag-blur": "Flou",
    "tag-fs": "Faux départ",
    "tag-inc": "Incomplète",
    "tag-mic": "Frottement micro · HF Marc",
  },
);

/// Build a shot called [id], coded [code] (`2/3`, or `2/S1` for a sound-only shot) in the sequence
/// [sceneId].
OcptShot reportShot(
  String id, {
  String code = "1/1",
  String? sceneId = "scene-1",
  OcptShotStatus status = OcptShotStatus.toShoot,
  OcptSoundOnlyKind? soundOnlyKind,
  bool isMos = false,
  String lens = "",
  int? estimatedMs,
  String framing = "",
  String shotSize = "Wide",
  int position = 0,
  bool isAddedOnSet = false,
}) => OcptShot(
  id: id,
  screenplayId: "ep-1",
  sceneId: sceneId,
  orphanedHeading: sceneId == null ? "OLD HEADING" : null,
  position: position,
  shotSize: shotSize,
  abbreviation: "",
  framing: framing,
  cameraMove: "",
  lens: lens,
  recordingFormat: "",
  estimatedDurationMs: estimatedMs,
  shootingDay: null,
  plannedTakes: null,
  sound: "",
  status: status,
  difficultySet: 1,
  difficultyCamera: 1,
  difficultyActing: 1,
  difficultySound: 1,
  isMos: isMos,
  soundOnlyKind: soundOnlyKind,
  notes: "",
  locationNotes: "",
  needsCheck: isAddedOnSet,
  checkReason: isAddedOnSet ? OcptShotCheckReason.addedOnSet : null,
  characters: const [],
  coverageRanges: const [],
  code: code,
  averageDifficulty: 1,
);

/// Build the sequence [sceneId], numbered [number], of [shots].
OcptSceneShotSequence reportSequence(
  String sceneId,
  String number,
  List<OcptShot> shots, {
  String heading = "INT. KITCHEN - DAY",
}) => OcptSceneShotSequence(
  sceneId: sceneId,
  heading: heading,
  sceneNumber: null,
  displaySceneNumber: number,
  charStart: 0,
  charEnd: 0,
  shots: shots,
);

/// Build the shooting day [id] numbered [number], dated in March 2026.
OcptShootingDay reportDay(String id, int number) => OcptShootingDay(
  id: id,
  date: DateTime(2026, 3, number),
  dayNumber: number,
  status: OcptShootingDayStatus.planned,
  crewNote: "",
  weatherNote: "",
  notes: "",
);

/// Build the take [number] of [shotId], made on [dayId] at [minute] minutes past 9 o'clock.
OcptTake reportTake(
  String shotId,
  int number, {
  String dayId = "day-1",
  int minute = 0,
  OcptTakeVerdict verdict = OcptTakeVerdict.undecided,
  bool isCircled = false,
  bool isMos = false,
  int? durationMs,
  String? id,
  OcptTakeKind kind = OcptTakeKind.picture,
}) => OcptTake(
  id: id ?? "$shotId-t$number",
  kind: kind,
  soundOnlyKind: kind == OcptTakeKind.soundOnly ? OcptSoundOnlyKind.ambience : null,
  shotId: shotId,
  takeNumber: number,
  shootingDayId: dayId,
  verdict: verdict,
  isCircled: isCircled,
  isMos: isMos,
  durationMs: durationMs,
  recordedAt: DateTime(2026, 3, 1, 9, minute),
);

/// Build the sound-only take improvised on set, numbered [number], of the nature [kind].
OcptTake reportImprovised(
  int number, {
  String dayId = "day-1",
  int minute = 0,
  OcptSoundOnlyKind kind = OcptSoundOnlyKind.wildLines,
  String? shotId,
  List<String> sceneIds = const [],
  String label = "",
  String? locationId,
  String? setId,
  OcptTakeVerdict verdict = OcptTakeVerdict.undecided,
  bool isCircled = false,
  int? durationMs,
}) => OcptTake(
  id: "sound-$dayId-$number",
  kind: OcptTakeKind.soundOnly,
  soundOnlyKind: kind,
  shotId: shotId,
  locationId: locationId,
  setId: setId,
  label: label,
  sceneIds: sceneIds,
  takeNumber: number,
  shootingDayId: dayId,
  verdict: verdict,
  isCircled: isCircled,
  isMos: false,
  durationMs: durationMs,
  recordedAt: DateTime(2026, 3, 1, 9, minute),
);

/// Build the camera or the recorder [id].
OcptRecordingDevice reportDevice(String id, OcptRecordingDeviceKind kind) => OcptRecordingDevice(
  id: id,
  kind: kind,
  label: id.toUpperCase(),
  numbering: OcptFileNumbering.sequential,
  sortKey: id,
);

/// Build the reel [label] of the device [deviceId].
OcptMediaLoad reportLoad(
  String label,
  String deviceId, {
  String? cardId,
  DateTime? offloadedAt,
  int backupCount = 0,
  int mountedMinute = 0,
}) => OcptMediaLoad(
  id: "load-$label",
  deviceId: deviceId,
  label: label,
  mountedAt: DateTime(2026, 3, 1, 8, mountedMinute),
  cardId: cardId,
  offloadedAt: offloadedAt,
  backupCount: backupCount,
);

/// Build what [deviceId] recorded of [takeId].
OcptTakeMedia reportLine(
  String takeId,
  String deviceId,
  String number, {
  String? loadId,
  String lens = "",
  bool isVerified = true,
  OcptTakeVerdict verdict = OcptTakeVerdict.undecided,
}) => OcptTakeMedia(
  id: "$takeId-$deviceId",
  takeId: takeId,
  deviceId: deviceId,
  loadId: loadId,
  fileNumber: number,
  lens: lens,
  elementId: null,
  isVerified: isVerified,
  verdict: verdict,
);

/// Build the tag [id] on [takeId].
OcptTakeTag reportTag(String id, String takeId, {String phraseKey = ""}) => OcptTakeTag(
  id: id,
  takeId: takeId,
  phraseKey: phraseKey,
  label: "",
  family: OcptTakeTagFamily.form,
  roleId: null,
  deviceId: null,
  inputId: null,
  createdAt: DateTime(2026),
  sortKey: id,
);

/// Build the continuity note [body] about the shot [shotId] or the sequence [sceneId].
OcptOnSetNote reportNote(
  String body, {
  String? shotId,
  String? sceneId,
  OcptOnSetTopic topic = OcptOnSetTopic.dialogue,
}) => OcptOnSetNote(
  id: "note-$body",
  sceneId: sceneId,
  shotId: shotId,
  topic: topic,
  roleId: null,
  body: body,
  createdAt: DateTime(2026),
  sortKey: body,
);

/// Build the photo of [takeId].
OcptOnSetPhoto reportPhoto(String id, String takeId) => OcptOnSetPhoto(
  id: id,
  sceneId: null,
  shotId: null,
  takeId: takeId,
  roleId: null,
  topic: OcptOnSetTopic.continuity,
  label: "",
  path: "a.jpg",
  contentDigest: null,
  thumbnailDigest: null,
  byteLength: null,
  addedAt: DateTime(2026),
  sortKey: id,
);

/// Build the source of a report: [days] in schedule order, each placing the shots [placed] names in
/// running order (at the set [setIdByDay] names), over the shot lists [episodes] (each a list of
/// sequences).
OcptScriptReportSource reportSource({
  required List<OcptShootingDay> days,
  required List<List<OcptSceneShotSequence>> episodes,
  Map<String, List<String>> placed = const {},
  Map<String, String> setIdByDay = const {},
  List<OcptTake> takes = const [],
  List<OcptTake> improvised = const [],
  List<OcptRecordingDevice> devices = const [],
  List<OcptMediaLoad> loads = const [],
  List<OcptTakeMedia> lines = const [],
  List<OcptMediaCard> cards = const [],
  bool tracksMediaOffload = false,
  List<OcptTakeTag> tags = const [],
  List<OcptOnSetNote> notes = const [],
  List<OcptOnSetPhoto> photos = const [],
  OcptOnSetPlaces places = OcptOnSetPlaces.empty,
}) {
  final slots = {
    for (final day in days)
      day.id: [
        OcptShootingSlot(
          id: "slot-${day.id}",
          shootingDayId: day.id,
          label: "",
          locationId: null,
          setId: setIdByDay[day.id],
          anchorEdge: OcptShootingSlotAnchorEdge.start,
          anchorMinute: 8 * 60,
          anchorSlotId: null,
          notes: "",
          crew: const [],
          cast: const [],
          guests: const [],
        ),
      ],
  };
  final blocks = {
    for (final day in days)
      day.id: [
        for (final shotId in placed[day.id] ?? const <String>[])
          OcptShootingDayBlock(
            id: "block-${day.id}-$shotId",
            shootingDayId: day.id,
            slotId: "slot-${day.id}",
            kind: OcptShootingBlockKind.shot,
            shotId: shotId,
            sceneId: null,
            candidates: const [],
            label: "",
            durationMinutes: 30,
            anchorMinute: null,
            notes: "",
            crewNote: "",
          ),
      ],
  };
  final shotLists = [
    for (final (index, sequences) in episodes.indexed)
      OcptShotListSnapshot.build(screenplayId: "ep-${index + 1}", sequences: sequences),
  ];
  final plan = OcptSchedulePlanSnapshot.build(
    schedule: OcptScheduleSnapshot.build(
      days: days,
      slotsByDayId: slots,
      blocksByDayId: blocks,
      eventsByDayId: const {},
    ),
    shotLists: shotLists,
    episodes: [
      for (final (index, _) in episodes.indexed)
        OcptEpisode(id: "ep-${index + 1}", number: index + 1, title: ""),
    ],
    locations: const [],
    roles: const [],
    people: const [],
    elements: const [],
    minimumRestMinutes: null,
  );
  final takesByShotId = <String, List<OcptTake>>{};
  for (final take in takes) {
    takesByShotId.putIfAbsent(take.shotId!, () => []).add(take);
  }
  for (final list in takesByShotId.values) {
    list.sort((a, b) => a.takeNumber.compareTo(b.takeNumber));
  }

  return OcptScriptReportSource(
    plan: plan,
    takesByShotId: takesByShotId,
    soundOnlyTakes: improvised,
    tags: tags,
    media: OcptOnSetMedia(
      devices: devices,
      loads: loads,
      lines: lines,
      cards: cards,
      tracksMediaOffload: tracksMediaOffload,
    ),
    notes: notes,
    photos: photos,
    places: places,
  );
}

/// The words the document is rendered with: each one is its own field name, which no assertion
/// reads since a content stream holds glyph indices and not readable characters.
final reportLabels = OcptScriptReportLabels(
  fileNameSuffix: "script report",
  documentTitle: "Script report",
  versionLabel: "Version",
  dayTagPrefix: "D",
  headerNumber: "headerNumber",
  headerTime: "headerTime",
  headerLength: "headerLength",
  headerScript: "headerScript",
  headerDay: "headerDay",
  headerNotes: "headerNotes",
  wordGood: "G",
  wordNoGood: "NG",
  wordPartial: "PG",
  legendCircled: "legendCircled",
  legendVerdict: "legendVerdict",
  legendUnverified: "legendUnverified",
  legendNoSound: "legendNoSound",
  wordNoSound: "no sound",
  wordAddedOnSet: "wordAddedOnSet",
  wordRetaken: "wordRetaken",
  wordContinued: "wordContinued",
  wordUseful: "wordUseful",
  wordPlanned: "wordPlanned",
  wordSequence: "wordSequence",
  wordShot: "wordShot",
  wordLocation: "wordLocation",
  wordSet: "wordSet",
  wordReel: "wordReel",
  wordFolder: "wordFolder",
  wordNotAttached: "wordNotAttached",
  partScriptOrder: "partScriptOrder",
  partShootingOrder: "partShootingOrder",
  headingContinuity: "headingContinuity",
  headingClosing: "headingClosing",
  soundHeaderTake: "soundHeaderTake",
  soundHeaderNature: "soundHeaderNature",
  soundHeaderLabel: "soundHeaderLabel",
  soundHeaderAttachment: "soundHeaderAttachment",
  soundHeaderFile: "soundHeaderFile",
  summaryFirstTake: "summaryFirstTake",
  summaryLastTake: "summaryLastTake",
  summaryShotsShot: "summaryShotsShot",
  summaryShotsRetaken: "summaryShotsRetaken",
  summaryShotsToRedo: "summaryShotsToRedo",
  summaryShotsStarted: "summaryShotsStarted",
  summaryPlannedNotShot: "summaryPlannedNotShot",
  summarySequencesFinished: "summarySequencesFinished",
  summarySequencesStarted: "summarySequencesStarted",
  summaryUsefulTime: "summaryUsefulTime",
  summaryTakes: "summaryTakes",
  summaryFalseStarts: "summaryFalseStarts",
  summaryIncompletes: "summaryIncompletes",
  summarySoundOnly: "summarySoundOnly",
  summaryAddedOnSet: "summaryAddedOnSet",
  summaryUnverified: "summaryUnverified",
  reelInDevice: "reelInDevice",
  reelToOffload: "reelToOffload",
  reelOffloaded: "reelOffloaded",
  emptyDayNote: "emptyDayNote",
  emptyDocumentNote: "emptyDocumentNote",
  photosLabel: (count) => "$count photos",
  reelCopiesLabel: (count) => "offloaded $count",
  reelAlertLabel: (count) => "$count to offload",
  dateLabel: (date) => "${date.day}/${date.month}",
  soundOnlyKindLabels: {for (final kind in OcptSoundOnlyKind.values) kind: kind.name},
  topicLabels: const {},
  statusLabels: {for (final status in OcptShotStatus.values) status: status.name},
);
