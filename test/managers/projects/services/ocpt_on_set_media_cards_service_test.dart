// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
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
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';

import '../../../ocpt_result_expectations.dart';

/// Run the tests of the service of the physical cards: the option, the cards and the card a device
/// holds.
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

  OcptRecordingDevice cameraOf(OcptOnSetMedia state) =>
      state.devices.firstWhere((device) => device.kind == OcptRecordingDeviceKind.camera);

  /// Get the reels of the camera, leaving out the folders of the sound recorder.
  List<OcptMediaLoad> reelsOf(OcptOnSetMedia state) => [
    for (final load in state.loads)
      if (load.deviceId == cameraOf(state).id) load,
  ];

  Future<String> declare(String label, {OcptRecordingDeviceKind? kind}) async {
    await cards
        .createCard(database: database, kind: kind ?? OcptRecordingDeviceKind.camera, label: label)
        .okOrFail;

    return (await read()).cards.firstWhere((card) => card.label == label).id;
  }

  Future<int> stampCount() async =>
      (await database.select(database.ocptRowFieldVersionsTable).get()).length;

  group("the option", () {
    test("is off until the crew turns it on, then on and off again", () async {
      expect((await read()).tracksMediaOffload, isFalse);

      await cards.setTracksMediaOffload(database: database, tracks: true).okOrFail;
      expect((await read()).tracksMediaOffload, isTrue);

      await cards.setTracksMediaOffload(database: database, tracks: false).okOrFail;
      expect((await read()).tracksMediaOffload, isFalse);
      final rows = await database.select(database.ocptOnSetSettingsTable).get();
      expect(rows.single.id, OcptOnSetMediaCardsService.settingsId());
    });

    test("writes nothing when it says what it already is", () async {
      await cards.setTracksMediaOffload(database: database, tracks: false).okOrFail;
      expect(await database.select(database.ocptOnSetSettingsTable).get(), isEmpty);

      await cards.setTracksMediaOffload(database: database, tracks: true).okOrFail;
      final stamps = await stampCount();
      await cards.setTracksMediaOffload(database: database, tracks: true).okOrFail;
      expect(await stampCount(), stamps);
    });

    test("is refused on a read-only preview", () async {
      final preview = OcptProjectDatabase.memory(isPreview: true);
      addTearDown(preview.close);

      await cards.setTracksMediaOffload(database: preview, tracks: true).okOrFail;

      expect(await preview.select(preview.ocptOnSetSettingsTable).get(), isEmpty);
    });
  });

  group("the cards", () {
    test("are declared one by one, in order, with a trimmed label", () async {
      await cards
          .createCard(database: database, kind: OcptRecordingDeviceKind.camera, label: "  Carte 1 ")
          .okOrFail;
      await declare("Carte 2");
      await declare("Carte S1", kind: OcptRecordingDeviceKind.soundRecorder);

      final state = await read();
      expect(state.cards.map((card) => card.label), ["Carte 1", "Carte 2", "Carte S1"]);
      expect(state.cards.map((card) => card.kind), [
        OcptRecordingDeviceKind.camera,
        OcptRecordingDeviceKind.camera,
        OcptRecordingDeviceKind.soundRecorder,
      ]);
      expect(state.cards.first.id, OcptOnSetMediaCardsService.cardId(state.cards.first.kind, 0));
      expect(state.cards[1].id, OcptOnSetMediaCardsService.cardId(state.cards[1].kind, 1));
      expect(state.cards[0].sortKey.compareTo(state.cards[1].sortKey), lessThan(0));
      expect(state.cards[1].sortKey.compareTo(state.cards[2].sortKey), lessThan(0));
    });

    test("an empty label writes nothing", () async {
      await cards
          .createCard(database: database, kind: OcptRecordingDeviceKind.camera, label: "  ")
          .okOrFail;

      expect(await database.select(database.ocptMediaCardsTable).get(), isEmpty);
    });

    test("are renamed, and an empty or unchanged label writes nothing", () async {
      final id = await declare("Carte 1");

      await cards.renameCard(database: database, cardId: id, label: " Rouge ").okOrFail;
      expect((await read()).cards.single.label, "Rouge");
      final stamps = await stampCount();
      await cards.renameCard(database: database, cardId: id, label: "Rouge").okOrFail;
      await cards.renameCard(database: database, cardId: id, label: " ").okOrFail;
      await cards.renameCard(database: database, cardId: "nope", label: "X").okOrFail;
      expect(await stampCount(), stamps);
    });

    test("a card that never held a reel is buried, and its ordinal is not reused", () async {
      final id = await declare("Carte 1");

      final deleted = await cards.deleteCard(database: database, cardId: id).valueOrFail;

      expect(deleted, isTrue);
      expect((await read()).cards, isEmpty);
      final row = await database.select(database.ocptMediaCardsTable).getSingle();
      expect(row.isDeleted, isTrue);
      final again = await declare("Carte 1");
      expect(again, isNot(id));
      expect(
        await cards.deleteCard(database: database, cardId: id).valueOrFail,
        isFalse,
        reason: "already gone",
      );
    });

    test("a card that has held a reel is kept, even when the reel is buried", () async {
      await recordTake();
      final id = await declare("Carte 1");
      final reel = reelsOf(await read()).first;
      await cards
          .putCardInDevice(
            database: database,
            takeId: (await read()).lines.first.takeId,
            deviceId: reel.deviceId,
            cardId: id,
            reelLabel: reel.label,
          )
          .okOrFail;

      expect(await cards.deleteCard(database: database, cardId: id).valueOrFail, isFalse);
      expect((await read()).cards, hasLength(1));

      await (database.update(database.ocptMediaLoadsTable)
            ..where((table) => table.id.equals(reel.id)))
          .write(const OcptMediaLoadsTableCompanion(isDeleted: Value(true)));
      expect(await cards.deleteCard(database: database, cardId: id).valueOrFail, isFalse);
    });
  });

  group("putting a card in a device", () {
    test(
      "attaches the card to the current reel when it has none and the label is its own",
      () async {
        final take = await recordTake();
        final id = await declare("Carte 1");
        final camera = cameraOf(await read());
        final before = (await read()).lineOf(take, camera.id)!;
        await media
            .setFileNumber(
              database: database,
              takeId: take,
              deviceId: camera.id,
              fileNumber: "C007",
            )
            .okOrFail;
        await media.verifyLine(database: database, takeId: take, deviceId: camera.id).okOrFail;

        await cards
            .putCardInDevice(
              database: database,
              takeId: take,
              deviceId: camera.id,
              cardId: id,
              reelLabel: "A001",
            )
            .okOrFail;

        final state = await read();
        expect(reelsOf(state).single.cardId, id);
        final line = state.lineOf(take, camera.id)!;
        expect(line.loadId, before.loadId);
        expect(line.fileNumber, "C007");
        expect(line.isVerified, isTrue);
      },
    );

    test("opens the reel asked for, with the card, as a new reel does for the line", () async {
      final take = await recordTake();
      final second = await recordTake();
      final id = await declare("Carte 2");
      final camera = cameraOf(await read());

      await cards
          .putCardInDevice(
            database: database,
            takeId: second,
            deviceId: camera.id,
            cardId: id,
            reelLabel: "A002",
          )
          .okOrFail;

      final state = await read();
      expect(reelsOf(state).map((load) => load.label), containsAll(["A001", "A002"]));
      final reel = reelsOf(state).firstWhere((load) => load.label == "A002");
      expect(reel.cardId, id);
      expect(reel.shootingDayId, dayId);
      final line = state.lineOf(second, camera.id)!;
      expect(line.loadId, reel.id);
      expect(line.fileNumber, "C001");
      expect(line.isVerified, isFalse);
      expect(
        state.lineOf(take, camera.id)!.loadId,
        reelsOf(state).firstWhere((load) => load.label == "A001").id,
      );
      expect(reelsOf(state).firstWhere((load) => load.label == "A001").cardId, isNull);
    });

    test("opens a reel without a card when none is chosen", () async {
      await recordTake();
      final second = await recordTake();
      final camera = cameraOf(await read());

      await cards
          .putCardInDevice(
            database: database,
            takeId: second,
            deviceId: camera.id,
            cardId: null,
            reelLabel: "A002",
          )
          .okOrFail;

      final reel = reelsOf(await read()).firstWhere((load) => load.label == "A002");
      expect(reel.cardId, isNull);
      expect((await read()).lineOf(second, camera.id)!.loadId, reel.id);
    });

    test("naming the reel the line is already on only sets the card, not the number", () async {
      final take = await recordTake();
      final first = await declare("Carte 1");
      final other = await declare("Carte 2");
      final camera = cameraOf(await read());
      await media
          .setFileNumber(database: database, takeId: take, deviceId: camera.id, fileNumber: "C007")
          .okOrFail;
      for (final id in [first, other]) {
        await cards
            .putCardInDevice(
              database: database,
              takeId: take,
              deviceId: camera.id,
              cardId: id,
              reelLabel: "A001",
            )
            .okOrFail;
      }

      final state = await read();
      expect(reelsOf(state).single.cardId, other);
      expect(state.lineOf(take, camera.id)!.fileNumber, "C007");

      final stamps = await stampCount();
      await cards
          .putCardInDevice(
            database: database,
            takeId: take,
            deviceId: camera.id,
            cardId: null,
            reelLabel: "A001",
          )
          .okOrFail;
      expect(await stampCount(), stamps);
    });

    test("a card not formatted goes back to its latest reel, whose numbers carry on", () async {
      final first = await recordTake();
      final camera = cameraOf(await read());
      final id = await declare("Carte 1");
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
      await media
          .startNewReel(database: database, takeId: second, deviceId: camera.id, reelLabel: "A002")
          .okOrFail;
      final third = await recordTake();

      await cards
          .putCardInDevice(
            database: database,
            takeId: third,
            deviceId: camera.id,
            cardId: id,
            reelLabel: "ignored",
            isNotFormatted: true,
          )
          .okOrFail;

      final state = await read();
      final reel = reelsOf(state).firstWhere((load) => load.label == "A001");
      final line = state.lineOf(third, camera.id)!;
      expect(line.loadId, reel.id);
      expect(line.fileNumber, "C002");
      expect(line.isVerified, isFalse);
      expect(reelsOf(state), hasLength(2));
    });

    test("a reel put back unformatted after its offload is no longer offloaded", () async {
      final first = await recordTake();
      final camera = cameraOf(await read());
      final id = await declare("Carte 1");
      await cards
          .putCardInDevice(
            database: database,
            takeId: first,
            deviceId: camera.id,
            cardId: id,
            reelLabel: "A001",
          )
          .okOrFail;
      final reelId = reelsOf(await read()).single.id;
      await cards
          .markReelOffloaded(database: database, reelId: reelId, offloadedBy: "DIT")
          .okOrFail;
      final second = await recordTake();

      await cards
          .putCardInDevice(
            database: database,
            takeId: second,
            deviceId: camera.id,
            cardId: id,
            reelLabel: "",
            isNotFormatted: true,
          )
          .okOrFail;

      final state = await read();
      final reel = state.loadOf(reelId)!;
      expect(reel.offloadedAt, isNull);
      expect(reel.backupCount, 0);
      expect(reel.offloadedBy, "");
      expect(state.lineOf(second, camera.id)!.loadId, reelId);
    });

    test("writes nothing for a card of another kind, a gone card or a card with no reel", () async {
      await recordTake();
      final second = await recordTake();
      final camera = cameraOf(await read());
      final sound = await declare("Carte S", kind: OcptRecordingDeviceKind.soundRecorder);
      final fresh = await declare("Carte 1");
      final stamps = await stampCount();

      await cards
          .putCardInDevice(
            database: database,
            takeId: second,
            deviceId: camera.id,
            cardId: sound,
            reelLabel: "A002",
          )
          .okOrFail;
      await cards
          .putCardInDevice(
            database: database,
            takeId: second,
            deviceId: camera.id,
            cardId: "gone",
            reelLabel: "A002",
          )
          .okOrFail;
      await cards
          .putCardInDevice(
            database: database,
            takeId: second,
            deviceId: camera.id,
            cardId: fresh,
            reelLabel: "",
            isNotFormatted: true,
          )
          .okOrFail;
      await cards
          .putCardInDevice(
            database: database,
            takeId: second,
            deviceId: camera.id,
            cardId: fresh,
            reelLabel: "   ",
          )
          .okOrFail;

      expect(await stampCount(), stamps);
      expect(reelsOf(await read()).map((load) => load.label), ["A001"]);
    });
  });
}
