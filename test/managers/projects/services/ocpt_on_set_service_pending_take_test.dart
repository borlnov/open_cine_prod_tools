// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_media_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_tags_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_pending_take.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_new_take_plan.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

import '../../../ocpt_result_expectations.dart';

/// Run the tests of the first take of a shot, which a first gesture creates.
void main() {
  // Refusing a write on a previewed version logs through appLogger(), which requires a global
  // manager instance to be set; merely accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  var deviceName = "device-a";
  Future<String> deviceId() async => deviceName;

  final onSet = OcptOnSetService(logger: const SilentLogger(), deviceId: deviceId);
  final media = OcptOnSetMediaService(logger: const SilentLogger(), deviceId: deviceId);
  final tags = OcptOnSetTagsService(logger: const SilentLogger(), deviceId: deviceId);
  final schedule = OcptScheduleService(logger: const SilentLogger(), deviceId: deviceId);

  late OcptProjectDatabase database;
  late String dayId;

  setUp(() async {
    deviceName = "device-a";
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

  Future<List<OcptTake>> readTakes() => onSet.loadTakes(database: database).valueOrFail;

  Future<OcptOnSetMedia> readMedia() => media.loadMedia(database: database).valueOrFail;

  /// Plan the pending take of the shot as the mode plans it, from what it holds: the takes and the
  /// devices already read, with nothing written.
  Future<OcptPendingTake> readPending({int number = 1}) async {
    final takes = await readTakes();
    final plan = ocptPlanNewTake(
      shot: (id: "shot-1", isMos: false, soundOnlyKind: null, framing: "", sceneId: null),
      slateCode: "1/1",
      shotTakes: const [],
      shootingDayId: dayId,
      takeNumber: number,
      basis: (
        media: await readMedia(),
        recordedAtByTakeId: {for (final take in takes) take.id: take.recordedAt},
        dayDate: DateTime(2026, 8, 10),
        now: DateTime.now().toUtc(),
      ),
    );

    return OcptPendingTake(take: plan.take, media: plan.media, slateCode: "1/1");
  }

  Future<OcptDatabaseOutcome> okWrite() async =>
      const OcptDatabaseOutcome(status: OcptDatabaseStatus.ok);

  test("looking at the pending take writes nothing at all", () async {
    final stampsBefore = await database.select(database.ocptRowFieldVersionsTable).get();

    final pending = await readPending();

    expect(pending.take.takeNumber, 1);
    expect(pending.take.verdict, OcptTakeVerdict.undecided);
    expect(pending.media.linesOf(pending.take.id), hasLength(2));
    expect(await readTakes(), isEmpty);
    expect((await readMedia()).devices, isEmpty);
    expect((await readMedia()).lines, isEmpty);
    expect(
      await database.select(database.ocptRowFieldVersionsTable).get(),
      hasLength(stampsBefore.length),
    );
  });

  test("the lines shown are the very ones the creation then writes", () async {
    final pending = await readPending();

    final id = await onSet
        .createTake(database: database, shotId: "shot-1", shootingDayId: dayId, slateCode: "1/1")
        .valueOrFail;
    final written = await readMedia();

    expect(id, pending.take.id);
    expect(
      [for (final line in pending.media.linesOf(id)) (line.deviceId, line.loadId, line.fileNumber)],
      [for (final line in written.linesOf(id)) (line.deviceId, line.loadId, line.fileNumber)],
    );
    expect(
      [for (final device in pending.media.devices) (device.id, device.label)],
      [for (final device in written.devices) (device.id, device.label)],
    );
  });

  test("a gesture on the pending take creates it and applies, in one write", () async {
    final pending = await readPending();

    final outcome = await onSet.writeOnTake(
      database: database,
      pending: pending,
      takeId: pending.take.id,
      write: () => onSet.setTakeVerdict(
        database: database,
        takeId: pending.take.id,
        verdict: OcptTakeVerdict.good,
      ),
    );

    expect(outcome.isError, isFalse);
    final takes = await readTakes();
    expect(takes, hasLength(1));
    expect(takes.single.id, pending.take.id);
    expect(takes.single.verdict, OcptTakeVerdict.good);
    expect((await readMedia()).linesOf(pending.take.id), isNotEmpty);
  });

  test("a gesture of another service rides on the same creation", () async {
    final pending = await readPending();
    final camera = pending.media.camerasOf(pending.take.id).single.id;

    final outcome = await onSet.writeOnTake(
      database: database,
      pending: pending,
      takeId: pending.take.id,
      write: () => media.setVerdict(
        database: database,
        takeId: pending.take.id,
        deviceId: camera,
        verdict: OcptTakeVerdict.noGood,
      ),
    );

    expect(outcome.isError, isFalse);
    expect(await readTakes(), hasLength(1));
    expect((await readMedia()).lineOf(pending.take.id, camera)!.verdict, OcptTakeVerdict.noGood);
  });

  test("a gesture that fails leaves no take behind", () async {
    final pending = await readPending();

    final outcome = await onSet.writeOnTake(
      database: database,
      pending: pending,
      takeId: pending.take.id,
      write: () async => const OcptDatabaseOutcome(status: OcptDatabaseStatus.databaseError),
    );

    expect(outcome.isError, isTrue);
    expect(await readTakes(), isEmpty);
    expect((await readMedia()).devices, isEmpty);
    expect((await readMedia()).lines, isEmpty);
  });

  test("a gesture that raises leaves no take behind either", () async {
    final pending = await readPending();

    final outcome = await onSet.writeOnTake(
      database: database,
      pending: pending,
      takeId: pending.take.id,
      write: () async => throw StateError("boom"),
    );

    expect(outcome.isError, isTrue);
    expect(await readTakes(), isEmpty);
    expect((await readMedia()).lines, isEmpty);
  });

  test("a note on the pending take creates it with the note", () async {
    final pending = await readPending();

    final outcome = await onSet.writeOnTake(
      database: database,
      pending: pending,
      takeId: pending.take.id,
      write: () => tags.addTag(
        database: database,
        takeId: pending.take.id,
        choice: OcptTakeTagChoice.typed("late arrival"),
      ),
    );

    expect(outcome.isError, isFalse);
    expect(await readTakes(), hasLength(1));
    expect(await tags.loadTags(database: database).valueOrFail, hasLength(1));
  });

  test("a take deleted after the view was read is created afresh by the gesture", () async {
    final pending = await readPending();
    await onSet
        .writeOnTake(
          database: database,
          pending: pending,
          takeId: pending.take.id,
          write: () => onSet.setTakeVerdict(
            database: database,
            takeId: pending.take.id,
            verdict: OcptTakeVerdict.good,
          ),
        )
        .okOrFail;
    await onSet.deleteTake(database: database, takeId: pending.take.id).okOrFail;
    expect(await readTakes(), isEmpty);

    final back = await readPending();
    expect(back.take.id, pending.take.id);
    expect(back.take.verdict, OcptTakeVerdict.undecided);

    await onSet
        .writeOnTake(
          database: database,
          pending: back,
          takeId: back.take.id,
          write: () =>
              onSet.setTakeCircled(database: database, takeId: back.take.id, isCircled: true),
        )
        .okOrFail;

    final takes = await readTakes();
    expect(takes, hasLength(1));
    // Nothing of the tombstoned take survives: the circled one is a fresh row.
    expect(takes.single.verdict, OcptTakeVerdict.undecided);
    expect(takes.single.isCircled, isTrue);
  });

  test("a gesture on a take that is not the pending one runs as it is", () async {
    final pending = await readPending();
    var ran = false;

    await onSet
        .writeOnTake(
          database: database,
          pending: pending,
          takeId: "another-take",
          write: () async {
            ran = true;

            return okWrite();
          },
        )
        .okOrFail;

    expect(ran, isTrue);
    expect(await readTakes(), isEmpty);
  });
}
