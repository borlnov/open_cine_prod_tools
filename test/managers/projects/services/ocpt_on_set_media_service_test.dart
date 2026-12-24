// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_media_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

import '../../../ocpt_result_expectations.dart';

/// Run the tests of the service of the recording devices of the on-set mode.
void main() {
  // Refusing a write on a previewed version logs through appLogger(), which requires a global
  // manager instance to be set; merely accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  Future<String> deviceId() async => "device-a";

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
          OcptShotsTableCompanion.insert(
            id: "shot-1",
            screenplayId: "screenplay-1",
            position: 0,
            // Shot without sound: these tests are about the cameras alone.
            isMos: const Value(true),
          ),
        );
    dayId = await schedule.createDay(database: database, date: DateTime(2026, 8, 10)).valueOrFail;
  });

  tearDown(() async {
    await database.close();
  });

  /// Record a take of the shot, spaced from the previous one, and answer its id.
  Future<String> recordTake() async {
    final id = await onSet
        .createTake(database: database, shotId: "shot-1", shootingDayId: dayId)
        .valueOrFail;
    // Takes recorded in the same millisecond tie on their time: space them out.
    await Future<void>.delayed(const Duration(milliseconds: 2));

    return id;
  }

  Future<OcptOnSetMedia> read() => media.loadMedia(database: database).valueOrFail;

  test(
    "the first take of a project starts the camera A on the first reel and the first clip",
    () async {
      final take = await recordTake();

      final state = await read();
      expect(state.devices.map((device) => device.label), ["A"]);
      final line = state.lineOf(take, state.devices.single.id)!;
      expect(line.fileNumber, "C001");
      expect(line.isVerified, isFalse);
      expect(state.loadOf(line.loadId)!.label, "A001");
    },
  );

  test("the next take proposes the number that follows on the same reel", () async {
    final first = await recordTake();
    final second = await recordTake();
    final third = await recordTake();

    final state = await read();
    final camera = state.devices.single.id;
    expect(
      [
        for (final take in [first, second, third]) state.lineOf(take, camera)!.fileNumber,
      ],
      ["C001", "C002", "C003"],
    );
    expect({
      for (final take in [first, second, third]) state.lineOf(take, camera)!.loadId,
    }, hasLength(1));
  });

  /// Declare a camera body element called [name], and answer its id.
  Future<String> declareBody(String name) async {
    await database
        .into(database.ocptElementsTable)
        .insert(
          OcptElementsTableCompanion.insert(
            id: name,
            name: name,
            category: OcptElementCategory.camera,
            sourceKind: OcptElementSourceKind.rented,
          ),
        );

    return name;
  }

  test("a camera body set on a take changes that take only, and is carried on", () async {
    final alexa = await declareBody("alexa");
    final venice = await declareBody("venice");
    final first = await recordTake();
    final camera = (await read()).devices.single.id;
    expect((await read()).lineOf(first, camera)!.elementId, isNull);

    await media
        .setCameraBody(database: database, takeId: first, deviceId: camera, elementId: alexa)
        .okOrFail;
    final second = await recordTake();
    await media
        .setCameraBody(database: database, takeId: second, deviceId: camera, elementId: venice)
        .okOrFail;
    final third = await recordTake();

    final state = await read();
    expect(
      [
        for (final take in [first, second, third]) state.lineOf(take, camera)!.elementId,
      ],
      [alexa, venice, venice],
    );

    await media
        .setCameraBody(database: database, takeId: third, deviceId: camera, elementId: null)
        .okOrFail;
    expect((await read()).lineOf(third, camera)!.elementId, isNull);
    expect((await read()).lineOf(second, camera)!.elementId, venice);
  });

  test("a camera added back to a take brings the body of its last line", () async {
    final alexa = await declareBody("alexa");
    final first = await recordTake();
    final camera = (await read()).devices.single.id;
    await media
        .setCameraBody(database: database, takeId: first, deviceId: camera, elementId: alexa)
        .okOrFail;
    final second = await recordTake();
    await media.removeFromTake(database: database, takeId: second, deviceId: camera).okOrFail;

    await media.addCameraToTake(database: database, takeId: second, deviceId: camera).okOrFail;

    expect((await read()).lineOf(second, camera)!.elementId, alexa);
  });

  test("correcting a number then shifting moves the later takes and un-verifies them", () async {
    final takes = [await recordTake(), await recordTake(), await recordTake()];
    final camera = (await read()).devices.single.id;
    await media
        .setLinesVerified(
          database: database,
          lineIds: [for (final take in takes.skip(1)) (await read()).lineOf(take, camera)!.id],
          isVerified: true,
        )
        .okOrFail;

    await media
        .setFileNumber(database: database, takeId: takes[0], deviceId: camera, fileNumber: "C010")
        .okOrFail;
    final shifted = await media
        .shiftLaterNumbers(database: database, takeId: takes[0], deviceId: camera, offset: 9)
        .valueOrFail;

    expect(shifted, 2);
    final state = await read();
    expect(
      [for (final take in takes) state.lineOf(take, camera)!.fileNumber],
      ["C010", "C011", "C012"],
    );
    expect(state.lineOf(takes[1], camera)!.isVerified, isFalse);
  });

  test("a verified number is not changed by typing", () async {
    final take = await recordTake();
    final camera = (await read()).devices.single.id;
    await media.verifyLine(database: database, takeId: take, deviceId: camera).valueOrFail;

    await media
        .setFileNumber(database: database, takeId: take, deviceId: camera, fileNumber: "C099")
        .okOrFail;

    expect((await read()).lineOf(take, camera)!.fileNumber, "C001");
  });

  test(
    "verifying a line verifies the earlier ones of the reel, un-verifying touches one",
    () async {
      final takes = [await recordTake(), await recordTake(), await recordTake()];
      final camera = (await read()).devices.single.id;

      final carried = await media
          .verifyLine(database: database, takeId: takes[2], deviceId: camera)
          .valueOrFail;

      expect(carried, hasLength(2));
      var state = await read();
      expect(state.lines.every((line) => line.isVerified), isTrue);

      await media
          .setLinesVerified(
            database: database,
            lineIds: [state.lineOf(takes[2], camera)!.id],
            isVerified: false,
          )
          .okOrFail;
      state = await read();
      expect(state.lineOf(takes[2], camera)!.isVerified, isFalse);
      expect(state.lineOf(takes[0], camera)!.isVerified, isTrue);
      expect(state.lineOf(takes[1], camera)!.isVerified, isTrue);
    },
  );

  test("a new reel restarts the number, and the following takes follow it", () async {
    final first = await recordTake();
    final second = await recordTake();
    final camera = (await read()).devices.single.id;

    await media
        .startNewReel(database: database, takeId: second, deviceId: camera, reelLabel: "A002")
        .okOrFail;
    final third = await recordTake();

    final state = await read();
    expect(state.lineOf(first, camera)!.fileNumber, "C001");
    expect(state.lineOf(second, camera)!.fileNumber, "C001");
    expect(state.loadOf(state.lineOf(second, camera)!.loadId)!.label, "A002");
    expect(state.lineOf(third, camera)!.fileNumber, "C002");
    expect(state.loadOf(state.lineOf(third, camera)!.loadId)!.label, "A002");
  });

  test("a camera is added to a take, new or known, and removed from it", () async {
    final take = await recordTake();
    await media.createCamera(database: database, takeId: take, label: "B").okOrFail;

    var state = await read();
    expect(state.devices.map((device) => device.label), ["A", "B"]);
    expect(state.linesOf(take), hasLength(2));
    final b = state.devices.last.id;

    await media.removeFromTake(database: database, takeId: take, deviceId: b).okOrFail;
    expect((await read()).linesOf(take), hasLength(1));

    await media.addCameraToTake(database: database, takeId: take, deviceId: b).okOrFail;
    state = await read();
    expect(state.linesOf(take), hasLength(2));
    expect(state.lineOf(take, b)!.fileNumber, "C001");
  });

  test("a device opinion never changes the verdict of the take", () async {
    final take = await recordTake();
    final camera = (await read()).devices.single.id;

    await media
        .setVerdict(
          database: database,
          takeId: take,
          deviceId: camera,
          verdict: OcptTakeVerdict.noGood,
        )
        .okOrFail;

    expect((await read()).lineOf(take, camera)!.verdict, OcptTakeVerdict.noGood);
    final takes = await onSet.loadTakes(database: database).valueOrFail;
    expect(takes.single.verdict, OcptTakeVerdict.undecided);
  });

  test("a device that has lines cannot be deleted, an empty one can", () async {
    final take = await recordTake();
    await media.createCamera(database: database, takeId: take, label: "B").okOrFail;
    final state = await read();
    final a = state.devices.first.id;
    final b = state.devices.last.id;
    await media.removeFromTake(database: database, takeId: take, deviceId: b).okOrFail;

    expect(await media.deleteDevice(database: database, deviceId: a).valueOrFail, isFalse);
    expect(await media.deleteDevice(database: database, deviceId: b).valueOrFail, isTrue);
    expect((await read()).devices.map((device) => device.id), [a]);
  });

  test("deleting a take buries its lines", () async {
    final take = await recordTake();

    await onSet.deleteTake(database: database, takeId: take).okOrFail;

    expect((await read()).lines, isEmpty);
    final rows = await database.select(database.ocptTakeMediaTable).get();
    expect(rows.single.isDeleted, isTrue);
  });

  test("a write on a previewed version is refused", () async {
    final take = await recordTake();
    final camera = (await read()).devices.single.id;
    final preview = OcptProjectDatabase.memory(isPreview: true);
    addTearDown(preview.close);

    final result = await media.setFileNumber(
      database: preview,
      takeId: take,
      deviceId: camera,
      fileNumber: "C050",
    );

    expect(result.isError, isFalse);
    expect((await read()).lineOf(take, camera)!.fileNumber, "C001");
  });
}
