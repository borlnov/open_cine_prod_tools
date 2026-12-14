// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_script_report_pdf_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_builder.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_source.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:pdf/pdf.dart';

import '../../../models/rules/ocpt_script_report_test_doubles.dart';

/// Run the tests of [OcptScriptReportPdfService].
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final service = OcptScriptReportPdfService(logger: const SilentLogger());
  const pageSetup = OcptPageSetup.standard();
  final exportDate = DateTime(2026, 3, 4, 18, 30);

  /// Build the report of [dayIds] over [source].
  OcptScriptReport reportOf(
    OcptScriptReportSource source,
    List<String> dayIds, {
    bool shooting = true,
    bool script = false,
  }) => ocptBuildScriptReport(
    source: source,
    wording: reportWording,
    dayIds: dayIds,
    isShootingOrder: shooting,
    isScriptOrder: script,
  );

  /// Render [report].
  Future<Uint8List> render(OcptScriptReport report, {bool title = false}) => service.generate(
    report: report,
    pageSetup: pageSetup,
    labels: reportLabels,
    projectName: "My Movie",
    includeTitlePage: title,
    exportDate: exportDate,
  );

  /// Build a source of one day holding [takeCount] takes of each of [shotCount] shots, shot by
  /// [cameras] cameras and [recorders] recorders, every take wearing [tagCount] tags.
  OcptScriptReportSource sourceOf({
    int shotCount = 2,
    int takeCount = 2,
    int cameras = 2,
    int recorders = 1,
    int tagCount = 0,
  }) {
    final devices = [
      for (var i = 0; i < cameras; i++) reportDevice("cam-$i", OcptRecordingDeviceKind.camera),
      for (var i = 0; i < recorders; i++)
        reportDevice("rec-$i", OcptRecordingDeviceKind.soundRecorder),
    ];
    final shots = [for (var i = 0; i < shotCount; i++) reportShot("s$i", code: "1/$i")];
    final tagIds = const ["tag-blur", "tag-fs", "tag-inc", "tag-mic"];

    return reportSource(
      days: [reportDay("day-1", 1)],
      episodes: [
        [reportSequence("scene-1", "1", shots)],
      ],
      takes: [
        for (final shot in shots)
          for (var n = 1; n <= takeCount; n++)
            reportTake(shot.id, n, minute: n, isCircled: n == 1, isMos: n == 2),
      ],
      devices: devices,
      lines: [
        for (final shot in shots)
          for (var n = 1; n <= takeCount; n++)
            for (final device in devices)
              reportLine("${shot.id}-t$n", device.id, "${100 + n}", lens: "50 mm"),
      ],
      tags: [
        for (final shot in shots)
          for (var n = 1; n <= takeCount; n++)
            for (var t = 0; t < tagCount; t++)
              reportTag("tag-blur", "${shot.id}-t$n", phraseKey: tagIds[t % 4]),
      ],
      improvised: [
        reportImprovised(1, kind: OcptSoundOnlyKind.ambience, label: "tone"),
        reportImprovised(2, shotId: "s0", verdict: OcptTakeVerdict.good, isCircled: true),
      ],
    );
  }

  group("generate", () {
    test("produces bytes starting with the %PDF magic string", () async {
      final bytes = await render(reportOf(sourceOf(), const ["day-1"]));

      expect(ascii.decode(bytes.sublist(0, 4)), "%PDF");
    });

    test("a day holds one page when it is short and the title page adds one", () async {
      final report = reportOf(sourceOf(), const ["day-1"]);

      expect(_pageCount(await render(report)), 1);
      expect(_pageCount(await render(report, title: true)), 2);
    });

    test("a day with no take renders its summary and its sentence", () async {
      final source = reportSource(
        days: [reportDay("day-1", 1)],
        episodes: [
          [
            reportSequence("scene-1", "1", [reportShot("a")]),
          ],
        ],
        placed: {
          "day-1": ["a"],
        },
      );

      expect(_pageCount(await render(reportOf(source, const ["day-1"]))), 1);
    });

    test("no day picked renders one page holding one note", () async {
      final report = reportOf(sourceOf(), const []);

      expect(report.isEmpty, isTrue);
      expect(_pageCount(await render(report)), 1);
      expect(_pageCount(await render(report, title: true)), 2);
    });

    test("a long day runs over several pages and none is lost", () async {
      final report = reportOf(sourceOf(shotCount: 12, takeCount: 8, tagCount: 4), const ["day-1"]);

      expect(_pageCount(await render(report)), greaterThan(4));
    });

    test("four cameras, two recorders and long notes render", () async {
      final source = sourceOf(cameras: 4, recorders: 2, takeCount: 6, tagCount: 4);

      expect(_pageCount(await render(reportOf(source, const ["day-1"]))), greaterThan(0));
    });

    test("a shot with more takes than a page holds renders in several blocks", () async {
      final source = sourceOf(shotCount: 1, takeCount: 60, tagCount: 4);

      expect(_pageCount(await render(reportOf(source, const ["day-1"]))), greaterThan(2));
    });

    test("file names far longer than their column do not push a block out of its page", () async {
      final cameras = [
        for (var i = 0; i < 4; i++) reportDevice("cam-$i", OcptRecordingDeviceKind.camera),
      ];
      final source = reportSource(
        days: [reportDay("day-1", 1)],
        episodes: [
          [
            reportSequence("scene-1", "1", [reportShot("a")]),
          ],
        ],
        takes: [for (var n = 1; n <= 30; n++) reportTake("a", n, minute: n)],
        devices: cameras,
        lines: [
          for (var n = 1; n <= 30; n++)
            for (final camera in cameras)
              reportLine(
                "a-t$n",
                camera.id,
                "A001C0${n}_260311_R1AB_PRORES4444XQ_OPENGATE_ANAMORPHIC",
                lens: "Cooke Anamorphic/i Full Frame Plus 50 mm T2.3",
              ),
        ],
      );

      expect(_pageCount(await render(reportOf(source, const ["day-1"]))), greaterThan(2));
    });

    test("a shot whose description and notes are taller than a page still renders", () async {
      final words = List.filled(1200, "framing").join(" ");
      final source = reportSource(
        days: [reportDay("day-1", 1)],
        episodes: [
          [
            reportSequence("scene-1", "1", [reportShot("a", framing: words)]),
          ],
        ],
        takes: [reportTake("a", 1)],
        notes: [for (var i = 0; i < 80; i++) reportNote("note $i", shotId: "a")],
      );

      expect(_pageCount(await render(reportOf(source, const ["day-1"]))), greaterThan(2));
    });

    test("both orders print the days, then the script order on a page of its own", () async {
      final source = sourceOf();
      final shootingOnly = reportOf(source, const ["day-1"]);
      final both = reportOf(source, const ["day-1"], script: true);
      final scriptOnly = reportOf(source, const ["day-1"], shooting: false, script: true);

      expect(_pageCount(await render(shootingOnly)), 1);
      expect(_pageCount(await render(both)), 2);
      expect(_pageCount(await render(scriptOnly)), 1);
    });
  });

  group("scriptReportFileName", () {
    final single = reportOf(sourceOf(), const ["day-1"]);

    test("a single day names its tag", () {
      expect(
        service.scriptReportFileName(projectName: "My Movie", labels: reportLabels, report: single),
        "My Movie - script report - D1.pdf",
      );
    });

    test("several days name none", () {
      final source = reportSource(
        days: [reportDay("day-1", 1), reportDay("day-2", 2)],
        episodes: [
          [
            reportSequence("scene-1", "1", [reportShot("a")]),
          ],
        ],
        takes: [
          reportTake("a", 1),
          reportTake("a", 2, dayId: "day-2"),
        ],
      );

      expect(
        service.scriptReportFileName(
          projectName: "My Movie",
          labels: reportLabels,
          report: reportOf(source, const ["day-1", "day-2"]),
        ),
        "My Movie - script report.pdf",
      );
    });
  });

  group("the font", () {
    test("holds every character the document prints on its own", () {
      const printed = "0123456789 ·—?;:/,.()-";
      for (final variant in const ["Regular", "Bold", "Italic", "BoldItalic"]) {
        final bytes = File("assets/fonts/courier_prime/CourierPrime-$variant.ttf")
            .readAsBytesSync();
        final parser = TtfParser(bytes.buffer.asByteData());
        final missing = [
          for (final rune in printed.runes)
            if (!parser.charToGlyphIndexMap.containsKey(rune)) String.fromCharCode(rune),
        ];

        expect(missing, isEmpty, reason: variant);
      }
    });
  });
}

/// Count a PDF's pages by counting its `/Type /Page` object markers, `/Type /Pages` excluded.
int _pageCount(Uint8List bytes) {
  final text = latin1.decode(bytes, allowInvalid: true);
  return RegExp(r"/Type\s*/Page[^s]").allMatches(text).length;
}
