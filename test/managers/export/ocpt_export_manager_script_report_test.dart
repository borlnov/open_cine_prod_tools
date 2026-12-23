// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_export_outcome.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_builder.dart';
import 'package:path/path.dart' as p;

import '../../models/rules/ocpt_script_report_test_doubles.dart';
import 'ocpt_export_manager_test_doubles.dart';

/// Run the tests of the export of the script supervisor's report.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp("ocpt_export_manager_test_");
  });

  tearDown(() async {
    await tempDir.delete(recursive: true);
  });

  /// Build the report of the one day of a small source.
  OcptScriptReport buildReport() {
    final source = reportSource(
      days: [reportDay("day-1", 2)],
      episodes: [
        [
          reportSequence("scene-1", "1", [reportShot("a")]),
        ],
      ],
      takes: [reportTake("a", 1)],
    );

    return ocptBuildScriptReport(
      source: source,
      wording: reportWording,
      dayIds: const ["day-1"],
      isShootingOrder: true,
      isScriptOrder: false,
    );
  }

  Future<OcptExportOutcome?> export(OcptExportManager manager) => manager.exportScriptReport(
    report: buildReport(),
    pageSetup: const OcptPageSetup.standard(),
    labels: reportLabels,
    projectName: "My Movie",
    includeTitlePage: true,
    fileTypeLabel: "PDF document",
  );

  group('exportScriptReport', () {
    test('a cancelled dialog returns null and writes nothing', () async {
      final manager = OcptExportManager(
        fileSelectorManager: const FileSelectorManager(),
        saveLocationService: FakeSaveLocationService(),
      );

      expect(await export(manager), isNull);
      expect(tempDir.listSync(), isEmpty);
    });

    test('a chosen path receives a single PDF and is returned', () async {
      final chosenPath = p.join(tempDir.path, "My Movie - script report - D2.pdf");
      final manager = OcptExportManager(
        fileSelectorManager: const FileSelectorManager(),
        saveLocationService: FakeSaveLocationService(result: chosenPath),
      );

      expect(await export(manager), OcptExportSaved(chosenPath));
      final writtenBytes = await File(chosenPath).readAsBytes();
      expect(ascii.decode(writtenBytes.sublist(0, 4)), "%PDF");
    });

    test('suggests the file name of the service, with the day tag, to a PDF dialog', () async {
      final saveLocationService = FakeSaveLocationService();
      final manager = OcptExportManager(
        fileSelectorManager: const FileSelectorManager(),
        saveLocationService: saveLocationService,
      );

      await export(manager);

      expect(saveLocationService.lastSuggestedFileName, "My Movie - script report - D2.pdf");
      expect(saveLocationService.lastFileTypeLabel, "PDF document");
      expect(saveLocationService.lastExtensions, const ["pdf"]);
    });
  });
}
