// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';

/// Run the tests of what [OcptOwnedImageStore] leaves behind when it cannot write.
void main() {
  test('a write that fails leaves no half-written file', () async {
    final directory = await Directory.systemTemp.createTemp('ocpt_owned_image_store_');
    addTearDown(() => directory.delete(recursive: true));
    // A folder with something in it stands where the file goes, so the rename fails.
    await File('${directory.path}/assets/a1/picture.jpg/taken').create(recursive: true);
    final bytes = Uint8List.fromList([1, 2, 3]);

    await expectLater(
      const OcptOwnedImageStore().writeDownloaded(
        projectFilePath: '${directory.path}/movie.ocpt',
        relativePath: 'assets/a1/picture.jpg',
        bytes: bytes,
        digest: sha256.convert(bytes).toString(),
      ),
      throwsA(isA<FileSystemException>()),
    );

    expect(File('${directory.path}/assets/a1/picture.jpg.part').existsSync(), isFalse);
  });
}
