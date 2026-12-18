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
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_media_card_rules.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';

import '../../../ocpt_result_expectations.dart';

/// Run the tests of the offload of a reel and of the reel the next take opens after it.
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

  Future<String> recordTake() async {
    final id = await onSet
        .createTake(database: database, shotId: "shot-1", shootingDayId: dayId, slateCode: "1")
        .valueOrFail;
    await Future<void>.delayed(const Duration(milliseconds: 2));

    return id;
  }

  Future<OcptOnSetMedia> read() => media.loadMedia(database: database).valueOrFail;

  OcptRecordingDevice deviceOfKind(OcptOnSetMedia state, OcptRecordingDeviceKind kind) =>
      state.devices.firstWhere((device) => device.kind == kind);

  Future<int> stampCount() async =>
      (await database.select(database.ocptRowFieldVersionsTable).get()).length;

  /// Read the reel the line of [kind]'s device carries on [takeId].
  Future<String> reelIdOf(String takeId, OcptRecordingDeviceKind kind) async {
    final state = await read();

    return state.lineOf(takeId, deviceOfKind(state, kind).id)!.loadId!;
  }

  group("the offload of a reel", () {
    test("is noted now, by who did it, with one copy", () async {
      final take = await recordTake();
      final reelId = await reelIdOf(take, OcptRecordingDeviceKind.camera);
      final before = DateTime.now().toUtc().subtract(const Duration(seconds: 5));

      await cards
          .markReelOffloaded(database: database, reelId: reelId, offloadedBy: " Marc ")
          .okOrFail;

      final reel = (await read()).loadOf(reelId)!;
      expect(reel.offloadedAt!.isAfter(before), isTrue);
      expect(reel.offloadedBy, "Marc");
      expect(reel.backupCount, 1);
    });

    test("writes nothing a second time, nor for a reel that is gone", () async {
      final take = await recordTake();
      final reelId = await reelIdOf(take, OcptRecordingDeviceKind.camera);
      await cards
          .markReelOffloaded(database: database, reelId: reelId, offloadedBy: "Marc")
          .okOrFail;
      final stamps = await stampCount();

      await cards
          .markReelOffloaded(database: database, reelId: reelId, offloadedBy: "Anna")
          .okOrFail;
      await cards.markReelOffloaded(database: database, reelId: "gone", offloadedBy: "A").okOrFail;

      expect(await stampCount(), stamps);
      expect((await read()).loadOf(reelId)!.offloadedBy, "Marc");
    });

    test("takes one copy more at a time, only once offloaded", () async {
      final take = await recordTake();
      final reelId = await reelIdOf(take, OcptRecordingDeviceKind.camera);

      final stamps = await stampCount();
      await cards.addReelCopy(database: database, reelId: reelId).okOrFail;
      expect((await read()).loadOf(reelId)!.backupCount, 0);
      expect(await stampCount(), stamps);

      await cards.markReelOffloaded(database: database, reelId: reelId, offloadedBy: "").okOrFail;
      await cards.addReelCopy(database: database, reelId: reelId).okOrFail;
      await cards.addReelCopy(database: database, reelId: reelId).okOrFail;
      expect((await read()).loadOf(reelId)!.backupCount, 3);
    });

    test("is corrected for who did it, only once offloaded", () async {
      final take = await recordTake();
      final reelId = await reelIdOf(take, OcptRecordingDeviceKind.camera);

      await cards.setReelOffloadedBy(database: database, reelId: reelId, offloadedBy: "Z").okOrFail;
      expect((await read()).loadOf(reelId)!.offloadedBy, "");

      await cards.markReelOffloaded(database: database, reelId: reelId, offloadedBy: "A").okOrFail;
      await cards
          .setReelOffloadedBy(database: database, reelId: reelId, offloadedBy: " Anna ")
          .okOrFail;
      expect((await read()).loadOf(reelId)!.offloadedBy, "Anna");
    });

    test("is undone one action at a time: the copies, then the offload", () async {
      final take = await recordTake();
      final reelId = await reelIdOf(take, OcptRecordingDeviceKind.camera);
      await cards.markReelOffloaded(database: database, reelId: reelId, offloadedBy: "A").okOrFail;
      await cards.addReelCopy(database: database, reelId: reelId).okOrFail;
      await cards.addReelCopy(database: database, reelId: reelId).okOrFail;

      await cards.undoLastReelAction(database: database, reelId: reelId).okOrFail;
      expect((await read()).loadOf(reelId)!.backupCount, 2);
      await cards.undoLastReelAction(database: database, reelId: reelId).okOrFail;
      var reel = (await read()).loadOf(reelId)!;
      expect(reel.backupCount, 1);
      expect(reel.offloadedAt, isNotNull);

      await cards.undoLastReelAction(database: database, reelId: reelId).okOrFail;
      reel = (await read()).loadOf(reelId)!;
      expect(reel.offloadedAt, isNull);
      expect(reel.offloadedBy, "");
      expect(reel.backupCount, 0);

      final stamps = await stampCount();
      await cards.undoLastReelAction(database: database, reelId: reelId).okOrFail;
      expect(await stampCount(), stamps);
    });
  });

  group("the reel after an offload", () {
    test(
      "the next take of a camera opens the following reel, at the first clip, with no card",
      () async {
        await recordTake();
        final second = await recordTake();
        final state = await read();
        final camera = deviceOfKind(state, OcptRecordingDeviceKind.camera);
        final reelId = state.lineOf(second, camera.id)!.loadId!;
        await cards
            .markReelOffloaded(database: database, reelId: reelId, offloadedBy: "A")
            .okOrFail;
        await cards
            .createCard(database: database, kind: OcptRecordingDeviceKind.camera, label: "Carte 1")
            .okOrFail;

        final third = await recordTake();

        final after = await read();
        final line = after.lineOf(third, camera.id)!;
        final reel = after.loadOf(line.loadId)!;
        expect(reel.label, "A002");
        expect(reel.cardId, isNull);
        expect(reel.shootingDayId, dayId);
        expect(reel.offloadedAt, isNull);
        expect(line.fileNumber, "C001");
        expect(line.isVerified, isFalse);
        expect(after.lineOf(second, camera.id)!.loadId, reelId);

        // The reel that follows is the camera's current reel: the take after it stays on it.
        final fourth = await recordTake();
        final next = (await read()).lineOf(fourth, camera.id)!;
        expect(next.loadId, reel.id);
        expect(next.fileNumber, "C002");
      },
    );

    test("a sound recorder opens the next folder of the day, its number running on", () async {
      final first = await recordTake();
      final second = await recordTake();
      final state = await read();
      final recorder = deviceOfKind(state, OcptRecordingDeviceKind.soundRecorder);
      final folderId = state.lineOf(second, recorder.id)!.loadId!;
      expect(state.lineOf(first, recorder.id)!.fileNumber, "0001");
      await cards
          .markReelOffloaded(database: database, reelId: folderId, offloadedBy: "A")
          .okOrFail;

      final third = await recordTake();

      final after = await read();
      final line = after.lineOf(third, recorder.id)!;
      expect(after.loadOf(line.loadId)!.label, "260810-2");
      expect(line.fileNumber, "0003");

      final fourth = await recordTake();
      final next = (await read()).lineOf(fourth, recorder.id)!;
      expect(next.loadId, line.loadId);
      expect(next.fileNumber, "0004");
    });

    test("a camera added to a take after its offload is given the following reel", () async {
      final first = await recordTake();
      final state = await read();
      final camera = deviceOfKind(state, OcptRecordingDeviceKind.camera);
      final reelId = state.lineOf(first, camera.id)!.loadId!;
      await media.removeFromTake(database: database, takeId: first, deviceId: camera.id).okOrFail;
      await cards.markReelOffloaded(database: database, reelId: reelId, offloadedBy: "A").okOrFail;

      // With no live line left, the first camera of the project opens the reel after the offloaded.
      final second = await recordTake();
      final secondReelId = (await read()).lineOf(second, camera.id)!.loadId!;
      expect((await read()).loadOf(secondReelId)!.label, "A002");
      await media.removeFromTake(database: database, takeId: second, deviceId: camera.id).okOrFail;
      await cards
          .markReelOffloaded(database: database, reelId: secondReelId, offloadedBy: "A")
          .okOrFail;

      await media.addCameraToTake(database: database, takeId: second, deviceId: camera.id).okOrFail;

      final after = await read();
      expect(after.loadOf(after.lineOf(second, camera.id)!.loadId)!.label, "A003");
    });

    test("a take deleted after the offload leaves its reel to the next take", () async {
      final first = await recordTake();
      final state = await read();
      final camera = deviceOfKind(state, OcptRecordingDeviceKind.camera);
      final recorder = deviceOfKind(state, OcptRecordingDeviceKind.soundRecorder);
      for (final device in [camera, recorder]) {
        await cards
            .markReelOffloaded(
              database: database,
              reelId: state.lineOf(first, device.id)!.loadId!,
              offloadedBy: "A",
            )
            .okOrFail;
      }
      final second = await recordTake();
      await onSet.deleteTake(database: database, takeId: second).okOrFail;

      final third = await recordTake();

      final after = await read();
      final line = after.lineOf(third, camera.id)!;
      expect(after.loadOf(line.loadId)!.label, "A002");
      expect(line.fileNumber, "C001");
      expect(after.loadOf(after.lineOf(third, recorder.id)!.loadId)!.label, "260810-2");
    });

    test("a card put back unformatted is shot on until it is offloaded again", () async {
      final first = await recordTake();
      final camera = deviceOfKind(await read(), OcptRecordingDeviceKind.camera);
      await cards
          .createCard(database: database, kind: OcptRecordingDeviceKind.camera, label: "Carte 1")
          .okOrFail;
      final cardId = (await read()).cards.single.id;
      await cards
          .putCardInDevice(
            database: database,
            takeId: first,
            deviceId: camera.id,
            cardId: cardId,
            reelLabel: "A001",
          )
          .okOrFail;
      final second = await recordTake();
      await media
          .startNewReel(database: database, takeId: second, deviceId: camera.id, reelLabel: "A002")
          .okOrFail;
      final secondReelId = await reelIdOf(second, OcptRecordingDeviceKind.camera);
      final third = await recordTake();
      await cards
          .putCardInDevice(
            database: database,
            takeId: third,
            deviceId: camera.id,
            cardId: cardId,
            reelLabel: "",
            isNotFormatted: true,
          )
          .okOrFail;
      await cards
          .markReelOffloaded(database: database, reelId: secondReelId, offloadedBy: "A")
          .okOrFail;

      final fourth = await recordTake();

      final state = await read();
      final reelId = state.lineOf(fourth, camera.id)!.loadId!;
      expect(state.loadOf(reelId)!.label, "A001");
      expect(
        ocptMediaCardStateOf(
          card: state.cards.single,
          loads: state.loads,
          devices: state.devices,
        ).status,
        OcptMediaCardStatus.inDevice,
      );

      // `A002` is taken, so the reel after `A001` is `A003`.
      await cards.markReelOffloaded(database: database, reelId: reelId, offloadedBy: "A").okOrFail;
      final fifth = await recordTake();
      final after = await read();
      expect(after.loadOf(after.lineOf(fifth, camera.id)!.loadId)!.label, "A003");
    });

    test("a reel that was not offloaded is carried on exactly as before", () async {
      final first = await recordTake();
      final second = await recordTake();
      final state = await read();
      final camera = deviceOfKind(state, OcptRecordingDeviceKind.camera);

      expect(state.lineOf(second, camera.id)!.loadId, state.lineOf(first, camera.id)!.loadId);
      expect(state.lineOf(second, camera.id)!.fileNumber, "C002");
    });
  });
}
