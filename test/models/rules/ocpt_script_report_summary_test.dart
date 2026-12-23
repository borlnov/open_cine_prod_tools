// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_builder.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_source.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_summary.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_script_report_reel_state.dart';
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

/// Get the summary of the first printed day of [report].
OcptScriptReportSummary _summary(OcptScriptReport report) => report.days.first.summary;

/// Run the tests of the summary of a day of the script supervisor's report.
void main() {
  final day1 = reportDay("day-1", 1);
  final day2 = reportDay("day-2", 2);

  group("the takes of the day", () {
    test("the first and the last take are read over every take, sound-only ones included", () {
      final shot = reportShot("a");
      final source = reportSource(
        days: [day1],
        episodes: [
          [
            reportSequence("scene-1", "1", [shot]),
          ],
        ],
        takes: [reportTake("a", 1, minute: 10), reportTake("a", 2, minute: 40)],
        improvised: [reportImprovised(1, minute: 55), reportImprovised(2, minute: 2)],
      );

      final summary = _summary(_report(source));

      expect(summary.firstTake, DateTime(2026, 3, 1, 9, 2));
      expect(summary.lastTake, DateTime(2026, 3, 1, 9, 55));
    });

    test(
      "it counts the picture takes, the false starts, the incompletes and the sound-only takes",
      () {
        final shot = reportShot("a");
        final sound = reportShot("s", code: "1/S1", soundOnlyKind: OcptSoundOnlyKind.ambience);
        final source = reportSource(
          days: [day1],
          episodes: [
            [
              reportSequence("scene-1", "1", [shot, sound]),
            ],
          ],
          takes: [
            reportTake("a", 1),
            reportTake("a", 2),
            reportTake("a", 3),
            reportTake("s", 1, kind: OcptTakeKind.soundOnly),
          ],
          improvised: [reportImprovised(1)],
          tags: [
            reportTag("tag-fs", "a-t1", phraseKey: ocptFalseStartPhraseKey),
            reportTag("tag-inc", "a-t2", phraseKey: ocptIncompletePhraseKey),
            reportTag("tag-fs", "a-t3", phraseKey: ocptFalseStartPhraseKey),
            reportTag("tag-blur", "a-t3", phraseKey: "blur"),
          ],
        );

        final summary = _summary(_report(source));

        expect(summary.takeCount, 3);
        expect(summary.falseStartCount, 2);
        expect(summary.incompleteCount, 1);
        expect(summary.soundOnlyCount, 2);
      },
    );

    test("it counts the shots added on set that are still to be completed", () {
      final shot = reportShot("a", isAddedOnSet: true);
      final other = reportShot("b", code: "1/2");
      final source = reportSource(
        days: [day1],
        episodes: [
          [
            reportSequence("scene-1", "1", [shot, other]),
          ],
        ],
        placed: {
          "day-1": ["a", "b"],
        },
        takes: [reportTake("a", 1)],
      );

      expect(_summary(_report(source)).addedOnSetCount, 1);
    });

    test("a day with no take says what was planned and holds nothing else", () {
      final shot = reportShot("a");
      final second = reportShot("b", code: "2/1", sceneId: "scene-2");
      final source = reportSource(
        days: [day1],
        episodes: [
          [
            reportSequence("scene-1", "1", [shot]),
            reportSequence("scene-2", "2", [second]),
          ],
        ],
        placed: {
          "day-1": ["a", "b"],
        },
      );

      final day = _report(source).days.single;

      expect(day.hasTakes, isFalse);
      expect(day.summary.plannedNotShot, ["1/1", "2/1"]);
      expect(day.summary.firstTake, isNull);
      expect(day.summary.takeCount, 0);
      expect(day.shots, isEmpty);
    });
  });

  group("the shots of the day", () {
    test(
      "shot, retaken, to redo and started read the progress of the day, off-plan shots included",
      () {
        final shotToday = reportShot("a", status: OcptShotStatus.shot);
        final retaken = reportShot("b", code: "1/2", status: OcptShotStatus.shot);
        final toRedo = reportShot("c", code: "1/3", status: OcptShotStatus.retake);
        final started = reportShot("d", code: "1/4");
        final offPlan = reportShot("e", code: "1/5");
        final source = reportSource(
          days: [day1, day2],
          episodes: [
            [
              reportSequence("scene-1", "1", [shotToday, retaken, toRedo, started, offPlan]),
            ],
          ],
          placed: {
            "day-2": ["a", "b", "c", "d"],
          },
          takes: [
            reportTake("a", 1, dayId: "day-2"),
            reportTake("b", 1),
            reportTake("b", 2, dayId: "day-2"),
            reportTake("c", 1),
            reportTake("c", 2, dayId: "day-2"),
            reportTake("d", 1, dayId: "day-2"),
            reportTake("e", 1, dayId: "day-2"),
          ],
        );

        final summary = _summary(_report(source, const ["day-2"]));

        expect(summary.shotsShot, 2);
        expect(summary.shotsRetaken, 2);
        expect(summary.shotsToRedo, 1);
        expect(summary.shotsStarted, 2);
      },
    );

    test("the shots planned and not shot are listed by code in running order", () {
      final first = reportShot("a", code: "2/3", sceneId: "scene-2");
      final second = reportShot("b", code: "2/4", sceneId: "scene-2");
      final shot = reportShot("c", code: "3/1", sceneId: "scene-3", status: OcptShotStatus.shot);
      final taken = reportShot("d");
      final sound = reportShot(
        "s",
        code: "3/S1",
        sceneId: "scene-3",
        soundOnlyKind: OcptSoundOnlyKind.effect,
      );
      final source = reportSource(
        days: [day1],
        episodes: [
          [
            reportSequence("scene-1", "1", [taken]),
            reportSequence("scene-2", "2", [first, second]),
            reportSequence("scene-3", "3", [shot, sound]),
          ],
        ],
        placed: {
          "day-1": ["b", "d", "a", "c", "s"],
        },
        takes: [reportTake("d", 1)],
      );

      expect(_summary(_report(source)).plannedNotShot, ["2/4", "2/3", "3 · Son seul 1"]);
    });

    test("a sequence is finished when every shot is validated and its last take is of the day", () {
      final done = reportShot("a", status: OcptShotStatus.shot);
      final done2 = reportShot("b", code: "1/2", status: OcptShotStatus.shot);
      final open = reportShot("c", code: "2/1", sceneId: "scene-2");
      final redone = reportShot("d", code: "3/1", sceneId: "scene-3", status: OcptShotStatus.shot);
      final untouched = reportShot("e", code: "4/1", sceneId: "scene-4");
      final source = reportSource(
        days: [day1, day2],
        episodes: [
          [
            reportSequence("scene-1", "1", [done, done2]),
            reportSequence("scene-2", "2", [open]),
            reportSequence("scene-3", "3", [redone]),
            reportSequence("scene-4", "4", [untouched]),
          ],
        ],
        takes: [
          reportTake("a", 1),
          reportTake("b", 1),
          reportTake("c", 1),
          reportTake("d", 1),
          reportTake("d", 2, dayId: "day-2"),
        ],
      );

      final summary = _summary(_report(source));

      expect(summary.sequencesFinished, ["1"]);
      expect(summary.sequencesStarted, ["2", "3"]);
    });

    test("a sequence whose latest take is of another day is not finished this day", () {
      final shot = reportShot("a", status: OcptShotStatus.shot);
      final source = reportSource(
        days: [day1, day2],
        episodes: [
          [
            reportSequence("scene-1", "1", [shot]),
          ],
        ],
        takes: [
          reportTake("a", 1),
          reportTake("a", 2, dayId: "day-2"),
        ],
      );

      final summary = _summary(_report(source));

      expect(summary.sequencesFinished, isEmpty);
      expect(summary.sequencesStarted, ["1"]);
    });
  });

  group("the useful time", () {
    test(
      "it is the first circled take, failing that the last good one, against the planned time",
      () {
        final circled = reportShot("a", estimatedMs: 60000);
        final good = reportShot("b", code: "1/2", estimatedMs: 30000);
        final none = reportShot("c", code: "1/3");
        final source = reportSource(
          days: [day1],
          episodes: [
            [
              reportSequence("scene-1", "1", [circled, good, none]),
            ],
          ],
          takes: [
            reportTake("a", 1, durationMs: 11000, verdict: OcptTakeVerdict.good),
            reportTake("a", 2, durationMs: 22000, isCircled: true),
            reportTake("a", 3, durationMs: 33000, isCircled: true),
            reportTake("b", 1, durationMs: 4000, verdict: OcptTakeVerdict.good),
            reportTake("b", 2, durationMs: 5000, verdict: OcptTakeVerdict.good),
            reportTake("b", 3, durationMs: 6000, verdict: OcptTakeVerdict.noGood),
            reportTake("c", 1, durationMs: 9000, verdict: OcptTakeVerdict.noGood),
          ],
        );

        final day = _report(source).days.single;

        expect(day.summary.usefulMs, 27000);
        expect(day.summary.plannedMs, 90000);
        expect(day.summary.hasUsefulTime, isTrue);
        expect(day.shots.map((shot) => shot.usefulMs), [22000, 5000, null]);
      },
    );

    test("a partly good take is kept when no take is circled or good", () {
      final partly = reportShot("a");
      final mixed = reportShot("b", code: "1/2");
      final source = reportSource(
        days: [day1],
        episodes: [
          [
            reportSequence("scene-1", "1", [partly, mixed]),
          ],
        ],
        takes: [
          reportTake("a", 1, durationMs: 7000, verdict: OcptTakeVerdict.partial),
          reportTake("a", 2, durationMs: 8000, verdict: OcptTakeVerdict.noGood),
          reportTake("a", 3, durationMs: 9000, verdict: OcptTakeVerdict.partial),
          reportTake("b", 1, durationMs: 4000, verdict: OcptTakeVerdict.good),
          reportTake("b", 2, durationMs: 5000, verdict: OcptTakeVerdict.partial),
        ],
      );

      final day = _report(source).days.single;

      // The last partly good one when nothing better exists, the good one over a later partly one.
      expect(day.shots.map((shot) => shot.usefulMs), [9000, 4000]);
    });

    test("the planned time is left out when no shot has an estimate", () {
      final shot = reportShot("a");
      final source = reportSource(
        days: [day1],
        episodes: [
          [
            reportSequence("scene-1", "1", [shot]),
          ],
        ],
        takes: [reportTake("a", 1, durationMs: 9000)],
      );

      final summary = _summary(_report(source));

      expect(summary.plannedMs, isNull);
      expect(summary.usefulMs, 0);
      expect(summary.hasUsefulTime, isFalse);
    });
  });

  group("the reels of the day", () {
    final camera = reportDevice("cam-a", OcptRecordingDeviceKind.camera);
    final recorder = reportDevice("rec", OcptRecordingDeviceKind.soundRecorder);
    final shot = reportShot("a");
    final sequences = [
      [
        reportSequence("scene-1", "1", [shot]),
      ],
    ];

    OcptScriptReportSource sourceOf({required bool tracks}) => reportSource(
      days: [day1],
      episodes: sequences,
      takes: [reportTake("a", 1, minute: 1), reportTake("a", 2, minute: 2)],
      devices: [recorder, camera],
      loads: [
        reportLoad(
          "A001",
          "cam-a",
          cardId: "card-1",
          offloadedAt: DateTime(2026, 3, 1, 12),
          backupCount: 2,
        ),
        reportLoad("A002", "cam-a", cardId: "card-2", mountedMinute: 30),
        reportLoad("261209", "rec", mountedMinute: 1),
      ],
      lines: [
        reportLine("a-t1", "cam-a", "C001", loadId: "load-A001", isVerified: false),
        reportLine("a-t2", "cam-a", "C002", loadId: "load-A002"),
        reportLine("a-t2", "rec", "0001", loadId: "load-261209"),
      ],
      cards: const [
        OcptMediaCard(
          id: "card-1",
          kind: OcptRecordingDeviceKind.camera,
          label: "Card 1",
          sortKey: "a",
        ),
        OcptMediaCard(
          id: "card-2",
          kind: OcptRecordingDeviceKind.camera,
          label: "Card 2",
          sortKey: "b",
        ),
      ],
      tracksMediaOffload: tracks,
    );

    test("with the tracking off, no card and no offload is named anywhere", () {
      final summary = _summary(_report(sourceOf(tracks: false)));

      expect(summary.tracksMediaOffload, isFalse);
      expect(summary.reelsToOffloadCount, 0);
      expect(summary.reels.map((device) => device.deviceLabel), ["CAM-A", "REC"]);
      expect(summary.reels.first.reels.map((reel) => reel.label), ["A001", "A002"]);
      for (final device in summary.reels) {
        for (final reel in device.reels) {
          expect(reel.cardLabel, isNull);
          expect(reel.state, isNull);
        }
      }
    });

    test("with the tracking on, a reel names its card and says where it stands", () {
      final summary = _summary(_report(sourceOf(tracks: true)));
      final reels = summary.reels.first.reels;

      expect(summary.tracksMediaOffload, isTrue);
      expect(reels.first.cardLabel, "Card 1");
      expect(reels.first.state, OcptScriptReportReelState.offloaded);
      expect(reels.first.copyCount, 2);
      expect(reels.last.cardLabel, "Card 2");
      expect(reels.last.state, OcptScriptReportReelState.inDevice);
      expect(summary.reelsToOffloadCount, 1);
    });

    test(
      "a reel with no card is listed with no state, and a reel left in the bag is to offload",
      () {
        final source = reportSource(
          days: [day1],
          episodes: sequences,
          takes: [reportTake("a", 1)],
          devices: [camera],
          loads: [
            reportLoad("A001", "cam-a", cardId: "card-1"),
            reportLoad("A002", "cam-a", mountedMinute: 30),
          ],
          lines: [reportLine("a-t1", "cam-a", "C001", loadId: "load-A001")],
          cards: const [
            OcptMediaCard(
              id: "card-1",
              kind: OcptRecordingDeviceKind.camera,
              label: "Card 1",
              sortKey: "a",
            ),
          ],
          tracksMediaOffload: true,
        );

        final reel = _summary(_report(source)).reels.single.reels.single;

        expect(reel.state, OcptScriptReportReelState.toOffload);
        expect(_summary(_report(source)).reelsToOffloadCount, 1);
      },
    );

    test("the file numbers not verified are counted", () {
      expect(_summary(_report(sourceOf(tracks: false))).unverifiedCount, 1);
    });
  });
}
