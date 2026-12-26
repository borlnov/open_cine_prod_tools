// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:typed_data';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_file_selector_extension.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_platform_on_set_photo_picker.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_photo_pick_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_photo_source.dart';
import 'package:path/path.dart' as p;

/// A file selector answering a file of its own and recording what the dialog was asked for, with
/// the case-sensitive extension check the real manager applies when told to be strict.
class _StubFileSelectorManager extends FileSelectorManager {
  /// The name of the file the user is pretending to pick, or null for a cancelled dialog.
  final String? pickedName;

  /// The extensions the last dialog was opened with.
  List<String>? lastAllowedExtensions;

  /// Whether the last dialog was opened strict.
  bool? lastStrict;

  /// The folder the picked file is written into.
  final Directory directory;

  /// Class constructor
  _StubFileSelectorManager({required this.pickedName, required this.directory});

  /// Answer with [pickedName], recording the call.
  @override
  Future<ResultWithBoolStatus<XFile>> openSelector({
    required List<String> allowedExtensions,
    required String label,
    bool strictOnExtensions = true,
  }) async {
    lastAllowedExtensions = allowedExtensions;
    lastStrict = strictOnExtensions;
    final name = pickedName;
    if (name == null) {
      return const ResultWithBoolStatus(status: BoolResultStatus.success);
    }

    final extension = name.split('.').last;
    if (strictOnExtensions && !allowedExtensions.contains(extension)) {
      return const ResultWithBoolStatus(status: BoolResultStatus.error);
    }

    return ResultWithBoolStatus(
      status: BoolResultStatus.success,
      value: XFile(
        (File(p.join(directory.path, name))..writeAsBytesSync(Uint8List.fromList([1, 2, 3]))).path,
      ),
    );
  }
}

/// Run the tests of the file selector extension and of the on-set photo picker built on it.
void main() {
  late Directory tempDir;

  setUp(() => tempDir = Directory.systemTemp.createTempSync('ocpt_file_selector_'));

  tearDown(() => tempDir.deleteSync(recursive: true));

  setUpAll(() => OcptGlobalManager.instance);

  group('OcptFileSelectorManagerExtension', () {
    test('hands the dialog both spellings of each extension, once', () async {
      final manager = _StubFileSelectorManager(directory: tempDir, pickedName: 'a.jpg');

      await manager.openSelectorIgnoringCase(allowedExtensions: ['jpg', 'PNG'], label: 'Images');

      expect(manager.lastAllowedExtensions, ['jpg', 'JPG', 'png', 'PNG']);
      expect(manager.lastStrict, isFalse);
    });

    test('accepts a file whose extension is upper-case', () async {
      final manager = _StubFileSelectorManager(directory: tempDir, pickedName: 'P1050262.JPG');

      final result = await manager.openSelectorIgnoringCase(
        allowedExtensions: ['jpg'],
        label: 'Images',
      );

      expect(result.status.isSuccess, isTrue);
      expect(result.value?.name, 'P1050262.JPG');
    });

    test('refuses a file whose extension is not allowed', () async {
      final manager = _StubFileSelectorManager(directory: tempDir, pickedName: 'notes.txt');

      final result = await manager.openSelectorIgnoringCase(
        allowedExtensions: ['jpg'],
        label: 'Images',
      );

      expect(result.status.isSuccess, isFalse);
    });

    test('accepts any extension when the platform may have changed it', () async {
      final manager = _StubFileSelectorManager(directory: tempDir, pickedName: 'movie.bin');

      final result = await manager.openSelectorIgnoringCase(
        allowedExtensions: ['ocptz'],
        label: 'Project package',
        isExtensionReliable: false,
      );

      expect(result.status.isSuccess, isTrue);
      expect(result.value?.name, 'movie.bin');
    });

    test('answers a success holding no file when the dialog is cancelled', () async {
      final manager = _StubFileSelectorManager(directory: tempDir, pickedName: null);

      final result = await manager.openSelectorIgnoringCase(
        allowedExtensions: ['jpg'],
        label: 'Images',
      );

      expect(result.status.isSuccess, isTrue);
      expect(result.value, isNull);
    });
  });

  group('OcptPlatformOnSetPhotoPicker', () {
    test('picks a file written with an upper-case extension', () async {
      final picker = OcptPlatformOnSetPhotoPicker(
        fileSelectorManager: _StubFileSelectorManager(
          directory: tempDir,
          pickedName: 'P1050262.JPG',
        ),
      );

      final pick = await picker.pick(OcptOnSetPhotoSource.file);

      expect(pick.status, OcptOnSetPhotoPickStatus.picked);
      expect(pick.bytes, [1, 2, 3]);
    });
  });
}
