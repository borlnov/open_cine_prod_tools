// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_notes_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_take_cascade_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';

import '../../../ocpt_result_expectations.dart';

/// Run the tests of the service of the continuity notes.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  Future<String> deviceId() async => "device-a";
  Future<String> otherDeviceId() async => "device-b";

  final notes = OcptOnSetNotesService(logger: const SilentLogger(), deviceId: deviceId);
  final otherNotes = OcptOnSetNotesService(logger: const SilentLogger(), deviceId: otherDeviceId);

  late OcptProjectDatabase database;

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
        .into(database.ocptScenesTable)
        .insert(
          OcptScenesTableCompanion.insert(
            id: "scene-1",
            screenplayId: "screenplay-1",
            position: 0,
            heading: "INT. KITCHEN - DAY",
            charStart: 0,
            charEnd: 20,
          ),
        );
    await database
        .into(database.ocptRolesTable)
        .insert(
          OcptRolesTableCompanion.insert(id: "role-1", name: "MARC", kind: OcptRoleKind.speaking),
        );
  });

  tearDown(() async {
    await database.close();
  });

  Future<List<OcptOnSetNoteRow>> rows() => database.select(database.ocptOnSetNotesTable).get();

  test("a note on a shot keeps its topic, its character and a trimmed text", () async {
    await notes
        .createNote(
          database: database,
          shotId: "shot-1",
          topic: OcptOnSetTopic.costume,
          roleId: "role-1",
          body: "  Blue shirt, sleeves up ",
        )
        .okOrFail;

    final stored = (await rows()).single;
    expect(stored.shotId, "shot-1");
    expect(stored.sceneId, isNull);
    expect(stored.topic, OcptOnSetTopic.costume);
    expect(stored.roleId, "role-1");
    expect(stored.body, "Blue shirt, sleeves up");
    expect(stored.isDeleted, isFalse);
    final loaded = await notes.loadNotes(database: database).valueOrFail;
    expect(loaded.single.id, stored.id);
    expect(loaded.single.isOfShot, isTrue);
  });

  test("a note on a sequence has no shot", () async {
    await notes
        .createNote(
          database: database,
          sceneId: "scene-1",
          topic: OcptOnSetTopic.setDressing,
          body: "Glass on the table",
        )
        .okOrFail;

    final stored = (await rows()).single;
    expect(stored.sceneId, "scene-1");
    expect(stored.shotId, isNull);
  });

  test("a note about both a shot and a sequence, or neither, writes nothing", () async {
    await notes
        .createNote(
          database: database,
          shotId: "shot-1",
          sceneId: "scene-1",
          topic: OcptOnSetTopic.props,
          body: "Cup",
        )
        .okOrFail;
    await notes.createNote(database: database, topic: OcptOnSetTopic.props, body: "Cup").okOrFail;

    expect(await rows(), isEmpty);
  });

  test("an empty text writes nothing", () async {
    await notes
        .createNote(
          database: database,
          shotId: "shot-1",
          topic: OcptOnSetTopic.continuity,
          body: "   ",
        )
        .okOrFail;

    expect(await rows(), isEmpty);
  });

  test("a note is edited: its text, its topic, its character and what it is about", () async {
    await notes
        .createNote(
          database: database,
          shotId: "shot-1",
          topic: OcptOnSetTopic.continuity,
          roleId: "role-1",
          body: "Left hand",
        )
        .okOrFail;
    final id = (await rows()).single.id;

    await notes
        .updateNote(
          database: database,
          noteId: id,
          body: " Right hand ",
          topic: OcptOnSetTopic.props,
          isRoleCleared: true,
          sceneId: "scene-1",
        )
        .okOrFail;

    final stored = (await rows()).single;
    expect(stored.body, "Right hand");
    expect(stored.topic, OcptOnSetTopic.props);
    expect(stored.roleId, isNull);
    expect(stored.shotId, isNull);
    expect(stored.sceneId, "scene-1");
  });

  test("an empty text keeps the old one when editing", () async {
    await notes
        .createNote(
          database: database,
          shotId: "shot-1",
          topic: OcptOnSetTopic.continuity,
          body: "Left hand",
        )
        .okOrFail;
    final id = (await rows()).single.id;

    await notes.updateNote(database: database, noteId: id, body: "  ").okOrFail;

    expect((await rows()).single.body, "Left hand");
  });

  test("removing a note is a tombstone", () async {
    await notes
        .createNote(
          database: database,
          shotId: "shot-1",
          topic: OcptOnSetTopic.continuity,
          body: "Left hand",
        )
        .okOrFail;
    final id = (await rows()).single.id;

    await notes.removeNote(database: database, noteId: id).okOrFail;

    expect((await rows()).single.isDeleted, isTrue);
    expect(await notes.loadNotes(database: database).valueOrFail, isEmpty);
  });

  test("deleting the shot of a note buries it, and leaves a sequence's notes", () async {
    await notes
        .createNote(
          database: database,
          shotId: "shot-1",
          topic: OcptOnSetTopic.continuity,
          body: "On the shot",
        )
        .okOrFail;
    await notes
        .createNote(
          database: database,
          sceneId: "scene-1",
          topic: OcptOnSetTopic.continuity,
          body: "On the sequence",
        )
        .okOrFail;

    await database.transaction(
      () => OcptTakeCascadeOps.tombstoneTakesOfShots(
        database: database,
        shotIds: ["shot-1"],
        stamps: null,
      ),
    );

    final live = await notes.loadNotes(database: database).valueOrFail;
    expect(live.single.body, "On the sequence");
  });

  test("every write is stamped column by column", () async {
    await notes
        .createNote(
          database: database,
          shotId: "shot-1",
          topic: OcptOnSetTopic.continuity,
          body: "Left hand",
        )
        .okOrFail;

    final stamps = await database.select(database.ocptRowFieldVersionsTable).get();
    expect(stamps.where((stamp) => stamp.targetTableName == "on_set_notes"), isNotEmpty);
  });

  test("two devices editing the text of the same note both leave a stamp of their own", () async {
    await notes
        .createNote(
          database: database,
          shotId: "shot-1",
          topic: OcptOnSetTopic.continuity,
          body: "Left hand",
        )
        .okOrFail;
    final id = (await rows()).single.id;

    await notes.updateNote(database: database, noteId: id, body: "Left hand up").okOrFail;
    await otherNotes.updateNote(database: database, noteId: id, body: "Left hand down").okOrFail;

    final stamps = await database.select(database.ocptRowFieldVersionsTable).get();
    final bodyDevices = {
      for (final stamp in stamps)
        if (stamp.targetTableName == "on_set_notes" && stamp.rowId == id) stamp.deviceId,
    };
    expect(bodyDevices, containsAll(["device-a", "device-b"]));
    expect((await rows()).single.body, "Left hand down");
  });

  test("a read-only preview refuses the writes", () async {
    final preview = OcptProjectDatabase.memory(isPreview: true);
    addTearDown(preview.close);

    await notes
        .createNote(
          database: preview,
          shotId: "shot-1",
          topic: OcptOnSetTopic.continuity,
          body: "Left hand",
        )
        .okOrFail;

    expect(await preview.select(preview.ocptOnSetNotesTable).get(), isEmpty);
  });
}
