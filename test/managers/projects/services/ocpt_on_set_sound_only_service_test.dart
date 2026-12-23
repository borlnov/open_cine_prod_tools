// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_media_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_sound_only_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_take_cascade_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sound_only_take.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_kind.dart';

import '../../../ocpt_result_expectations.dart';

/// Run the tests of the service of the sound-only takes improvised on set.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  Future<String> deviceId() async => "device-a";

  final soundOnly = OcptOnSetSoundOnlyService(logger: const SilentLogger(), deviceId: deviceId);
  final onSet = OcptOnSetService(logger: const SilentLogger(), deviceId: deviceId);
  final media = OcptOnSetMediaService(logger: const SilentLogger(), deviceId: deviceId);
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
    await database
        .into(database.ocptShotsTable)
        .insert(
          OcptShotsTableCompanion.insert(
            id: "shot-sound",
            screenplayId: "screenplay-1",
            position: 1,
            soundOnlyKind: const Value(OcptSoundOnlyKind.ambience),
            framing: const Value("Hall"),
          ),
        );
    dayId = await schedule.createDay(database: database, date: DateTime(2026, 8, 10)).valueOrFail;
  });

  tearDown(() async {
    await database.close();
  });

  Future<List<OcptTake>> takes() => onSet.loadTakes(database: database).valueOrFail;

  test("improvised sound-only takes are numbered per day across natures", () async {
    final first = await soundOnly
        .createSoundOnly(database: database, shootingDayId: dayId, kind: OcptSoundOnlyKind.ambience)
        .valueOrFail;
    final second = await soundOnly
        .createSoundOnly(
          database: database,
          shootingDayId: dayId,
          kind: OcptSoundOnlyKind.wildLines,
        )
        .valueOrFail;

    final all = await takes();
    expect(all.map((take) => take.takeNumber).toSet(), {1, 2});
    final one = all.firstWhere((take) => take.id == first);
    expect(one.kind, OcptTakeKind.soundOnly);
    expect(one.soundOnlyKind, OcptSoundOnlyKind.ambience);
    expect(one.isImprovisedSoundOnly, isTrue);
    expect(first, ocptSoundOnlyTakeId(shootingDayId: dayId, takeNumber: 1));
    expect(second, ocptSoundOnlyTakeId(shootingDayId: dayId, takeNumber: 2));
  });

  test("a sound-only take is born with the recorder Son and no camera line", () async {
    final id = await soundOnly
        .createSoundOnly(database: database, shootingDayId: dayId, kind: OcptSoundOnlyKind.roomTone)
        .valueOrFail;

    final state = await media.loadMedia(database: database).valueOrFail;
    final lines = state.linesOf(id);
    expect(lines, hasLength(1));
    expect(state.deviceOf(lines.single.deviceId)!.label, "Son");
    expect(lines.single.fileNumber, "0001");
  });

  test("a second sound-only take consumes the next number of the recorder", () async {
    final first = await soundOnly
        .createSoundOnly(database: database, shootingDayId: dayId, kind: OcptSoundOnlyKind.ambience)
        .valueOrFail;
    final second = await soundOnly
        .createSoundOnly(database: database, shootingDayId: dayId, kind: OcptSoundOnlyKind.ambience)
        .valueOrFail;

    final state = await media.loadMedia(database: database).valueOrFail;
    expect(state.linesOf(first).single.fileNumber, "0001");
    expect(state.linesOf(second).single.fileNumber, "0002");
  });

  test("the attachments proposed are written with the take", () async {
    final id = await soundOnly
        .createSoundOnly(
          database: database,
          shootingDayId: dayId,
          kind: OcptSoundOnlyKind.wildLines,
          attachments: const OcptSoundOnlyAttachments(shotId: "shot-1"),
        )
        .valueOrFail;

    final take = (await takes()).firstWhere((candidate) => candidate.id == id);
    expect(take.shotId, "shot-1");
    expect(take.isImprovisedSoundOnly, isTrue);
  });

  test("attachments are replaced as a whole and can be taken off", () async {
    final id = await soundOnly
        .createSoundOnly(database: database, shootingDayId: dayId, kind: OcptSoundOnlyKind.effect)
        .valueOrFail;
    await database
        .into(database.ocptLocationsTable)
        .insert(OcptLocationsTableCompanion.insert(id: "location-1", name: "Hall"));
    await soundOnly
        .setAttachments(
          database: database,
          takeId: id,
          attachments: const OcptSoundOnlyAttachments(shotId: "shot-1", locationId: "location-1"),
        )
        .okOrFail;

    var take = (await takes()).firstWhere((candidate) => candidate.id == id);
    expect(take.shotId, "shot-1");
    expect(take.locationId, "location-1");

    await soundOnly
        .setAttachments(
          database: database,
          takeId: id,
          attachments: const OcptSoundOnlyAttachments(locationId: "location-1"),
        )
        .okOrFail;

    take = (await takes()).firstWhere((candidate) => candidate.id == id);
    expect(take.shotId, isNull);
    expect(take.locationId, "location-1");
  });

  test("the label is written", () async {
    final id = await soundOnly
        .createSoundOnly(database: database, shootingDayId: dayId, kind: OcptSoundOnlyKind.ambience)
        .valueOrFail;

    await soundOnly.setLabel(database: database, takeId: id, label: "Birds").okOrFail;

    final take = (await takes()).firstWhere((candidate) => candidate.id == id);
    expect(take.label, "Birds");
  });

  test("a take of a planned sound-only shot is keyed on its shot and copies its nature", () async {
    final id = await onSet
        .createTake(database: database, shotId: "shot-sound", shootingDayId: dayId)
        .valueOrFail;

    final take = (await takes()).firstWhere((candidate) => candidate.id == id);
    expect(take.shotId, "shot-sound");
    expect(take.kind, OcptTakeKind.soundOnly);
    expect(take.soundOnlyKind, OcptSoundOnlyKind.ambience);
    expect(take.label, "Hall");
    expect(take.isImprovisedSoundOnly, isFalse);
  });

  test("an improvised take attached to a shot does not count among its takes", () async {
    await soundOnly
        .createSoundOnly(
          database: database,
          shootingDayId: dayId,
          kind: OcptSoundOnlyKind.wildLines,
          attachments: const OcptSoundOnlyAttachments(shotId: "shot-1"),
        )
        .okOrFail;

    final picture = await onSet
        .createTake(database: database, shotId: "shot-1", shootingDayId: dayId, slateCode: "1")
        .valueOrFail;

    final take = (await takes()).firstWhere((candidate) => candidate.id == picture);
    expect(take.takeNumber, 1);
    expect(take.kind, OcptTakeKind.picture);
  });

  test("deleting a take buries it and its links, never erases the row", () async {
    final id = await soundOnly
        .createSoundOnly(database: database, shootingDayId: dayId, kind: OcptSoundOnlyKind.ambience)
        .valueOrFail;

    await onSet.deleteTake(database: database, takeId: id).okOrFail;

    expect((await takes()).where((take) => take.id == id), isEmpty);
    final rows = await database.select(database.ocptTakesTable).get();
    expect(rows.singleWhere((row) => row.id == id).isDeleted, isTrue);
  });

  test("burying the takes of a shot keeps the improvised one and detaches it", () async {
    final improvised = await soundOnly
        .createSoundOnly(
          database: database,
          shootingDayId: dayId,
          kind: OcptSoundOnlyKind.wildLines,
          attachments: const OcptSoundOnlyAttachments(shotId: "shot-1"),
        )
        .valueOrFail;
    final picture = await onSet
        .createTake(database: database, shotId: "shot-1", shootingDayId: dayId, slateCode: "1")
        .valueOrFail;

    final owned = await OcptTakeCascadeOps.liveTakesOfShots(
      database: database,
      shotIds: const ["shot-1"],
    );
    expect(owned.map((take) => take.id), [picture]);

    await OcptTakeCascadeOps.tombstoneTakesOfShots(
      database: database,
      shotIds: const ["shot-1"],
      stamps: null,
    );

    final live = await takes();
    expect(live.where((take) => take.id == picture), isEmpty);
    final kept = live.firstWhere((take) => take.id == improvised);
    expect(kept.shotId, isNull);
    expect(kept.isImprovisedSoundOnly, isTrue);
  });

  test("a read-only preview refuses to create a sound-only take", () async {
    final preview = OcptProjectDatabase.memory(isPreview: true);
    addTearDown(preview.close);

    final outcome = await soundOnly.createSoundOnly(
      database: preview,
      shootingDayId: dayId,
      kind: OcptSoundOnlyKind.ambience,
    );

    expect(outcome.value, isNull);
    expect(await preview.select(preview.ocptTakesTable).get(), isEmpty);
  });
}
