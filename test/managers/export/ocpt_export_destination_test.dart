// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_device_save_service.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_export_write_service.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_share_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_call_sheet_export_result.dart';
import 'package:open_cine_prod_tools/models/ocpt_export_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_export_destination.dart';
import 'package:open_cine_prod_tools/types/ocpt_share_status.dart';
import 'package:path/path.dart' as p;

import 'ocpt_export_manager_test_doubles.dart';

/// A [PlatformManager] standing for Android, iOS or a desktop.
class _StubPlatformManager extends PlatformManager {
  /// Whether this double stands for Android.
  @override
  final bool isAndroid;

  /// Whether this double stands for a mobile platform.
  @override
  final bool isMobile;

  /// Class constructor
  _StubPlatformManager({required this.isAndroid, required this.isMobile});
}

/// A share service recording what it was handed, staging into a given directory.
class _RecordingShareService extends OcptShareService {
  /// The directory the files are staged into.
  final Directory directory;

  /// The paths of every share.
  final List<List<String>> shares = [];

  /// What [shareFiles] answers.
  OcptShareStatus status = OcptShareStatus.shared;

  /// How far ahead of the real clock this service runs.
  Duration ahead = Duration.zero;

  /// Class constructor
  _RecordingShareService(this.directory) : super(logger: const SilentLogger());

  /// Get the time, [ahead] of the real one.
  @override
  DateTime now() => DateTime.now().add(ahead);

  /// Answer with the directory the test gave.
  @override
  Future<Directory> temporaryDirectory() async => directory;

  /// Remember the paths and answer as shared.
  @override
  Future<OcptShareStatus> shareFiles({
    required List<String> paths,
    Rect? sharePositionOrigin,
  }) async {
    shares.add(paths);
    return status;
  }
}

/// Run the tests of where an export goes on a phone or a tablet.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(OcptDeviceSaveService.channelName);
  late Directory temp;
  late _RecordingShareService shareService;
  late List<MethodCall> calls;
  late FutureOr<Object?> Function(MethodCall call) answer;
  late List<bool> stagedExisted;
  var questions = 0;
  OcptExportDestination? choice;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp("ocpt_export_destination_test_");
    shareService = _RecordingShareService(temp);
    calls = [];
    stagedExisted = [];
    questions = 0;
    choice = OcptExportDestination.save;
    answer = (call) => true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async {
        calls.add(call);
        final arguments = call.arguments as Map<Object?, Object?>;
        final paths = call.method == "saveFile"
            ? [arguments["sourcePath"]! as String]
            : (arguments["sourcePaths"]! as List<Object?>).cast<String>();
        stagedExisted = [for (final path in paths) File(path).existsSync()];
        return answer(call);
      },
    );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      null,
    );
    await temp.delete(recursive: true);
  });

  /// List the files left in the staging folders.
  List<File> stagedFiles() => temp.listSync(recursive: true).whereType<File>().toList();

  /// Build the write funnel over the platform asked for, its question answered by [choice].
  OcptExportWriteService writerOf({bool isAndroid = true, bool isMobile = true, String? path}) {
    final deviceSave = OcptDeviceSaveService(
      logger: const SilentLogger(),
      platformManager: _StubPlatformManager(isAndroid: isAndroid, isMobile: isMobile),
    );
    deviceSave.destinationAsker = () async {
      questions++;
      return choice;
    };

    return OcptExportWriteService(
      logger: const SilentLogger(),
      saveLocationService: FakeSaveLocationService(result: path),
      shareService: shareService,
      deviceSaveService: deviceSave,
      platformManager: _StubPlatformManager(isAndroid: isAndroid, isMobile: isMobile),
    );
  }

  /// Export four bytes as `movie.pdf` through [writer].
  Future<OcptExportOutcome?> export(OcptExportWriteService writer) => writer.writeToPickedLocation(
    suggestedFileName: "movie.pdf",
    fileTypeLabel: "PDF",
    extensions: const ["pdf"],
    bytes: Uint8List.fromList([1, 2, 3, 4]),
  );

  test("a phone that is not Android shares without asking", () async {
    final outcome = await export(writerOf(isAndroid: false));

    expect(outcome, const OcptExportShared());
    expect(questions, 0);
    expect(calls, isEmpty);
  });

  test("a desktop neither asks nor shares", () async {
    final path = p.join(temp.path, "out.pdf");
    final outcome = await export(writerOf(isAndroid: false, isMobile: false, path: path));

    expect(outcome, OcptExportSaved(path));
    expect(questions, 0);
    expect(shareService.shares, isEmpty);
  });

  test("Android shares when asked to", () async {
    choice = OcptExportDestination.share;

    expect(await export(writerOf()), const OcptExportShared());
    expect(questions, 1);
    expect(calls, isEmpty);
  });

  test("Android shares when nobody can ask", () async {
    final writer = OcptExportWriteService(
      logger: const SilentLogger(),
      saveLocationService: FakeSaveLocationService(),
      shareService: shareService,
      deviceSaveService: OcptDeviceSaveService(
        logger: const SilentLogger(),
        platformManager: _StubPlatformManager(isAndroid: true, isMobile: true),
      ),
      platformManager: _StubPlatformManager(isAndroid: true, isMobile: true),
    );

    expect(await export(writer), const OcptExportShared());
  });

  test("a dismissed question is a silent cancellation", () async {
    choice = null;

    expect(await export(writerOf()), isNull);
    expect(calls, isEmpty);
    expect(shareService.shares, isEmpty);
  });

  test("saving hands the staged file to the device and removes it", () async {
    final outcome = await export(writerOf());

    expect(outcome, const OcptExportSavedOnDevice());
    expect(calls.single.method, "saveFile");
    final arguments = calls.single.arguments as Map<Object?, Object?>;
    expect(p.basename(arguments["sourcePath"]! as String), "movie.pdf");
    expect(arguments["suggestedName"], "movie.pdf");
    expect(arguments["mimeType"], "application/pdf");
    expect(stagedExisted, [true]);
    expect(stagedFiles(), isEmpty);
    expect(shareService.shares, isEmpty);
  });

  test("a cancelled save is a silent cancellation", () async {
    answer = (call) => false;

    expect(await export(writerOf()), isNull);
    expect(stagedFiles(), isEmpty);
  });

  test("a failed save is stated", () async {
    answer = (call) => throw PlatformException(code: "io");

    expect(await export(writerOf()), const OcptExportFailed());
    expect(stagedFiles(), isEmpty);
  });

  test("two exports of one name never share a staged file", () async {
    final gate = Completer<bool>();
    final sources = <String>[];
    answer = (call) {
      sources.add((call.arguments as Map<Object?, Object?>)["sourcePath"]! as String);
      return sources.length == 1 ? gate.future : true;
    };
    final writer = writerOf();

    final first = export(writer);
    while (sources.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await export(writer);

    expect(sources.toSet(), hasLength(2));
    expect(File(sources.first).readAsBytesSync(), [1, 2, 3, 4]);
    gate.complete(true);
    expect(await first, const OcptExportSavedOnDevice());
    expect(stagedFiles(), isEmpty);
  });

  test("a shared file stays until a day has passed", () async {
    choice = OcptExportDestination.share;
    final writer = writerOf();
    await export(writer);
    final shared = File(shareService.shares.single.single);

    await export(writer);
    expect(shared.existsSync(), isTrue);

    shareService.ahead = const Duration(days: 2);
    await export(writer);
    expect(shared.existsSync(), isFalse);
    expect(File(shareService.shares.last.single).existsSync(), isTrue);
  });

  group("several files", () {
    /// Stage two files through [writer] and finish the run.
    Future<OcptCallSheetExportResult?> run(OcptExportWriteService writer) async {
      final folder = await writer.resolveCallSheetFolder(confirmButtonText: "Choose");
      if (folder == null) {
        return null;
      }
      for (final name in ["a.pdf", "b.pdf"]) {
        await writer.writeBytesInFolder(
          folderPath: folder.folderPath,
          fileName: name,
          bytes: Uint8List(1),
        );
      }
      return writer.finishCallSheetExport(folder: folder, written: ["a.pdf", "b.pdf"], failed: []);
    }

    test("are saved together and removed from the staging folder", () async {
      answer = (call) => ["a.pdf", "b.pdf"];

      final result = await run(writerOf());

      expect(questions, 1);
      expect(calls.single.method, "saveFiles");
      expect(stagedExisted, [true, true]);
      expect(stagedFiles(), isEmpty);
      expect(result?.writtenFileNames, ["a.pdf", "b.pdf"]);
      expect(result?.wasSavedOnDevice, isTrue);
    });

    test("report the ones that failed", () async {
      answer = (call) => ["a.pdf"];

      final result = await run(writerOf());

      expect(result?.writtenFileNames, ["a.pdf"]);
      expect(result?.failedFileNames, ["b.pdf"]);
    });

    test("are all reported when the whole save fails", () async {
      answer = (call) => throw PlatformException(code: "io");

      final result = await run(writerOf());

      expect(result?.writtenFileNames, isEmpty);
      expect(result?.failedFileNames, ["a.pdf", "b.pdf"]);
      expect(result?.wasSavedOnDevice, isTrue);
      expect(stagedFiles(), isEmpty);
    });

    test("are dropped when the folder choice is cancelled", () async {
      answer = (call) => null;

      expect(await run(writerOf()), isNull);
      expect(stagedFiles(), isEmpty);
    });

    test("are not produced when the question is dismissed", () async {
      choice = null;

      expect(await run(writerOf()), isNull);
      expect(stagedFiles(), isEmpty);
    });

    for (final isAndroid in [true, false]) {
      final platform = isAndroid ? "Android" : "iOS";

      test("say nothing when the share is dismissed on $platform", () async {
        choice = OcptExportDestination.share;
        shareService.status = OcptShareStatus.dismissed;

        expect(await run(writerOf(isAndroid: isAndroid)), isNull);
      });

      test("are a failure when the share fails on $platform", () async {
        choice = OcptExportDestination.share;
        shareService.status = OcptShareStatus.failed;

        final result = await run(writerOf(isAndroid: isAndroid));

        expect(result?.hasShareFailed, isTrue);
        expect(result?.wasShared, isFalse);
      });
    }
  });
}
