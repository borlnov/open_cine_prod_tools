// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_note.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_all_shots.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_continuity.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';

import 'ocpt_on_set_rules_test_doubles.dart';

/// Build a note about [topic], on a shot or a sequence.
OcptOnSetNote _note(
  String id,
  OcptOnSetTopic topic, {
  String? shotId,
  String? sceneId,
  String? roleId,
}) => OcptOnSetNote(
  id: id,
  sceneId: sceneId,
  shotId: shotId,
  topic: topic,
  roleId: roleId,
  body: "Body $id",
  createdAt: DateTime.utc(2026, 12),
  sortKey: id,
);

/// Run the tests of the rules of the continuity view and of the "All shots" sheet.
void main() {
  final sequence = onSetRuleSequence(
    sceneId: "scene-1",
    number: "2",
    heading: "ext. gare - jour",
    charStart: 0,
    charEnd: 10,
    shots: [
      onSetRuleShot(id: "shot-1", characters: ["MARC"], roleIds: ["role-marc"]),
      onSetRuleShot(
        id: "shot-2",
        characters: ["MARC", "MARIE"],
        roleIds: ["role-marc", "role-marie"],
      ),
    ],
  );

  group("the continuity view", () {
    final notes = [
      _note("a", OcptOnSetTopic.props, sceneId: "scene-1"),
      _note("b", OcptOnSetTopic.costume, shotId: "shot-1", roleId: "role-marc"),
      _note("c", OcptOnSetTopic.costume, shotId: "shot-2", roleId: "role-marie"),
      _note("d", OcptOnSetTopic.props, sceneId: "scene-other"),
      _note("e", OcptOnSetTopic.axis, shotId: "shot-elsewhere"),
    ];

    test("a sequence holds the notes about it and about any of its shots", () {
      final ofSequence = ocptOnSetNotesOfSequence(notes: notes, sequence: sequence);

      expect(ofSequence.map((note) => note.id), ["a", "b", "c"]);
    });

    test("the notes are grouped by topic in the order of the topics, empty topics left out", () {
      final groups = ocptOnSetContinuityGroups(notes: notes.take(3));

      expect(groups.map((group) => group.topic), [OcptOnSetTopic.costume, OcptOnSetTopic.props]);
      expect(groups.first.notes.map((note) => note.id), ["b", "c"]);
    });

    test("a character filter keeps the notes naming that character", () {
      final groups = ocptOnSetContinuityGroups(notes: notes.take(3), roleId: "role-marie");

      expect(groups.single.notes.single.id, "c");
    });

    test("the characters are those of the shots, then those only a note names", () {
      final characters = ocptOnSetSequenceCharacters(
        sequence: sequence,
        notes: [_note("f", OcptOnSetTopic.costume, sceneId: "scene-1", roleId: "role-paul")],
        nameOfRole: (roleId) => roleId == "role-paul" ? "PAUL" : null,
      );

      expect(characters.map((character) => character.name), ["MARC", "MARIE", "PAUL"]);
    });

    test("the rank of a shot counts the image shots of its sequence", () {
      expect(ocptOnSetShotRankIn(sequence, "shot-2"), 2);
      expect(ocptOnSetShotRankIn(sequence, "missing"), isNull);
    });
  });

  group("the All shots sheet", () {
    final shotList = onSetRuleShotList([
      onSetRuleSequence(
        sceneId: "scene-1",
        number: "1",
        heading: "int. kitchen - day",
        charStart: 0,
        charEnd: 10,
        shots: [
          onSetRuleShot(id: "s1", status: OcptShotStatus.shot, shotSize: "Close-up"),
          onSetRuleShot(id: "s2"),
        ],
      ),
      onSetRuleSequence(
        sceneId: "scene-2",
        number: "2",
        heading: "ext. garden - night",
        charStart: 11,
        charEnd: 20,
        shots: [onSetRuleShot(id: "s3")],
      ),
    ]);

    List<OcptOnSetAllShotsGroup> run({
      String query = "",
      bool isShotOnly = false,
      String? sceneId,
      Set<String> withTakes = const {},
    }) => ocptOnSetAllShots(
      shotLists: [shotList],
      query: query,
      isShotOnly: isShotOnly,
      sceneId: sceneId,
      searchTextOf: (shot) => "${shot.id} ${shot.shotSize}",
      hasTakesOf: (shot) => withTakes.contains(shot.id),
    );

    List<String> ids(List<OcptOnSetAllShotsGroup> groups) => [
      for (final group in groups)
        for (final shot in group.shots) shot.id,
    ];

    test("everything is listed by sequence when nothing narrows it", () {
      final groups = run();

      expect(groups.map((group) => group.heading), [
        "1 · INT. KITCHEN - DAY",
        "2 · EXT. GARDEN - NIGHT",
      ]);
      expect(ids(groups), ["s1", "s2", "s3"]);
    });

    test("shot only keeps the validated shots and those with a take", () {
      expect(ids(run(isShotOnly: true)), ["s1"]);
      expect(ids(run(isShotOnly: true, withTakes: {"s3"})), ["s1", "s3"]);
    });

    test("a query matches the start of a word, the case and the accents not counting", () {
      expect(ids(run(query: "WID")), ["s2", "s3"]);
      expect(ids(run(query: "close")), ["s1"]);
      expect(ids(run(query: "ide")), isEmpty);
      expect(ids(run(query: "wide s3")), ["s3"]);
    });

    test("a sequence can be chosen, and a sequence with no match disappears", () {
      expect(ids(run(sceneId: "scene-2")), ["s3"]);
      expect(run(query: "close").length, 1);
    });
  });
}
