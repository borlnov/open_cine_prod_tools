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
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_mic_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

import '../../../ocpt_result_expectations.dart';

/// Run the tests of the sound side of the service of the recording devices.
void main() {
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
    for (final (id, isMos) in [("shot-1", false), ("shot-mos", true)]) {
      await database
          .into(database.ocptShotsTable)
          .insert(
            OcptShotsTableCompanion.insert(
              id: id,
              screenplayId: "screenplay-1",
              position: 0,
              isMos: Value(isMos),
            ),
          );
    }
    dayId = await schedule.createDay(database: database, date: DateTime(2026, 8, 10)).valueOrFail;
  });

  tearDown(() async {
    await database.close();
  });

  Future<String> recordTake({String shot = "shot-1", String code = "2-3"}) async {
    final id = await onSet
        .createTake(database: database, shotId: shot, shootingDayId: dayId, slateCode: code)
        .valueOrFail;
    await Future<void>.delayed(const Duration(milliseconds: 2));

    return id;
  }

  Future<OcptOnSetMedia> read() => media.loadMedia(database: database).valueOrFail;

  OcptRecordingDevice recorderOf(OcptOnSetMedia state) =>
      state.devices.firstWhere((device) => device.kind == OcptRecordingDeviceKind.soundRecorder);

  test("the first take with sound is born with the recorder Son in the day folder", () async {
    final take = await recordTake();

    final state = await read();
    final recorder = recorderOf(state);
    expect(recorder.label, "Son");
    final line = state.lineOf(take, recorder.id)!;
    expect(line.fileNumber, "0001");
    expect(line.isVerified, isFalse);
    expect(state.loadOf(line.loadId)!.label, "260810");
  });

  test("a take without sound gets no recorder line and the counter does not advance", () async {
    final first = await recordTake();
    final mos = await recordTake(shot: "shot-mos");
    final third = await recordTake();

    final state = await read();
    final recorder = recorderOf(state);
    expect(state.lineOf(first, recorder.id)!.fileNumber, "0001");
    expect(state.lineOf(mos, recorder.id), isNull);
    expect(state.lineOf(third, recorder.id)!.fileNumber, "0002");
  });

  test("no recorder is born while every take is without sound", () async {
    await recordTake(shot: "shot-mos");

    final kinds = (await read()).devices.map((device) => device.kind);
    expect(kinds, [OcptRecordingDeviceKind.camera]);
  });

  test("the slate numbering composes the name and never shifts", () async {
    final first = await recordTake();
    final recorder = recorderOf(await read());
    await media
        .setNumbering(
          database: database,
          takeId: first,
          deviceId: recorder.id,
          numbering: OcptFileNumbering.slate,
          slateCode: "2-3",
        )
        .okOrFail;
    final second = await recordTake();

    final state = await read();
    expect(state.lineOf(second, recorder.id)!.fileNumber, "2-3-T02");
    final shifted = await media
        .shiftLaterNumbers(database: database, takeId: first, deviceId: recorder.id, offset: 5)
        .valueOrFail;
    expect(shifted, 0);
    expect((await read()).lineOf(second, recorder.id)!.fileNumber, "2-3-T02");
  });

  test("a new folder never resets the number", () async {
    await recordTake();
    final second = await recordTake();
    final recorder = recorderOf(await read());
    await media
        .startNewReel(
          database: database,
          takeId: second,
          deviceId: recorder.id,
          reelLabel: "260810-2",
        )
        .okOrFail;
    final third = await recordTake();

    final state = await read();
    final line = state.lineOf(third, recorder.id)!;
    expect(line.fileNumber, "0003");
    expect(state.loadOf(line.loadId)!.label, "260810-2");
    expect(state.lineOf(second, recorder.id)!.fileNumber, "0002");
  });

  test(
    "switching a take to without sound buries its recorder lines, back recreates them",
    () async {
      final first = await recordTake();
      final second = await recordTake();
      final recorder = recorderOf(await read());

      await media
          .setTakeHasSound(database: database, takeId: first, hasSound: false, slateCode: "2-3")
          .okOrFail;
      var state = await read();
      expect(state.lineOf(first, recorder.id), isNull);
      expect(state.lineOf(second, recorder.id), isNotNull);

      await media
          .setTakeHasSound(database: database, takeId: first, hasSound: true, slateCode: "2-3")
          .okOrFail;
      state = await read();
      final line = state.lineOf(first, recorder.id)!;
      expect(line.isVerified, isFalse);
      expect(line.verdict, OcptTakeVerdict.undecided);
    },
  );

  test("a recorder opinion never changes the verdict of the take", () async {
    final take = await recordTake();
    final recorder = recorderOf(await read());
    await onSet
        .setTakeVerdict(database: database, takeId: take, verdict: OcptTakeVerdict.good)
        .okOrFail;

    await media
        .setVerdict(
          database: database,
          takeId: take,
          deviceId: recorder.id,
          verdict: OcptTakeVerdict.noGood,
        )
        .okOrFail;

    final stored = await (database.select(
      database.ocptTakesTable,
    )..where((table) => table.id.equals(take))).getSingle();
    expect(stored.result, OcptTakeVerdict.good);
  });

  test("the microphones of a recorder are saved, edited and buried", () async {
    await recordTake();
    final recorder = recorderOf(await read());

    await media
        .saveInput(
          database: database,
          recorderId: recorder.id,
          inputId: null,
          label: "Boom",
          kind: OcptMicKind.boom,
          roleId: null,
        )
        .okOrFail;
    var inputs = (await read()).inputsOf(recorder.id);
    expect(inputs.map((input) => input.label), ["Boom"]);
    expect(inputs.single.kind, OcptMicKind.boom);

    await media
        .saveInput(
          database: database,
          recorderId: recorder.id,
          inputId: inputs.single.id,
          label: "Plant",
          kind: OcptMicKind.plant,
          roleId: null,
        )
        .okOrFail;
    inputs = (await read()).inputsOf(recorder.id);
    expect(inputs.single.label, "Plant");

    await media.removeInput(database: database, inputId: inputs.single.id).okOrFail;
    expect((await read()).inputsOf(recorder.id), isEmpty);
    final row = await database.select(database.ocptRecordingInputsTable).getSingle();
    expect(row.isDeleted, isTrue);
  });

  test("a second recorder is created apart from Son", () async {
    final take = await recordTake();

    await media
        .createRecorder(database: database, takeId: take, label: "Zoom", slateCode: "2-3")
        .okOrFail;

    final recorders = (await read()).devices.where(
      (device) => device.kind == OcptRecordingDeviceKind.soundRecorder,
    );
    expect(recorders.map((device) => device.label), containsAll(["Son", "Zoom"]));
  });
}
