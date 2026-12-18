// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_tags_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_take_cascade_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';

import '../../../ocpt_result_expectations.dart';

/// Run the tests of the service of the notes of the takes.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  Future<String> deviceId() async => "device-a";
  Future<String> otherDeviceId() async => "device-b";

  final tags = OcptOnSetTagsService(logger: const SilentLogger(), deviceId: deviceId);
  final otherTags = OcptOnSetTagsService(logger: const SilentLogger(), deviceId: otherDeviceId);
  final onSet = OcptOnSetService(logger: const SilentLogger(), deviceId: deviceId);
  final schedule = OcptScheduleService(logger: const SilentLogger(), deviceId: deviceId);

  late OcptProjectDatabase database;
  late String dayId;
  late String takeId;

  final blur = OcptTakeTagChoice.phrase(ocptTakeTagPhraseOf("blur")!);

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
        .into(database.ocptRolesTable)
        .insert(
          OcptRolesTableCompanion.insert(id: "role-1", name: "MARC", kind: OcptRoleKind.speaking),
        );
    await database
        .into(database.ocptRecordingDevicesTable)
        .insert(
          OcptRecordingDevicesTableCompanion.insert(
            id: "cam-b",
            kind: OcptRecordingDeviceKind.camera,
          ),
        );
    await database
        .into(database.ocptRecordingDevicesTable)
        .insert(
          OcptRecordingDevicesTableCompanion.insert(
            id: "recorder",
            kind: OcptRecordingDeviceKind.soundRecorder,
          ),
        );
    await database
        .into(database.ocptRecordingInputsTable)
        .insert(OcptRecordingInputsTableCompanion.insert(id: "mic-1", deviceId: "recorder"));
    dayId = await schedule.createDay(database: database, date: DateTime(2026, 8, 10)).valueOrFail;
    takeId = await onSet
        .createTake(database: database, shotId: "shot-1", shootingDayId: dayId)
        .valueOrFail;
  });

  tearDown(() async {
    await database.close();
  });

  Future<List<OcptTakeTagRow>> rows() => database.select(database.ocptTakeTagsTable).get();

  test("a phrase is stored by its key, with its family and nothing it names", () async {
    await tags.addTag(database: database, takeId: takeId, choice: blur).okOrFail;

    final stored = (await rows()).single;
    expect(stored.takeId, takeId);
    expect(stored.phraseKey, "blur");
    expect(stored.label, "");
    expect(stored.family, OcptTakeTagFamily.image);
    expect(stored.roleId, isNull);
    expect(stored.deviceId, isNull);
    expect(stored.inputId, isNull);
    expect(stored.isDeleted, isFalse);
    expect(
      stored.id,
      ocptTakeTagId(
        takeId: takeId,
        key: ocptTakeTagKey(phraseKey: "blur", label: ""),
      ),
    );
    final loaded = await tags.loadTags(database: database).valueOrFail;
    expect(loaded.single.id, stored.id);
  });

  test("a typed text is trimmed and stored as typed, in the last family", () async {
    await tags
        .addTag(
          database: database,
          takeId: takeId,
          choice: OcptTakeTagChoice.typed("  Dog barking "),
        )
        .okOrFail;

    final stored = (await rows()).single;
    expect(stored.phraseKey, "");
    expect(stored.label, "Dog barking");
    expect(stored.family, OcptTakeTagFamily.other);
  });

  test("an empty text writes nothing", () async {
    await tags
        .addTag(database: database, takeId: takeId, choice: OcptTakeTagChoice.typed("   "))
        .okOrFail;

    expect(await rows(), isEmpty);
  });

  test("the same tag typed in another case is the same row", () async {
    await tags
        .addTag(database: database, takeId: takeId, choice: OcptTakeTagChoice.typed("Dog"))
        .okOrFail;
    await tags
        .addTag(database: database, takeId: takeId, choice: OcptTakeTagChoice.typed(" dOG "))
        .okOrFail;

    expect(await rows(), hasLength(1));
  });

  test("a tag that names a camera, a character or a microphone is another row", () async {
    await tags.addTag(database: database, takeId: takeId, choice: blur).okOrFail;
    await tags.addTag(database: database, takeId: takeId, choice: blur, cameraId: "cam-b").okOrFail;
    await tags.addTag(database: database, takeId: takeId, choice: blur, roleId: "role-1").okOrFail;
    await tags.addTag(database: database, takeId: takeId, choice: blur, inputId: "mic-1").okOrFail;

    expect(await rows(), hasLength(4));
  });

  test("two devices that add the same tag write the same row", () async {
    await tags.addTag(database: database, takeId: takeId, choice: blur, cameraId: "cam-b").okOrFail;
    await otherTags
        .addTag(database: database, takeId: takeId, choice: blur, cameraId: "cam-b")
        .okOrFail;

    expect(await rows(), hasLength(1));
  });

  test("removing a tag buries it and putting it back revives the same row", () async {
    await tags.addTag(database: database, takeId: takeId, choice: blur).okOrFail;
    final id = (await rows()).single.id;

    await tags.removeTag(database: database, tagId: id).okOrFail;
    expect((await rows()).single.isDeleted, isTrue);
    expect(await tags.loadTags(database: database).valueOrFail, isEmpty);

    await tags.addTag(database: database, takeId: takeId, choice: blur).okOrFail;
    final revived = (await rows()).single;
    expect(revived.id, id);
    expect(revived.isDeleted, isFalse);
    expect(await tags.loadTags(database: database).valueOrFail, hasLength(1));
  });

  test("tags come back in the order they were put on their take", () async {
    for (final key in ["blur", "framing", "reflection"]) {
      await tags
          .addTag(
            database: database,
            takeId: takeId,
            choice: OcptTakeTagChoice.phrase(ocptTakeTagPhraseOf(key)!),
          )
          .okOrFail;
    }

    final loaded = await tags.loadTags(database: database).valueOrFail;
    expect([for (final tag in loaded) tag.phraseKey], ["blur", "framing", "reflection"]);
  });

  test("a take that is gone takes no tag", () async {
    await tags.addTag(database: database, takeId: "missing", choice: blur).okOrFail;

    expect(await rows(), isEmpty);
  });

  test("every write is stamped column by column", () async {
    await tags.addTag(database: database, takeId: takeId, choice: blur).okOrFail;

    final stamps = await database.select(database.ocptRowFieldVersionsTable).get();
    expect(stamps.where((stamp) => stamp.targetTableName == "take_tags"), isNotEmpty);
  });

  test("deleting a take buries its tags", () async {
    await tags.addTag(database: database, takeId: takeId, choice: blur).okOrFail;
    await tags
        .addTag(database: database, takeId: takeId, choice: OcptTakeTagChoice.typed("dog"))
        .okOrFail;

    await onSet.deleteTake(database: database, takeId: takeId).okOrFail;

    expect(await tags.loadTags(database: database).valueOrFail, isEmpty);
    expect((await rows()).every((row) => row.isDeleted), isTrue);
  });

  test("deleting the shot of a take buries its tags", () async {
    await tags.addTag(database: database, takeId: takeId, choice: blur).okOrFail;

    await database.transaction(
      () => OcptTakeCascadeOps.tombstoneTakesOfShots(
        database: database,
        shotIds: ["shot-1"],
        stamps: null,
      ),
    );

    expect(await tags.loadTags(database: database).valueOrFail, isEmpty);
  });

  test("a read-only preview refuses the writes", () async {
    await tags.addTag(database: database, takeId: takeId, choice: blur).okOrFail;
    final preview = OcptProjectDatabase.memory(isPreview: true);
    addTearDown(preview.close);

    await tags.addTag(database: preview, takeId: takeId, choice: blur).okOrFail;

    expect(await preview.select(preview.ocptTakeTagsTable).get(), isEmpty);
  });
}
