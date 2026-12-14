// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_media_cards_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_media_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_media_card_rules.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';

import '../../../ocpt_result_expectations.dart';

/// Run the tests of a card changed between two takes, and of the reel the next take goes on with
/// once a card was mounted.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  Future<String> deviceId() async => "device-a";

  final cards = OcptOnSetMediaCardsService(logger: const SilentLogger(), deviceId: deviceId);
  final media = OcptOnSetMediaService(logger: const SilentLogger(), deviceId: deviceId);
  final onSet = OcptOnSetService(logger: const SilentLogger(), deviceId: deviceId);
  final schedule = OcptScheduleService(logger: const SilentLogger(), deviceId: deviceId);

  late OcptProjectDatabase database;
  late String dayId;

  setUp(() async {
    database = OcptProjectDatabase.memory();
    await database
        .into(database.ocptScreenplaysTable)
        .insert(
          OcptScreenplaysTableCompanion.insert(
            id: "screenplay-1",
            title: "Draft",
            updatedAt: DateTime.now(),
          ),
        );
    await database
        .into(database.ocptShotsTable)
        .insert(
          OcptShotsTableCompanion.insert(id: "shot-1", screenplayId: "screenplay-1", position: 0),
        );
    dayId = await schedule.createDay(database: database, date: DateTime(2026, 8, 10)).valueOrFail;
  });

  tearDown(() async {
    await database.close();
  });

  Future<String> recordTake({String? onDayId}) async {
    final id = await onSet
        .createTake(
          database: database,
          shotId: "shot-1",
          shootingDayId: onDayId ?? dayId,
          slateCode: "1",
        )
        .valueOrFail;
    await Future<void>.delayed(const Duration(milliseconds: 2));

    return id;
  }

  Future<OcptOnSetMedia> read() => media.loadMedia(database: database).valueOrFail;

  OcptRecordingDevice deviceOfKind(OcptOnSetMedia state, OcptRecordingDeviceKind kind) =>
      state.devices.firstWhere((device) => device.kind == kind);

  OcptMediaLoad reelLabelled(OcptOnSetMedia state, String deviceId, String label) =>
      state.loads.firstWhere((load) => load.deviceId == deviceId && load.label == label);

  Future<String> declare(String label, {OcptRecordingDeviceKind? kind}) async {
    await cards
        .createCard(database: database, kind: kind ?? OcptRecordingDeviceKind.camera, label: label)
        .okOrFail;

    return (await read()).cards.firstWhere((card) => card.label == label).id;
  }

  Future<int> stampCount() async =>
      (await database.select(database.ocptRowFieldVersionsTable).get()).length;

  group("a card put in a device with no take", () {
    test("is set on the current reel, replacing the card it had, and no line moves", () async {
      final take = await recordTake();
      final first = await declare("Carte 1");
      final second = await declare("Carte 2");
      final camera = deviceOfKind(await read(), OcptRecordingDeviceKind.camera);
      final before = (await read()).lineOf(take, camera.id)!;
      await cards
          .putCardInDevice(
            database: database,
            takeId: take,
            deviceId: camera.id,
            cardId: first,
            reelLabel: "A001",
          )
          .okOrFail;

      await cards
          .putCardInDevice(
            database: database,
            takeId: null,
            deviceId: camera.id,
            cardId: second,
            reelLabel: "A001",
          )
          .okOrFail;

      final state = await read();
      expect(reelLabelled(state, camera.id, "A001").cardId, second);
      expect(state.lineOf(take, camera.id), before);
      expect(state.loads.where((load) => load.deviceId == camera.id), hasLength(1));
    });

    test("no card removes the one of the current reel, and nothing else", () async {
      final take = await recordTake();
      final id = await declare("Carte 1");
      final camera = deviceOfKind(await read(), OcptRecordingDeviceKind.camera);
      await cards
          .putCardInDevice(
            database: database,
            takeId: take,
            deviceId: camera.id,
            cardId: id,
            reelLabel: "A001",
          )
          .okOrFail;

      await cards
          .putCardInDevice(
            database: database,
            takeId: null,
            deviceId: camera.id,
            cardId: null,
            reelLabel: "A001",
          )
          .okOrFail;

      final state = await read();
      expect(reelLabelled(state, camera.id, "A001").cardId, isNull);
      final stamps = await stampCount();
      await cards
          .putCardInDevice(
            database: database,
            takeId: null,
            deviceId: camera.id,
            cardId: null,
            reelLabel: "A001",
          )
          .okOrFail;
      expect(await stampCount(), stamps);
    });

    test("opens another reel with the card, with no day, and moves no line", () async {
      final take = await recordTake();
      final id = await declare("Carte 2");
      final camera = deviceOfKind(await read(), OcptRecordingDeviceKind.camera);
      final before = (await read()).lineOf(take, camera.id)!;

      await cards
          .putCardInDevice(
            database: database,
            takeId: null,
            deviceId: camera.id,
            cardId: id,
            reelLabel: "A002",
          )
          .okOrFail;

      final state = await read();
      final reel = reelLabelled(state, camera.id, "A002");
      expect(reel.cardId, id);
      expect(reel.shootingDayId, isNull);
      expect(state.lineOf(take, camera.id), before);
      expect(ocptCurrentReelOf(camera.id, state.loads)!.id, reel.id);
    });

    test("an empty reel out of its device is reusable, and nothing to offload", () async {
      await recordTake();
      final id = await declare("Carte 2");
      final camera = deviceOfKind(await read(), OcptRecordingDeviceKind.camera);
      await cards
          .putCardInDevice(
            database: database,
            takeId: null,
            deviceId: camera.id,
            cardId: id,
            reelLabel: "A002",
          )
          .okOrFail;
      await cards
          .putCardInDevice(
            database: database,
            takeId: null,
            deviceId: camera.id,
            cardId: null,
            reelLabel: "A003",
          )
          .okOrFail;

      final state = await read();
      final states = ocptMediaCardStates(
        cards: state.cards,
        loads: state.loads,
        devices: state.devices,
      );
      expect(states.single.status, OcptMediaCardStatus.reusable);
    });

    test("not formatted refreshes the latest reel of its own device, offload cleared", () async {
      final take = await recordTake();
      final id = await declare("Carte 1");
      final camera = deviceOfKind(await read(), OcptRecordingDeviceKind.camera);
      await cards
          .putCardInDevice(
            database: database,
            takeId: take,
            deviceId: camera.id,
            cardId: id,
            reelLabel: "A001",
          )
          .okOrFail;
      final reelId = reelLabelled(await read(), camera.id, "A001").id;
      await cards.markReelOffloaded(database: database, reelId: reelId, offloadedBy: "A").okOrFail;
      final mountedBefore = (await read()).loadOf(reelId)!.mountedAt;
      await Future<void>.delayed(const Duration(milliseconds: 5));

      await cards
          .putCardInDevice(
            database: database,
            takeId: null,
            deviceId: camera.id,
            cardId: id,
            reelLabel: "",
            isNotFormatted: true,
          )
          .okOrFail;

      final state = await read();
      final reel = state.loadOf(reelId)!;
      expect(reel.offloadedAt, isNull);
      expect(reel.mountedAt.isAfter(mountedBefore), isTrue);
      expect(ocptCurrentReelOf(camera.id, state.loads)!.id, reelId);
    });

    test("not formatted on another device opens that label there", () async {
      final take = await recordTake();
      final id = await declare("Carte 1");
      final camera = deviceOfKind(await read(), OcptRecordingDeviceKind.camera);
      await cards
          .putCardInDevice(
            database: database,
            takeId: take,
            deviceId: camera.id,
            cardId: id,
            reelLabel: "A001",
          )
          .okOrFail;
      await media
          .createCamera(database: database, takeId: take, label: "B", slateCode: "1")
          .okOrFail;
      final other = (await read()).devices.firstWhere((device) => device.label == "B");

      await cards
          .putCardInDevice(
            database: database,
            takeId: null,
            deviceId: other.id,
            cardId: id,
            reelLabel: "",
            isNotFormatted: true,
          )
          .okOrFail;

      final reel = reelLabelled(await read(), other.id, "A001");
      expect(reel.cardId, id);
      expect(reel.shootingDayId, isNull);
    });

    test("writes nothing for a card of another kind, a gone device or a gone take", () async {
      final take = await recordTake();
      final soundCard = await declare("Carte S1", kind: OcptRecordingDeviceKind.soundRecorder);
      final camera = deviceOfKind(await read(), OcptRecordingDeviceKind.camera);
      final stamps = await stampCount();

      await cards
          .putCardInDevice(
            database: database,
            takeId: null,
            deviceId: camera.id,
            cardId: soundCard,
            reelLabel: "A002",
          )
          .okOrFail;
      await cards
          .putCardInDevice(
            database: database,
            takeId: null,
            deviceId: "gone",
            cardId: null,
            reelLabel: "A002",
          )
          .okOrFail;
      await cards
          .putCardInDevice(
            database: database,
            takeId: "gone",
            deviceId: camera.id,
            cardId: null,
            reelLabel: "A002",
          )
          .okOrFail;

      expect(await stampCount(), stamps);
      expect((await read()).lineOf(take, camera.id), isNotNull);
    });
  });

  group("the reel the next take goes on with", () {
    test("is the reel a card was mounted on since, at the first clip, taking its day", () async {
      final first = await recordTake();
      final id = await declare("Carte 2");
      final camera = deviceOfKind(await read(), OcptRecordingDeviceKind.camera);
      await cards
          .putCardInDevice(
            database: database,
            takeId: null,
            deviceId: camera.id,
            cardId: id,
            reelLabel: "A002",
          )
          .okOrFail;

      final second = await recordTake();

      final state = await read();
      final line = state.lineOf(second, camera.id)!;
      final reel = state.loadOf(line.loadId)!;
      expect(reel.label, "A002");
      expect(reel.cardId, id);
      expect(reel.shootingDayId, dayId);
      expect(line.fileNumber, "C001");
      expect(line.isVerified, isFalse);
      expect(state.lineOf(first, camera.id)!.loadId, isNot(reel.id));

      final third = await recordTake();
      expect((await read()).lineOf(third, camera.id)!.fileNumber, "C002");
    });

    test("follows the last file already on the reel mounted again", () async {
      final first = await recordTake();
      final id = await declare("Carte 1");
      final camera = deviceOfKind(await read(), OcptRecordingDeviceKind.camera);
      await cards
          .putCardInDevice(
            database: database,
            takeId: first,
            deviceId: camera.id,
            cardId: id,
            reelLabel: "A001",
          )
          .okOrFail;
      final second = await recordTake();
      final secondReel = (await read()).lineOf(second, camera.id)!.loadId!;
      await cards
          .markReelOffloaded(database: database, reelId: secondReel, offloadedBy: "A")
          .okOrFail;
      await cards
          .putCardInDevice(
            database: database,
            takeId: null,
            deviceId: camera.id,
            cardId: id,
            reelLabel: "",
            isNotFormatted: true,
          )
          .okOrFail;

      final third = await recordTake();

      final line = (await read()).lineOf(third, camera.id)!;
      expect(line.loadId, secondReel);
      expect(line.fileNumber, "C003");
    });

    test("is a camera added to a take: its mounted reel, not a fresh one", () async {
      final first = await recordTake();
      final id = await declare("Carte 2");
      final camera = deviceOfKind(await read(), OcptRecordingDeviceKind.camera);
      await media.removeFromTake(database: database, takeId: first, deviceId: camera.id).okOrFail;
      await cards
          .putCardInDevice(
            database: database,
            takeId: null,
            deviceId: camera.id,
            cardId: id,
            reelLabel: "A002",
          )
          .okOrFail;

      await media.addCameraToTake(database: database, takeId: first, deviceId: camera.id).okOrFail;

      final state = await read();
      final reel = state.loadOf(state.lineOf(first, camera.id)!.loadId)!;
      expect(reel.label, "A002");
      expect(reel.shootingDayId, dayId);
    });

    test("is the folder mounted for the day of the take, a recorder's number running on", () async {
      final first = await recordTake();
      final id = await declare("Carte S1", kind: OcptRecordingDeviceKind.soundRecorder);
      final recorder = deviceOfKind(await read(), OcptRecordingDeviceKind.soundRecorder);
      await cards
          .putCardInDevice(
            database: database,
            takeId: null,
            deviceId: recorder.id,
            cardId: id,
            reelLabel: "260810-2",
          )
          .okOrFail;

      final second = await recordTake();

      final state = await read();
      final line = state.lineOf(second, recorder.id)!;
      expect(state.loadOf(line.loadId)!.label, "260810-2");
      expect(state.loadOf(line.loadId)!.cardId, id);
      expect(line.fileNumber, "0002");
      expect(state.lineOf(first, recorder.id)!.fileNumber, "0001");
    });

    test("leaves the folder of another day, which a new day folder takes over", () async {
      await recordTake();
      final id = await declare("Carte S1", kind: OcptRecordingDeviceKind.soundRecorder);
      final recorder = deviceOfKind(await read(), OcptRecordingDeviceKind.soundRecorder);
      await cards
          .putCardInDevice(
            database: database,
            takeId: null,
            deviceId: recorder.id,
            cardId: id,
            reelLabel: "260810-2",
          )
          .okOrFail;
      final nextDay = await schedule
          .createDay(database: database, date: DateTime(2026, 8, 11))
          .valueOrFail;

      final second = await recordTake(onDayId: nextDay);

      final state = await read();
      final line = state.lineOf(second, recorder.id)!;
      final folder = state.loadOf(line.loadId)!;
      expect(folder.label, "260811");
      expect(folder.cardId, id);
      expect(folder.shootingDayId, nextDay);
      expect(line.fileNumber, "0002");
    });

    test("with no card mounted, is carried on exactly as before", () async {
      await recordTake();
      final second = await recordTake();
      final third = await recordTake();

      final state = await read();
      final camera = deviceOfKind(state, OcptRecordingDeviceKind.camera);
      expect(state.lineOf(third, camera.id)!.loadId, state.lineOf(second, camera.id)!.loadId);
      expect(state.lineOf(third, camera.id)!.fileNumber, "C003");
    });
  });
}
