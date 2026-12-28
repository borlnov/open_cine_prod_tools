// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:ui';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_share_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_document_opening_service.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_open_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_share_status.dart';
import 'package:path/path.dart' as p;

/// A share sheet recording what it was handed.
class _RecordingShare extends OcptShareService {
  /// The files shared.
  final List<String> paths = [];

  /// Class constructor
  _RecordingShare() : super(logger: const SilentLogger());

  /// Record the files.
  @override
  Future<OcptShareStatus> shareFiles({
    required List<String> paths,
    Rect? sharePositionOrigin,
  }) async {
    this.paths.addAll(paths);

    return OcptShareStatus.shared;
  }
}

/// Run the tests of the hand-over of a project file to the system.
void main() {
  late Directory directory;
  late Directory temporary;
  late List<Uri> launched;
  late _RecordingShare share;
  var isLaunched = true;
  var isHandled = true;
  late List<int> folderModes;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ocpt_opening_');
    temporary = await Directory(p.join(directory.path, 'tmp')).create();
    launched = [];
    share = _RecordingShare();
    isLaunched = true;
    isHandled = true;
    folderModes = [];
  });
  tearDown(() => directory.delete(recursive: true));

  OcptDocumentOpeningService serviceOf({
    Future<ProcessResult> Function(String, List<String>) runProcess = Process.run,
  }) => OcptDocumentOpeningService(
    logger: const SilentLogger(),
    canLauncher: (uri) async => isHandled,
    runProcess: runProcess,
    launcher: (uri) async {
      launched.add(uri);
      folderModes.add(File(uri.toFilePath()).parent.statSync().mode & 0x1FF);

      return isLaunched;
    },
    temporaryDirectory: () async => temporary,
    share: share,
  );

  String fileOf(String name) {
    final file = File(p.join(directory.path, name))..writeAsBytesSync([1, 2, 3]);

    return file.path;
  }

  Future<OcptDocumentOpenStatus> open(
    OcptDocumentOpeningService service,
    String path, {
    String label = 'Signed release.pdf',
    bool isOwned = true,
    bool isMobile = false,
  }) => service.open(localPath: path, label: label, isOwned: isOwned, isMobile: isMobile);

  test('hands an owned file over as a copy under its own name', () async {
    final path = fileOf('0123456789abcdef.pdf');

    expect(await open(serviceOf(), path), OcptDocumentOpenStatus.opened);

    final handed = launched.single.toFilePath();
    expect(p.basename(handed), 'Signed release.pdf');
    expect(p.isWithin(temporary.path, handed), isTrue);
    expect(File(handed).readAsBytesSync(), [1, 2, 3]);
  });

  test('hands over the file itself when it is referenced', () async {
    final path = fileOf('0123456789abcdef.pdf');

    await open(serviceOf(), path, isOwned: false);

    expect(launched.single.toFilePath(), path);
  });

  test('copies an owned file under its name on the disk when its label gives none', () async {
    final path = fileOf('0123456789abcdef.pdf');

    await open(serviceOf(), path, label: '...');

    final handed = launched.single.toFilePath();
    expect(p.basename(handed), '0123456789abcdef.pdf');
    expect(p.isWithin(temporary.path, handed), isTrue);
  });

  test('never hands the file of the project over, even when it cannot be copied', () async {
    final path = fileOf('0123456789abcdef.pdf');
    await temporary.delete(recursive: true);

    expect(await open(serviceOf(), path), OcptDocumentOpenStatus.failed);
    expect(launched, isEmpty);
  });

  test('opens no file of another type, nor a file that is not there', () async {
    final service = serviceOf();

    expect(await open(service, fileOf('run.sh'), isOwned: false), OcptDocumentOpenStatus.failed);
    expect(await open(service, p.join(directory.path, 'gone.pdf')), OcptDocumentOpenStatus.failed);
    expect(launched, isEmpty);
  });

  test('tells when the system opens nothing', () async {
    isLaunched = false;

    expect(await open(serviceOf(), fileOf('a.pdf')), OcptDocumentOpenStatus.failed);
  });

  test('keeps the folder of a copy to this user alone', () async {
    await open(serviceOf(), fileOf('a.pdf'));

    expect(folderModes, [0x1C0]);
  }, testOn: 'posix');

  test('opens nothing when the folder cannot be kept private', () async {
    final service = serviceOf(runProcess: (_, _) async => ProcessResult(1, 1, '', ''));

    expect(await open(service, fileOf('a.pdf')), OcptDocumentOpenStatus.failed);
    expect(launched, isEmpty);
    expect(temporary.listSync(), isEmpty);
  }, testOn: 'posix');

  test('tells when no application handles the file, and keeps no copy', () async {
    isHandled = false;

    expect(await open(serviceOf(), fileOf('a.pdf')), OcptDocumentOpenStatus.failed);
    expect(launched, isEmpty);
    expect(temporary.listSync(), isEmpty);
  }, testOn: 'linux');

  test('keeps no copy of a file the system did not open', () async {
    isLaunched = false;

    await open(serviceOf(), fileOf('a.pdf'));

    expect(temporary.listSync(), isEmpty);
  });

  test('shares the file on a phone', () async {
    await open(serviceOf(), fileOf('a.pdf'), isMobile: true);

    expect(p.basename(share.paths.single), 'Signed release.pdf');
    expect(launched, isEmpty);
  });

  test('empties its own folders, and nothing else, without failing', () async {
    final other = File(p.join(temporary.path, 'other.txt'))..writeAsStringSync('keep');
    final service = serviceOf();
    await open(service, fileOf('a.pdf'));
    final handed = launched.single.toFilePath();

    await service.clear();

    expect(File(handed).existsSync(), isFalse);
    expect(temporary.listSync().map((entry) => entry.path), [other.path]);

    await temporary.delete(recursive: true);
    await service.clear();
  });
}
