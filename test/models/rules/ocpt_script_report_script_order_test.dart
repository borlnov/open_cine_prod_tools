// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_builder.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_shot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_source.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

import 'ocpt_script_report_test_doubles.dart';

/// Build the report of [dayIds] over [source] in the orders asked for.
OcptScriptReport _report(
  OcptScriptReportSource source, {
  List<String> dayIds = const ["day-1", "day-2", "day-3"],
  bool shooting = false,
  bool script = true,
}) => ocptBuildScriptReport(
  source: source,
  wording: reportWording,
  dayIds: dayIds,
  isShootingOrder: shooting,
  isScriptOrder: script,
);

/// Run the tests of the script order of the script supervisor's report.
void main() {
  final day1 = reportDay("day-1", 1);
  final day2 = reportDay("day-2", 2);
  final day3 = reportDay("day-3", 3);
  final shotA = reportShot("a", lens: "35 mm");
  final shotB = reportShot("b", code: "1/2", position: 1);
  final shotC = reportShot("c", code: "2/1", sceneId: "scene-2");

  /// Build a source whose shots are shot as the tests below say.
  OcptScriptReportSource sourceOf({
    List<List<OcptSceneShotSequence>>? episodes,
    List<OcptTake>? takes,
    List<OcptTake> improvised = const [],
  }) => reportSource(
    days: [day1, day2, day3],
    episodes:
        episodes ??
        [
          [
            reportSequence("scene-1", "1", [shotA, shotB]),
            reportSequence("scene-2", "2", [shotC]),
          ],
        ],
    takes:
        takes ??
        [
          reportTake("c", 1, minute: 1),
          reportTake("a", 1, dayId: "day-2", minute: 2, isCircled: true, durationMs: 9000),
          reportTake(
            "a",
            2,
            dayId: "day-3",
            minute: 3,
            verdict: OcptTakeVerdict.good,
            durationMs: 4000,
          ),
          reportTake("b", 1, dayId: "day-2", minute: 4),
        ],
    improvised: improvised,
  );

  group("the script order", () {
    test(
      "the whole film comes in a row: one heading per shot, with its takes of every printed day",
      () {
        final report = _report(sourceOf());
        final order = report.scriptOrder!;

        expect(order.sequences.map((sequence) => sequence.number), ["1", "2"]);
        expect(order.sequences.first.heading, "INT. KITCHEN - DAY");
        expect(order.sequences.first.shots.map((shot) => shot.code), ["1/1", "1/2"]);
        expect(order.sequences.first.shots.first.takes.map((row) => row.dayNumber), [2, 3]);
        expect(order.sequences.first.shots.first.takes.map((row) => row.takeNumber), [1, 2]);
        expect(report.days.every((day) => day.shots.isEmpty), isTrue);
      },
    );

    test("with several days the table has a day column, with one day it has none", () {
      expect(_report(sourceOf()).scriptOrder!.hasDayColumn, isTrue);
      expect(_report(sourceOf(), dayIds: const ["day-2"]).scriptOrder!.hasDayColumn, isFalse);
    });

    test("the useful time and the retake read over the printed days", () {
      final both = _report(sourceOf(), dayIds: const ["day-2", "day-3"]);
      final one = _report(sourceOf(), dayIds: const ["day-3"]);

      final shotBoth = both.scriptOrder!.sequences.first.shots.first;
      final shotOne = one.scriptOrder!.sequences.first.shots.single;

      expect(shotBoth.usefulMs, 9000);
      expect(shotBoth.isRetaken, isTrue);
      expect(shotOne.usefulMs, 4000);
      expect(shotOne.isRetaken, isFalse);
    });

    test("only the shots with a take in the printed days appear", () {
      final report = _report(sourceOf(), dayIds: const ["day-1"]);

      expect(report.scriptOrder!.sequences.single.shots.single.code, "2/1");
    });

    test("the device columns are those of the printed days", () {
      final camA = reportDevice("cam-a", OcptRecordingDeviceKind.camera);
      final camB = reportDevice("cam-b", OcptRecordingDeviceKind.camera);
      final source = reportSource(
        days: [day1, day2],
        episodes: [
          [
            reportSequence("scene-1", "1", [shotA]),
          ],
        ],
        takes: [
          reportTake("a", 1),
          reportTake("a", 2, dayId: "day-2"),
        ],
        devices: [camA, camB],
        lines: [reportLine("a-t1", "cam-a", "C001"), reportLine("a-t2", "cam-b", "D001")],
      );

      expect(_report(source).scriptOrder!.columns.map((device) => device.id), ["cam-a", "cam-b"]);
      expect(
        _report(source, dayIds: const ["day-1"]).scriptOrder!.columns.map((device) => device.id),
        ["cam-a"],
      );
    });

    test("several episodes come one after the other, each with its own shots", () {
      final episodeTwo = reportShot("e", code: "2.1/1", sceneId: "scene-e");
      final source = sourceOf(
        episodes: [
          [
            reportSequence("scene-1", "1.1", [shotA]),
          ],
          [
            reportSequence("scene-e", "2.1", [episodeTwo]),
          ],
        ],
        takes: [reportTake("e", 1), reportTake("a", 1, minute: 5)],
      );

      final order = _report(source).scriptOrder!;

      expect(order.sequences.map((sequence) => sequence.number), ["1.1", "2.1"]);
      expect(order.sequences.last.shots.single.code, "2.1/1");
    });

    test("a shot with takes the schedule did not place that day is printed", () {
      final report = _report(sourceOf(), dayIds: const ["day-3"]);

      expect(report.scriptOrder!.sequences.single.shots.single.code, "1/1");
    });
  });

  group("the closing list and the orders together", () {
    final improvised = [
      reportImprovised(1, shotId: "a", dayId: "day-2"),
      reportImprovised(2, sceneIds: ["scene-2"], dayId: "day-3"),
      reportImprovised(3, kind: OcptSoundOnlyKind.effect, dayId: "day-3"),
      reportImprovised(4, sceneIds: ["scene-9"]),
    ];

    test("in script order alone the closing list comes last and names every take's day", () {
      final report = _report(sourceOf(improvised: improvised));
      final order = report.scriptOrder!;
      final shots = order.sequences.expand((sequence) => sequence.shots).toList();

      expect(order.closingTakes.map((take) => take.title), ["J1 · Son seul 4", "J3 · Son seul 3"]);
      expect(shots.first.soundTakes.single.title, "J2 · Son seul 1");
      expect(shots.last.sequenceSoundTakes.single.title, "J3 · Son seul 2");
    });

    test("with both orders the closing list is kept by the days and not printed twice", () {
      final report = _report(sourceOf(improvised: improvised), shooting: true);

      expect(report.hasShootingHeading, isTrue);
      expect(report.hasScriptHeading, isTrue);
      expect(report.scriptOrder!.closingTakes, isEmpty);
      expect(report.days.last.closingTakes.map((take) => take.title), [
        "J3 · Son seul 2",
        "J3 · Son seul 3",
      ]);
      expect(report.days.first.closingTakes.single.title, "J1 · Son seul 4");
      expect(report.days.first.shots.single.code, "2/1");
    });

    test("every take appears exactly once in each order printed", () {
      final report = _report(sourceOf(improvised: improvised), shooting: true);

      List<int> numbersIn(Iterable<OcptScriptReportShot> shots) => [
        for (final shot in shots) ...[for (final row in shot.takes) row.takeNumber],
      ];

      final shootingNumbers = numbersIn(report.days.expand((day) => day.shots))..sort();
      final scriptNumbers = numbersIn(
        report.scriptOrder!.sequences.expand((sequence) => sequence.shots),
      )..sort();

      expect(shootingNumbers, [1, 1, 1, 2]);
      expect(scriptNumbers, [1, 1, 1, 2]);
    });

    test(
      "headings: a single order and a single day print none, several days print the script one",
      () {
        expect(_report(sourceOf(), dayIds: const ["day-2"]).hasScriptHeading, isFalse);
        expect(_report(sourceOf()).hasScriptHeading, isTrue);
        expect(_report(sourceOf(), shooting: true, script: false).hasShootingHeading, isFalse);
      },
    );

    test("the shooting order alone has no script part", () {
      final report = _report(sourceOf(), shooting: true, script: false);

      expect(report.scriptOrder, isNull);
      expect(report.days.first.shots, isNotEmpty);
    });

    test("a day with no take prints no shot and the script part is empty", () {
      final report = _report(
        reportSource(
          days: [day1],
          episodes: [
            [
              reportSequence("scene-1", "1", [shotA]),
            ],
          ],
        ),
        dayIds: const ["day-1"],
        shooting: true,
      );

      expect(report.days.single.hasTakes, isFalse);
      expect(report.days.single.shots, isEmpty);
      expect(report.scriptOrder!.sequences, isEmpty);
    });
  });
}
