// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_note.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_note_suggestions.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';

/// Run the tests of the proposals of earlier continuity note texts.
void main() {
  var counter = 0;

  OcptOnSetNote note(String body, {int minute = 0}) {
    counter++;

    return OcptOnSetNote(
      id: "note-$counter",
      sceneId: "scene-1",
      shotId: null,
      topic: OcptOnSetTopic.continuity,
      roleId: null,
      body: body,
      createdAt: DateTime.utc(2026, 12, 1, 9, minute),
      sortKey: "a$counter",
    );
  }

  test("an empty query proposes nothing", () {
    expect(ocptSearchOnSetNoteTexts(query: "  ", liveNotes: [note("Red scarf")]), isEmpty);
  });

  test("a word start matches, the case and the accents not counting", () {
    final notes = [note("Écharpe rouge, nouée à gauche"), note("Verre sur la table")];

    expect(ocptSearchOnSetNoteTexts(query: "ECHA", liveNotes: notes), [
      "Écharpe rouge, nouée à gauche",
    ]);
    expect(ocptSearchOnSetNoteTexts(query: "rou", liveNotes: notes), [
      "Écharpe rouge, nouée à gauche",
    ]);
    expect(ocptSearchOnSetNoteTexts(query: "arpe", liveNotes: notes), isEmpty);
  });

  test("a text starting with the query comes first, then the most written, then the latest", () {
    final notes = [
      note("Window open", minute: 1),
      note("Open window", minute: 2),
      note("Window open", minute: 3),
      note("Open door", minute: 4),
    ];

    expect(ocptSearchOnSetNoteTexts(query: "op", liveNotes: notes), [
      "Open door",
      "Open window",
      "Window open",
    ]);
  });

  test("a text typed in full is not proposed back, and one written twice is proposed once", () {
    final notes = [note("Glass full"), note("glass FULL"), note("Glass empty")];

    expect(ocptSearchOnSetNoteTexts(query: "glass", liveNotes: notes), [
      "Glass full",
      "Glass empty",
    ]);
    expect(ocptSearchOnSetNoteTexts(query: "glass empty", liveNotes: notes), isEmpty);
  });

  test("at most the asked count is proposed", () {
    final notes = [for (var i = 0; i < 6; i++) note("Prop $i", minute: i)];

    expect(ocptSearchOnSetNoteTexts(query: "pr", liveNotes: notes), hasLength(3));
    expect(ocptSearchOnSetNoteTexts(query: "pr", liveNotes: notes, count: 5), hasLength(5));
  });
}
