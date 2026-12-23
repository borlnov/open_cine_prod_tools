// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_note.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_places.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_builder.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_device_cell.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_source.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

import 'ocpt_script_report_test_doubles.dart';

/// Build the report of [dayIds] over [source], in shooting order.
OcptScriptReport _report(OcptScriptReportSource source, [List<String> dayIds = const ["day-1"]]) =>
    ocptBuildScriptReport(
      source: source,
      wording: reportWording,
      dayIds: dayIds,
      isShootingOrder: true,
      isScriptOrder: false,
    );

/// Run the tests of the shooting order of the script supervisor's report.
void main() {
  final day1 = reportDay("day-1", 1);
  final day2 = reportDay("day-2", 2);
  final camA = reportDevice("cam-a", OcptRecordingDeviceKind.camera);
  final camB = reportDevice("cam-b", OcptRecordingDeviceKind.camera);
  final recorder = reportDevice("rec", OcptRecordingDeviceKind.soundRecorder);

  group("the shots of a day", () {
    test("they come by their first take of the day, each with its heading", () {
      final first = reportShot("a", framing: "Marc enters", lens: "35 mm");
      final second = reportShot(
        "b",
        code: "1/2",
        framing: "Close on Léa",
        status: OcptShotStatus.retake,
        isMos: true,
        position: 1,
      );
      final other = reportShot("c", code: "2/1", sceneId: "scene-2", isAddedOnSet: true);
      final source = reportSource(
        days: [day1],
        episodes: [
          [
            reportSequence("scene-1", "1", [first, second]),
            reportSequence("scene-2", "2", [other], heading: "EXT. GARDEN - DAY"),
          ],
        ],
        placed: {
          "day-1": ["a", "b"],
        },
        setIdByDay: {"day-1": "set-1"},
        places: const OcptOnSetPlaces(
          locations: [],
          sets: [OcptOnSetSetRef(id: "set-1", locationId: "l", name: "Kitchen")],
        ),
        takes: [
          reportTake("b", 1, minute: 5),
          reportTake("c", 1, minute: 20),
          reportTake("a", 1, minute: 30),
        ],
      );

      final shots = _report(source).days.single.shots;

      expect(shots.map((shot) => shot.code), ["1/2", "2/1", "1/1"]);
      expect(shots.first.description, "Close on Léa");
      expect(shots.first.status, OcptShotStatus.retake);
      expect(shots.first.isMos, isTrue);
      expect(shots.first.sceneNumber, "1");
      expect(shots.first.sceneHeading, "INT. KITCHEN - DAY");
      expect(shots.first.setName, "Kitchen");
      expect(shots[1].isAddedOnSet, isTrue);
      expect(shots[1].setName, isNull);
      expect(shots[1].sceneHeading, "EXT. GARDEN - DAY");
      expect(shots.last.plannedLens, "35 mm");
    });

    test("a shot with takes that the schedule did not place that day is printed", () {
      final shot = reportShot("a");
      final source = reportSource(
        days: [day1],
        episodes: [
          [
            reportSequence("scene-1", "1", [shot]),
          ],
        ],
        takes: [reportTake("a", 1)],
      );

      expect(_report(source).days.single.shots.single.code, "1/1");
    });

    test("a planned sound-only shot is printed under its code, with its nature", () {
      final sound = reportShot(
        "s",
        code: "2/S1",
        sceneId: "scene-2",
        soundOnlyKind: OcptSoundOnlyKind.roomTone,
        framing: "Kitchen tone",
      );
      final source = reportSource(
        days: [day1],
        episodes: [
          [
            reportSequence("scene-2", "2", [sound]),
          ],
        ],
        takes: [reportTake("s", 1, kind: OcptTakeKind.soundOnly)],
      );

      final shot = _report(source).days.single.shots.single;

      expect(shot.code, "2 · Son seul 1");
      expect(shot.soundOnlyKind, OcptSoundOnlyKind.roomTone);
      expect(shot.shotSize, isEmpty);
      expect(shot.description, "Kitchen tone");
    });

    test("a shot shot on two days prints, in shooting order, each day's takes only", () {
      final shot = reportShot("a");
      final source = reportSource(
        days: [day1, day2],
        episodes: [
          [
            reportSequence("scene-1", "1", [shot]),
          ],
        ],
        takes: [
          reportTake("a", 1),
          reportTake("a", 2),
          reportTake("a", 3, dayId: "day-2", minute: 10),
        ],
      );

      final report = _report(source, const ["day-1", "day-2"]);

      expect(report.days.first.shots.single.takes.map((row) => row.takeNumber), [1, 2]);
      expect(report.days.last.shots.single.takes.map((row) => row.takeNumber), [3]);
      expect(report.days.first.shots.single.isRetaken, isFalse);
      expect(report.days.last.shots.single.isRetaken, isTrue);
    });

    test("the days come in the order of the schedule and an unknown day is left out", () {
      final shot = reportShot("a");
      final source = reportSource(
        days: [day1, day2],
        episodes: [
          [
            reportSequence("scene-1", "1", [shot]),
          ],
        ],
        takes: [reportTake("a", 1)],
      );

      final report = _report(source, const ["day-2", "gone", "day-1"]);

      expect(report.days.map((day) => day.dayNumber), [1, 2]);
      expect(_report(source, const ["gone"]).isEmpty, isTrue);
    });
  });

  group("the table of takes", () {
    final shot = reportShot("a");
    final sequences = [
      [
        reportSequence("scene-1", "1", [shot]),
      ],
    ];

    test("a take carries its number, ring, time, length and verdict", () {
      final source = reportSource(
        days: [day1],
        episodes: sequences,
        takes: [
          reportTake(
            "a",
            2,
            minute: 20,
            isCircled: true,
            durationMs: 41000,
            verdict: OcptTakeVerdict.good,
          ),
          reportTake("a", 1, minute: 10, verdict: OcptTakeVerdict.noGood),
        ],
      );

      final rows = _report(source).days.single.shots.single.takes;

      expect(rows.map((row) => row.takeNumber), [1, 2]);
      expect(rows.first.isCircled, isFalse);
      expect(rows.first.verdict, OcptTakeVerdict.noGood);
      expect(rows.last.isCircled, isTrue);
      expect(rows.last.durationMs, 41000);
      expect(rows.last.recordedAt, DateTime(2026, 3, 1, 9, 20));
      expect(rows.last.dayNumber, 1);
    });

    test("the columns are the devices with a line that day, cameras then recorders", () {
      final source = reportSource(
        days: [day1],
        episodes: sequences,
        takes: [reportTake("a", 1)],
        devices: [recorder, camB, camA],
        lines: [reportLine("a-t1", "rec", "0001"), reportLine("a-t1", "cam-a", "C001")],
      );

      final day = _report(source).days.single;

      expect(day.columns.map((device) => device.id), ["cam-a", "rec"]);
    });

    test(
      "a cell holds the reel, the number, the lens and the opinion; a device with no line is empty",
      () {
        final source = reportSource(
          days: [day1],
          episodes: sequences,
          takes: [reportTake("a", 1), reportTake("a", 2)],
          devices: [camA, camB],
          loads: [reportLoad("A003", "cam-a")],
          lines: [
            reportLine(
              "a-t1",
              "cam-a",
              "C011",
              loadId: "load-A003",
              lens: "50 mm",
              verdict: OcptTakeVerdict.good,
            ),
            reportLine("a-t2", "cam-a", "C012", loadId: "load-A003", isVerified: false),
            reportLine("a-t2", "cam-b", "D001", verdict: OcptTakeVerdict.noGood),
          ],
        );

        final rows = _report(source).days.single.shots.single.takes;
        final cell = rows.first.cells.first!;

        expect([cell.reel, cell.number, cell.lens], ["A003", "C011", "50 mm"]);
        expect(cell.opinion, OcptTakeVerdict.good);
        expect(cell.isVerified, isTrue);
        expect(rows.first.cells.last, isNull);
        expect(rows.last.cells.first!.isVerified, isFalse);
        expect(rows.last.cells.last!.reel, isEmpty);
        expect(rows.last.cells.last!.opinion, OcptTakeVerdict.noGood);
      },
    );

    test("a take shot without sound says so in the recorder cell", () {
      final source = reportSource(
        days: [day1],
        episodes: sequences,
        takes: [reportTake("a", 1), reportTake("a", 2, isMos: true)],
        devices: [camA, recorder],
        lines: [
          reportLine("a-t1", "cam-a", "C001"),
          reportLine("a-t1", "rec", "0001"),
          reportLine("a-t2", "cam-a", "C002"),
        ],
      );

      final rows = _report(source).days.single.shots.single.takes;

      expect(rows.first.cells.last!.isNoSound, isFalse);
      expect(rows.last.cells.last!.isNoSound, isTrue);
      expect(rows.last.isNoSoundInNotes, isFalse);
    });

    test("with no recorder column, a take shot without sound says so in its notes", () {
      final source = reportSource(
        days: [day1],
        episodes: sequences,
        takes: [reportTake("a", 1, isMos: true)],
        devices: [camA],
        lines: [reportLine("a-t1", "cam-a", "C001")],
      );

      expect(_report(source).days.single.shots.single.takes.single.isNoSoundInNotes, isTrue);
    });

    test("the notes are the tags as the screen words them, then the photos", () {
      final source = reportSource(
        days: [day1],
        episodes: sequences,
        takes: [reportTake("a", 1)],
        tags: [
          reportTag("tag-blur", "a-t1"),
          reportTag("tag-mic", "a-t1"),
          reportTag("lost", "a-t1"),
        ],
        photos: [reportPhoto("p1", "a-t1"), reportPhoto("p2", "a-t1")],
      );

      final row = _report(source).days.single.shots.single.takes.single;

      expect(row.tags, ["Flou", "Frottement micro · HF Marc"]);
      expect(row.photoCount, 2);
    });

    test("every take is printed whatever its verdict or ring", () {
      final source = reportSource(
        days: [day1],
        episodes: sequences,
        takes: [
          reportTake("a", 1, verdict: OcptTakeVerdict.noGood),
          reportTake("a", 2),
          reportTake("a", 3, isCircled: true),
        ],
      );

      expect(_report(source).days.single.shots.single.takes, hasLength(3));
    });
  });

  group("the sound-only takes", () {
    final first = reportShot("a");
    final second = reportShot("b", code: "1/2", position: 1);
    final other = reportShot("c", code: "2/1", sceneId: "scene-2");
    final sequences = [
      [
        reportSequence("scene-1", "1", [first, second]),
        reportSequence("scene-2", "2", [other]),
      ],
    ];

    OcptScriptReportSource sourceOf(
      List<OcptTake> improvised, {
      List<OcptOnSetNote> notes = const [],
    }) => reportSource(
      days: [day1],
      episodes: sequences,
      takes: [reportTake("a", 1, minute: 1), reportTake("b", 1, minute: 2)],
      improvised: improvised,
      notes: notes,
      places: const OcptOnSetPlaces(
        locations: [OcptOnSetLocationRef(id: "loc-1", name: "Farm")],
        sets: [OcptOnSetSetRef(id: "set-1", locationId: "loc-1", name: "Barn")],
      ),
    );

    test("lines go under their shot, with their title, file, verdict, ring and notes", () {
      final source = reportSource(
        days: [day1],
        episodes: sequences,
        takes: [reportTake("a", 1, minute: 1)],
        improvised: [
          reportImprovised(
            1,
            shotId: "a",
            minute: 30,
            verdict: OcptTakeVerdict.good,
            isCircled: true,
            durationMs: 5000,
          ),
        ],
        devices: [recorder],
        loads: [reportLoad("261209", "rec")],
        lines: [
          reportLine(
            "sound-day-1-1",
            "rec",
            "0004",
            loadId: "load-261209",
            isVerified: false,
            verdict: OcptTakeVerdict.noGood,
          ),
        ],
        tags: [reportTag("tag-blur", "sound-day-1-1")],
      );

      final shot = _report(source).days.single.shots.single;
      final sound = shot.soundTakes.single;

      expect(sound.title, "J1 · Son seul 1");
      expect(sound.files, const [
        OcptScriptReportDeviceCell(
          reel: "261209",
          number: "0004",
          isVerified: false,
          lens: "",
          opinion: OcptTakeVerdict.noGood,
        ),
      ]);
      expect(sound.verdict, OcptTakeVerdict.good);
      expect(sound.isCircled, isTrue);
      expect(sound.durationMs, 5000);
      expect(sound.tags, ["Flou"]);
    });

    test("lines attached to a sequence go after its last printed shot, once", () {
      final source = sourceOf([
        reportImprovised(1, sceneIds: ["scene-1"]),
        reportImprovised(2, sceneIds: ["scene-1", "scene-2"], minute: 5),
      ]);

      final shots = _report(source).days.single.shots;

      expect(shots.first.sequenceSoundTakes, isEmpty);
      expect(shots.last.sequenceSoundTakes.map((take) => take.title), [
        "J1 · Son seul 1",
        "J1 · Son seul 2",
      ]);
      expect(_report(source).days.single.closingTakes, isEmpty);
    });

    test("lines of a sequence with no printed shot, and every other nature, close the list", () {
      final source = sourceOf([
        reportImprovised(1, sceneIds: ["scene-9"]),
        reportImprovised(
          2,
          kind: OcptSoundOnlyKind.ambience,
          shotId: "a",
          locationId: "loc-1",
          setId: "set-1",
        ),
        reportImprovised(3, kind: OcptSoundOnlyKind.effect, sceneIds: ["scene-1"]),
        reportImprovised(4, kind: OcptSoundOnlyKind.roomTone, label: "tone"),
      ]);

      final day = _report(source).days.single;

      expect(day.closingTakes.map((take) => take.title), [
        "J1 · Son seul 1",
        "J1 · Son seul 2",
        "J1 · Son seul 3",
        "J1 · Son seul 4",
      ]);
      expect(day.closingTakes[1].attachment.locationName, "Farm");
      expect(day.closingTakes[1].attachment.setName, "Barn");
      expect(day.closingTakes[1].attachment.shotCode, "1/1");
      expect(day.closingTakes[2].attachment.sceneNumbers, ["1"]);
      expect(day.closingTakes[3].attachment.isEmpty, isTrue);
      expect(day.closingTakes[3].label, "tone");
      expect(day.shots.expand((shot) => shot.soundTakes), isEmpty);
      expect(day.shots.expand((shot) => shot.sequenceSoundTakes), isEmpty);
    });

    test("a take of lines whose shot has no take that day goes by its sequence", () {
      final source = sourceOf([reportImprovised(1, shotId: "c")]);

      final day = _report(source).days.single;

      expect(day.shots.expand((shot) => shot.sequenceSoundTakes), isEmpty);
      expect(day.closingTakes.single.title, "J1 · Son seul 1");
    });

    test("nothing is lost and nothing is twice", () {
      final improvised = [
        reportImprovised(1, shotId: "a"),
        reportImprovised(2, sceneIds: ["scene-1"]),
        reportImprovised(3, kind: OcptSoundOnlyKind.effect),
        reportImprovised(4, sceneIds: ["scene-9"]),
      ];
      final source = sourceOf(improvised);

      final day = _report(source).days.single;
      final titles = [
        for (final shot in day.shots) ...[
          ...shot.soundTakes.map((take) => take.takeId),
          ...shot.sequenceSoundTakes.map((take) => take.takeId),
        ],
        ...day.closingTakes.map((take) => take.takeId),
      ];

      expect(titles..sort(), improvised.map((take) => take.id).toList()..sort());
    });

    test("a sound-only take of another day is not listed", () {
      final source = sourceOf([
        reportImprovised(1, dayId: "day-2", kind: OcptSoundOnlyKind.effect),
      ]);

      expect(_report(source).days.single.closingTakes, isEmpty);
    });
  });

  group("the continuity notes", () {
    final first = reportShot("a");
    final second = reportShot("b", code: "1/2", position: 1);

    test("only dialogue, axis and editing are printed, under the shot or after the sequence", () {
      final source = reportSource(
        days: [day1],
        episodes: [
          [
            reportSequence("scene-1", "1", [first, second]),
          ],
        ],
        takes: [reportTake("a", 1, minute: 1), reportTake("b", 1, minute: 2)],
        notes: [
          reportNote("line changed", shotId: "a"),
          reportNote("crosses axis", shotId: "a", topic: OcptOnSetTopic.axis),
          reportNote("wears a red coat", shotId: "a", topic: OcptOnSetTopic.costume),
          reportNote("hand on the door", shotId: "b", topic: OcptOnSetTopic.continuity),
          reportNote("cut on the look", sceneId: "scene-1", topic: OcptOnSetTopic.editing),
          reportNote("props on the table", sceneId: "scene-1", topic: OcptOnSetTopic.props),
        ],
      );

      final shots = _report(source).days.single.shots;

      expect(shots.first.notes.map((note) => note.body), ["line changed", "crosses axis"]);
      expect(shots.first.sequenceNotes, isEmpty);
      expect(shots.last.notes, isEmpty);
      expect(shots.last.sequenceNotes.map((note) => note.body), ["cut on the look"]);
      expect(shots.last.sequenceNotes.single.isOfSequence, isTrue);
    });
  });
}
