// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_media_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_notes_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_photos_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_sound_only_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_tags_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_image_spec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sound_only_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_mic_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_day_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_slot_anchor_edge.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

import 'ocpt_result_expectations.dart';

/// Seeds the shooting schedule: three days, their slots, convocations and blocks.
Future<void> seedSchedule({
  required String boatSetId,
  required String cafeSetId,
  required Map<String, String> crewIds,
  required OcptProjectDatabase database,
  required OcptElementsService elementsService,
  required String projectFilePath,
  required String harbourId,
  required String pierSetId,
  required Map<String, String> roleIdByName,
  required List<String> sceneIds,
  required OcptScheduleService scheduleService,
  required String seaId,
  required Map<int, List<String>> shotsByScene,
}) async {
  // ------------------------------------------------------------------------------- the schedule

  /// The id of the slot [OcptScheduleService.createDay] minted with day [dayId].
  Future<String> firstSlotOf(String dayId) async {
    final rows =
        await (database.select(database.ocptShootingSlotsTable)
              ..where((row) => row.shootingDayId.equals(dayId))
              ..orderBy([(row) => OrderingTerm.asc(row.sortKey)]))
            .get();
    return rows.firstWhere((row) => !row.isDeleted).id;
  }

  /// Pins slot [slotId] to start at [minute] past its day's own midnight.
  Future<void> startAt(String slotId, int minute) => scheduleService
      .setSlotAnchor(
        database: database,
        slotId: slotId,
        edge: OcptShootingSlotAnchorEdge.start,
        minute: minute,
      )
      .valueOrFail;

  /// Convokes [positionIds] and [roleNames] on slot [slotId].
  Future<void> convoke(
    String slotId, {
    required List<String> positionIds,
    required List<String> roleNames,
  }) async {
    for (final positionId in positionIds) {
      await scheduleService
          .addSlotCrewMember(database: database, slotId: slotId, personId: crewIds[positionId]!)
          .maybeValueOrFail;
    }
    for (final roleName in roleNames) {
      await scheduleService
          .addSlotCastRole(database: database, slotId: slotId, roleId: roleIdByName[roleName]!)
          .maybeValueOrFail;
    }
  }

  /// Appends a milestone block of [kind] lasting [minutes] to slot [slotId].
  Future<void> milestone(
    String slotId,
    OcptShootingBlockKind kind,
    int minutes, {
    String label = "",
    String crewNote = "",
  }) async {
    final blockId = (await scheduleService
        .createBlock(
          database: database,
          slotId: slotId,
          kind: kind,
          label: label,
          durationMinutes: minutes,
        )
        .valueOrFail);
    if (crewNote.isNotEmpty) {
      await scheduleService
          .updateBlock(database: database, blockId: blockId, crewNote: Value(crewNote))
          .okOrFail;
    }
  }

  /// Places shot [shotId] on slot [slotId] for [minutes] of shooting time.
  Future<void> place(String slotId, String shotId, int minutes) async {
    final blockId = (await scheduleService
        .placeShot(database: database, slotId: slotId, shotId: shotId)
        .valueOrFail);
    await scheduleService
        .updateBlock(database: database, blockId: blockId, durationMinutes: Value(minutes))
        .okOrFail;
  }

  // Day 1 — the cafe in the morning, the pier in the afternoon.
  final day1 = (await scheduleService
      .createDay(database: database, date: DateTime(2026, 9, 15))
      .valueOrFail);
  await scheduleService
      .updateDay(
        database: database,
        dayId: day1,
        crewNote: const Value(
          "Unit base behind the fish market. The cafe opens to the public at 12:00 — everything "
          "inside is shot before that.",
        ),
        weatherNote: const Value("Rain until 09:00, clearing westerly 4."),
      )
      .okOrFail;
  final day1Cafe = await firstSlotOf(day1);
  await scheduleService
      .updateSlot(
        database: database,
        slotId: day1Cafe,
        label: const Value("Unit 1 — cafe"),
        locationId: Value(harbourId),
        setId: Value(cafeSetId),
        notes: const Value("Key holder: Mme Quéré, 06:30 on the terrace."),
      )
      .okOrFail;
  await startAt(day1Cafe, 7 * 60);
  await convoke(
    day1Cafe,
    positionIds: const [
      "director",
      "firstAssistantDirector",
      "directorOfPhotography",
      "scriptSupervisor",
      "soundEngineer",
      "gaffer",
      "makeupArtist",
      "productionManager",
    ],
    roleNames: const ["NORA", "OWNER"],
  );
  await scheduleService
      .addSlotGuest(
        database: database,
        slotId: day1Cafe,
        freeName: "Harbour master",
        reason: "Lends the quay, 08:00",
      )
      .maybeValueOrFail;
  await milestone(day1Cafe, OcptShootingBlockKind.preparation, 45, label: "Set up");
  await milestone(
    day1Cafe,
    OcptShootingBlockKind.hairMakeUp,
    45,
    crewNote: "Nora arrives wet — hair kept damp all morning.",
  );
  await place(day1Cafe, shotsByScene[0]![0], 60);
  await place(day1Cafe, shotsByScene[0]![1], 45);
  await milestone(day1Cafe, OcptShootingBlockKind.meal, 60, label: "Lunch");
  await place(day1Cafe, shotsByScene[0]![2], 40);
  await place(day1Cafe, shotsByScene[0]![3], 40);
  await milestone(day1Cafe, OcptShootingBlockKind.wrap, 30);

  // The first shot of the day is shot: two takes lost to a passing boat, the third one circled.
  final onSetService = OcptOnSetService(
    logger: const SilentLogger(),
    deviceId: scheduleService.deviceId,
  );
  final mediaService = OcptOnSetMediaService(
    logger: const SilentLogger(),
    deviceId: scheduleService.deviceId,
  );
  // The camera bodies: the rented one goes back tonight, the two others are the crew's own.
  Future<String> createBody(String name, OcptElementSourceKind sourceKind) => elementsService
      .createElement(
        database: database,
        name: name,
        category: OcptElementCategory.camera,
        sourceKind: sourceKind,
      )
      .valueOrFail;
  final rentedBodyId = await createBody("Alexa Mini LF", OcptElementSourceKind.rented);
  final ownBodyId = await createBody("Sony FX6", OcptElementSourceKind.owned);
  final spareBodyId = await createBody("Sony FX3", OcptElementSourceKind.owned);
  final today = DateTime.now();
  await elementsService
      .updateElement(
        database: database,
        elementId: rentedBodyId,
        returnDate: Value(DateTime(today.year, today.month, today.day)),
        returnMinute: const Value(23 * 60 + 30),
      )
      .okOrFail;

  final shotOfTheDay = shotsByScene[0]![0];
  final takeIds = <String>[];
  for (final (verdict, durationMs) in [
    (OcptTakeVerdict.noGood, 41000),
    (OcptTakeVerdict.noGood, 12000),
    (OcptTakeVerdict.good, 68000),
  ]) {
    // Takes recorded within the same millisecond would tie on their time.
    await Future<void>.delayed(const Duration(milliseconds: 2));
    final takeId = await onSetService
        .createTake(database: database, shotId: shotOfTheDay, shootingDayId: day1)
        .valueOrFail;
    takeIds.add(takeId);
    if (takeIds.length == 1) {
      // A second camera joins from the first take, so every following take proposes it too.
      await mediaService.createCamera(database: database, takeId: takeId, label: "B").okOrFail;
      final cameras = (await mediaService.loadMedia(database: database).valueOrFail).devices.where(
        (device) => device.kind == OcptRecordingDeviceKind.camera,
      );
      for (final (camera, bodyId, lens) in [
        (cameras.first, rentedBodyId, "35 mm"),
        (cameras.last, ownBodyId, "85 mm"),
      ]) {
        await mediaService
            .setCameraBody(
              database: database,
              takeId: takeId,
              deviceId: camera.id,
              elementId: bodyId,
            )
            .okOrFail;
        await mediaService
            .setLens(database: database, takeId: takeId, deviceId: camera.id, lens: lens)
            .okOrFail;
      }
    }
    if (takeIds.length == 3) {
      // Camera B changed body before the third take: the first two keep the one they were shot on.
      final devices = (await mediaService.loadMedia(database: database).valueOrFail).devices;
      await mediaService
          .setCameraBody(
            database: database,
            takeId: takeId,
            deviceId: devices
                .lastWhere((device) => device.kind == OcptRecordingDeviceKind.camera)
                .id,
            elementId: spareBodyId,
          )
          .okOrFail;
      // The magazine of camera A is full: the third take opens a new reel.
      final cameraA = devices.first;
      await mediaService
          .startNewReel(database: database, takeId: takeId, deviceId: cameraA.id, reelLabel: "A002")
          .okOrFail;
    }
    await onSetService
        .setTakeVerdict(database: database, takeId: takeId, verdict: verdict)
        .okOrFail;
    await onSetService
        .setTakeDuration(database: database, takeId: takeId, durationMs: durationMs)
        .okOrFail;
    if (verdict == OcptTakeVerdict.good) {
      await onSetService
          .setTakeCircled(database: database, takeId: takeId, isCircled: true)
          .okOrFail;
    }
  }

  // The crew checked the numbers up to the second take, and the cameras gave their opinion of the
  // third one: A is happy with it, B is not, which leaves the script supervisor's verdict alone.
  final media = await mediaService.loadMedia(database: database).valueOrFail;
  final cameras = media.devices
      .where((device) => device.kind == OcptRecordingDeviceKind.camera)
      .toList();
  final cameraA = cameras.first.id;
  final cameraB = cameras.last.id;
  final recorder = media.devices
      .firstWhere((device) => device.kind == OcptRecordingDeviceKind.soundRecorder)
      .id;
  await mediaService
      .verifyLine(database: database, takeId: takeIds[1], deviceId: cameraA)
      .valueOrFail;
  await mediaService
      .setVerdict(
        database: database,
        takeId: takeIds[2],
        deviceId: cameraA,
        verdict: OcptTakeVerdict.good,
      )
      .okOrFail;
  await mediaService
      .setVerdict(
        database: database,
        takeId: takeIds[2],
        deviceId: cameraB,
        verdict: OcptTakeVerdict.noGood,
      )
      .okOrFail;

  // The recorder, "Son", was born with the first take. It has three microphones: the boom and one
  // radio microphone on each of the first two roles of the cast.
  await mediaService
      .saveInput(
        database: database,
        recorderId: recorder,
        inputId: null,
        label: "Boom",
        kind: OcptMicKind.boom,
        roleId: null,
      )
      .okOrFail;
  for (final wearer in media.wearers.take(2)) {
    await mediaService
        .saveInput(
          database: database,
          recorderId: recorder,
          inputId: null,
          label: "HF ${wearer.name}",
          kind: OcptMicKind.lavalier,
          roleId: wearer.roleId,
        )
        .okOrFail;
  }
  await mediaService
      .setVerdict(
        database: database,
        takeId: takeIds[2],
        deviceId: recorder,
        verdict: OcptTakeVerdict.good,
      )
      .okOrFail;

  // The script supervisor noted the three takes: the first two are false starts, the second
  // one also lost a line of the text said by the first wearer of a microphone, and the circled one
  // is the one to keep.
  final tagsService = OcptOnSetTagsService(
    logger: const SilentLogger(),
    deviceId: scheduleService.deviceId,
  );
  OcptTakeTagChoice phrase(String key) => OcptTakeTagChoice.phrase(ocptTakeTagPhraseOf(key)!);
  await tagsService
      .addTag(database: database, takeId: takeIds[0], choice: phrase(ocptFalseStartPhraseKey))
      .okOrFail;
  await tagsService
      .addTag(database: database, takeId: takeIds[1], choice: phrase(ocptFalseStartPhraseKey))
      .okOrFail;
  await tagsService
      .addTag(
        database: database,
        takeId: takeIds[1],
        choice: phrase('textChanged'),
        roleId: media.wearers.first.roleId,
      )
      .okOrFail;
  await tagsService
      .addTag(database: database, takeId: takeIds[2], choice: phrase('preferred'))
      .okOrFail;
  await tagsService
      .addTag(
        database: database,
        takeId: takeIds[2],
        choice: OcptTakeTagChoice.typed('Boat in the back'),
      )
      .okOrFail;

  // The script supervisor's continuity notes: one on the whole sequence, two on its shots (one of
  // them naming the character it is about), under two different topics.
  final notesService = OcptOnSetNotesService(
    logger: const SilentLogger(),
    deviceId: scheduleService.deviceId,
  );
  await notesService
      .createNote(
        database: database,
        sceneId: sceneIds[0],
        topic: OcptOnSetTopic.setDressing,
        body: "Nets hang on the left of the pier",
      )
      .okOrFail;
  await notesService
      .createNote(
        database: database,
        shotId: shotOfTheDay,
        topic: OcptOnSetTopic.props,
        roleId: media.wearers.first.roleId,
        body: "Rope held in the right hand",
      )
      .okOrFail;
  await notesService
      .createNote(
        database: database,
        shotId: shotsByScene[0]![1],
        topic: OcptOnSetTopic.costume,
        body: "Jacket open, collar up",
      )
      .okOrFail;

  // Three continuity photos, small generated JPEGs written beside the project file the way the app
  // writes the ones it takes: one on the whole sequence, two on the shot being shot.
  final assetsService = OcptAssetsService(
    logger: const SilentLogger(),
    deviceId: scheduleService.deviceId,
  );
  final photosService = OcptOnSetPhotosService(
    logger: const SilentLogger(),
    deviceId: scheduleService.deviceId,
    assetsService: assetsService,
  );
  Future<void> addPhoto({
    String? sceneId,
    String? shotId,
    required OcptOnSetTopic topic,
    String? roleId,
    required String caption,
    required int red,
    required int green,
    required int blue,
  }) async {
    final image = img.Image(width: 1600, height: 1200);
    img.fill(image, color: img.ColorRgb8(red, green, blue));
    final encoded = ocptEncodeOwnedImage(
      Uint8List.fromList(img.encodeJpg(image, quality: 80)),
      alreadyReduced: true,
      spec: OcptOwnedImageSpec.onSetPhoto,
    )!;
    await photosService
        .addPhoto(
          database: database,
          projectFilePath: projectFilePath,
          photo: encoded,
          sceneId: sceneId,
          shotId: shotId,
          topic: topic,
          roleId: roleId,
          caption: caption,
        )
        .maybeValueOrFail;
  }

  await addPhoto(
    sceneId: sceneIds[0],
    topic: OcptOnSetTopic.setDressing,
    caption: "Nets on the pier",
    red: 70,
    green: 110,
    blue: 150,
  );
  await addPhoto(
    shotId: shotOfTheDay,
    topic: OcptOnSetTopic.props,
    roleId: media.wearers.first.roleId,
    caption: "Rope, right hand",
    red: 150,
    green: 120,
    blue: 70,
  );
  await addPhoto(
    shotId: shotOfTheDay,
    topic: OcptOnSetTopic.costume,
    caption: "Jacket, collar up",
    red: 60,
    green: 60,
    blue: 80,
  );

  // A second shot of the day is shot without sound: its take has no line of the recorder, so the
  // recorder's counter stays where it was.
  await Future<void>.delayed(const Duration(milliseconds: 2));
  final mosTakeId = await onSetService
      .createTake(database: database, shotId: shotsByScene[0]![1], shootingDayId: day1)
      .valueOrFail;
  await mediaService
      .setTakeHasSound(database: database, takeId: mosTakeId, hasSound: false, slateCode: "")
      .okOrFail;

  // A shot the crew added during the shoot: it takes over the shot of the day, waits right after it
  // in the day and carries the flag the shot list lists until somebody completes it.
  await onSetService
      .createShotOnSet(
        database: database,
        sceneId: sceneIds[0],
        dayId: day1,
        afterShotId: shotOfTheDay,
        takeOverShotId: shotOfTheDay,
      )
      .maybeValueOrFail;

  // Two sounds improvised on set: an ambience of the pier, recorded between set-ups and attached
  // to its set, and a line the actors repeated without the camera, attached to the shot of the day.
  final soundOnlyService = OcptOnSetSoundOnlyService(
    logger: const SilentLogger(),
    deviceId: scheduleService.deviceId,
  );
  await Future<void>.delayed(const Duration(milliseconds: 2));
  final ambienceId = await soundOnlyService
      .createSoundOnly(
        database: database,
        shootingDayId: day1,
        kind: OcptSoundOnlyKind.ambience,
        attachments: OcptSoundOnlyAttachments(setId: pierSetId),
      )
      .valueOrFail;
  await soundOnlyService
      .setLabel(database: database, takeId: ambienceId, label: "Gulls and rigging")
      .okOrFail;
  await onSetService
      .setTakeDuration(database: database, takeId: ambienceId, durationMs: 62000)
      .okOrFail;
  await Future<void>.delayed(const Duration(milliseconds: 2));
  final linesId = await soundOnlyService
      .createSoundOnly(
        database: database,
        shootingDayId: day1,
        kind: OcptSoundOnlyKind.wildLines,
        attachments: OcptSoundOnlyAttachments(shotId: shotOfTheDay),
      )
      .valueOrFail;
  await onSetService
      .setTakeVerdict(database: database, takeId: linesId, verdict: OcptTakeVerdict.good)
      .okOrFail;
  await onSetService
      .setTakeDuration(database: database, takeId: linesId, durationMs: 18000)
      .okOrFail;

  final day1Pier = (await scheduleService
      .createSlot(
        database: database,
        shootingDayId: day1,
        anchorMinute: 13 * 60 + 30,
        label: "Unit 2 — pier",
        locationId: harbourId,
        setId: pierSetId,
        notes: "Planks are slick — grip lays matting before anybody walks out.",
      )
      .valueOrFail);
  await convoke(
    day1Pier,
    positionIds: const [
      "director",
      "firstAssistantDirector",
      "directorOfPhotography",
      "gaffer",
      "productionManager",
    ],
    roleNames: const ["NORA", "MARTIN"],
  );
  await milestone(day1Pier, OcptShootingBlockKind.travel, 20, label: "To the pier");
  await milestone(day1Pier, OcptShootingBlockKind.preparation, 40, label: "Crane set up");
  await place(day1Pier, shotsByScene[2]![0], 75);
  await place(day1Pier, shotsByScene[2]![1], 50);
  await milestone(day1Pier, OcptShootingBlockKind.wrap, 30);

  await scheduleService
      .createDayEvent(
        database: database,
        dayId: day1,
        minute: 17 * 60,
        label: "Fish auction — the quay fills up",
      )
      .maybeValueOrFail;

  // Day 2 — the rest of the cafe, then the end of the pier.
  final day2 = (await scheduleService
      .createDay(database: database, date: DateTime(2026, 9, 16))
      .valueOrFail);
  await scheduleService
      .updateDay(
        database: database,
        dayId: day2,
        weatherNote: const Value("Overcast, southerly 3, no rain expected."),
      )
      .okOrFail;
  final day2Cafe = await firstSlotOf(day2);
  await scheduleService
      .updateSlot(
        database: database,
        slotId: day2Cafe,
        label: const Value("Unit 1 — cafe"),
        locationId: Value(harbourId),
        setId: Value(cafeSetId),
      )
      .okOrFail;
  await startAt(day2Cafe, 8 * 60);
  await convoke(
    day2Cafe,
    positionIds: const [
      "director",
      "firstAssistantDirector",
      "directorOfPhotography",
      "scriptSupervisor",
      "soundEngineer",
      "makeupArtist",
    ],
    roleNames: const ["NORA", "OWNER"],
  );
  await milestone(day2Cafe, OcptShootingBlockKind.preparation, 40, label: "Set up");
  await place(day2Cafe, shotsByScene[1]![0], 50);
  await place(day2Cafe, shotsByScene[1]![1], 40);
  await milestone(day2Cafe, OcptShootingBlockKind.meal, 60, label: "Lunch");
  await milestone(day2Cafe, OcptShootingBlockKind.wrap, 30);

  final day2Pier = (await scheduleService
      .createSlot(
        database: database,
        shootingDayId: day2,
        anchorMinute: 14 * 60,
        label: "Unit 2 — pier",
        locationId: harbourId,
        setId: pierSetId,
      )
      .valueOrFail);
  await convoke(
    day2Pier,
    positionIds: const [
      "director",
      "firstAssistantDirector",
      "directorOfPhotography",
      "gaffer",
      "soundEngineer",
    ],
    roleNames: const ["NORA", "MARTIN"],
  );
  await milestone(day2Pier, OcptShootingBlockKind.travel, 20, label: "To the pier");
  await place(day2Pier, shotsByScene[2]![2], 45);
  await place(day2Pier, shotsByScene[2]![3], 60);
  await milestone(day2Pier, OcptShootingBlockKind.wrap, 30);

  // Day 3 — at sea, one unit, an early call and a hold for the sequence not yet shot-listed.
  final day3 = (await scheduleService
      .createDay(database: database, date: DateTime(2026, 9, 17))
      .valueOrFail);
  await scheduleService
      .updateDay(
        database: database,
        dayId: day3,
        status: const Value(OcptShootingDayStatus.planned),
        crewNote: const Value("Skipper decides at 05:00 whether the bay is workable."),
        weatherNote: const Value("Swell 1.5 m falling, westerly 3."),
      )
      .okOrFail;
  final day3Sea = await firstSlotOf(day3);
  await scheduleService
      .updateSlot(
        database: database,
        slotId: day3Sea,
        label: const Value("Unit 1 — at sea"),
        locationId: Value(seaId),
        setId: Value(boatSetId),
        notes: const Value("Six on board, no more. Everything else stays on the quay."),
      )
      .okOrFail;
  await startAt(day3Sea, 6 * 60);
  await convoke(
    day3Sea,
    positionIds: const [
      "director",
      "firstAssistantDirector",
      "directorOfPhotography",
      "soundEngineer",
      "productionManager",
    ],
    roleNames: const ["NORA", "MARTIN"],
  );
  await milestone(day3Sea, OcptShootingBlockKind.preparation, 45, label: "Load the boat");
  await milestone(day3Sea, OcptShootingBlockKind.travel, 40, label: "Out to the bay");
  await place(day3Sea, shotsByScene[3]![0], 70);
  await place(day3Sea, shotsByScene[3]![1], 50);
  await milestone(day3Sea, OcptShootingBlockKind.meal, 45, label: "On board");
  final holdId = (await scheduleService
      .createBlock(
        database: database,
        slotId: day3Sea,
        kind: OcptShootingBlockKind.hold,
        sceneId: sceneIds[3],
        label: "Kept for the end of the sequence",
        durationMinutes: 60,
      )
      .valueOrFail);
  expect(holdId, isNotEmpty);
  await milestone(day3Sea, OcptShootingBlockKind.travel, 40, label: "Back in");
  await milestone(day3Sea, OcptShootingBlockKind.wrap, 30);
}
