// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:typed_data';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_document_reader.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';
import 'package:open_cine_prod_tools/models/ocpt_owned_document_reading.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_document_spec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_image_spec.dart';

/// A file that says it weighs [_length] bytes and counts whether anyone loaded it.
class _SizedFile extends XFile {
  /// How many times its bytes were asked for.
  int loads = 0;

  /// The size it says.
  final int _length;

  /// Class constructor
  _SizedFile(super.path, this._length);

  /// Answer the size it says.
  @override
  Future<int> length() async => _length;

  /// Count the load and answer nothing.
  @override
  Future<Uint8List> readAsBytes() async {
    loads++;
    return Uint8List(0);
  }
}

/// Run the tests of [OcptOwnedDocumentReader].
void main() {
  late Directory directory;

  setUp(() async => directory = await Directory.systemTemp.createTemp('ocpt_document_reader_'));
  tearDown(() => directory.delete(recursive: true));

  const reader = OcptOwnedDocumentReader();

  test('a document is read with its digest, its lowercase extension and its name', () async {
    final file = File('${directory.path}/Release.PDF')..writeAsBytesSync([1, 2, 3]);

    final reading = await reader.read(XFile(file.path));

    final document = (reading as OcptOwnedDocumentRead).document;
    expect(document.bytes, [1, 2, 3]);
    expect(document.byteLength, 3);
    expect(document.contentDigest, sha256.convert([1, 2, 3]).toString());
    expect(document.extension, 'pdf');
    expect(document.originalName, 'Release.PDF');
  });

  test('a type the project takes none of is refused without being loaded', () async {
    for (final name in ['evil.exe', 'evil.desktop', 'run.bat', 'bare', 'a.pdf.exe']) {
      final file = _SizedFile('${directory.path}/$name', 3);

      expect(await reader.read(file), const OcptOwnedDocumentRefused(), reason: name);
      expect(file.loads, 0, reason: name);
    }
  });

  test('a file over the limit is told too large before it is loaded', () async {
    final file = _SizedFile('${directory.path}/big.pdf', ocptOwnedDocumentMaxBytes + 1);

    expect(await reader.read(file), const OcptOwnedDocumentTooLarge());
    expect(file.loads, 0);

    final atLimit = _SizedFile('${directory.path}/fits.pdf', ocptOwnedDocumentMaxBytes);
    expect(await reader.read(atLimit), isA<OcptOwnedDocumentRead>());
  });

  test('a file that cannot be read is told unreadable', () async {
    expect(
      await reader.read(XFile('${directory.path}/absent.pdf')),
      const OcptOwnedDocumentUnreadable(),
    );
  });

  test('a picked photo of another type is not encoded', () async {
    final file = _SizedFile('${directory.path}/picture.pdf', 3);

    expect(
      await const OcptOwnedImageEncoder().encodePickedPhoto(
        file,
        spec: OcptOwnedImageSpec.resourcePhoto,
      ),
      isNull,
    );
    expect(file.loads, 0);
  });

  test('a document is written once under an owned path and nowhere else', () async {
    final project = '${directory.path}/a/movie.ocpt';
    const store = OcptOwnedImageStore();
    final bytes = Uint8List.fromList([1, 2, 3]);

    await store.writeDocument(
      projectFilePath: project,
      documentPath: 'assets/a1/0123456789abcdef.pdf',
      bytes: bytes,
    );

    expect(File('${directory.path}/a/assets/a1/0123456789abcdef.pdf').readAsBytesSync(), bytes);
    for (final path in ['../x.pdf', 'assets/a1/x.exe']) {
      await expectLater(
        store.writeDocument(projectFilePath: project, documentPath: path, bytes: bytes),
        throwsA(isA<FileSystemException>()),
      );
    }
  });
}
