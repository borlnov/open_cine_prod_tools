// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_file_digest.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';

/// Run the tests of what [OcptOwnedImageStore] leaves behind when it cannot write, and of the paths
/// it refuses.
void main() {
  test('a path naming no owned file is neither written nor read', () async {
    final directory = await Directory.systemTemp.createTemp('ocpt_owned_image_store_');
    addTearDown(() => directory.delete(recursive: true));
    final project = '${directory.path}/a/movie.ocpt';
    await Directory('${directory.path}/a').create();
    final secret = File('${directory.path}/secret.txt')..writeAsStringSync('mine');
    final bytes = Uint8List.fromList([1, 2, 3]);
    const store = OcptOwnedImageStore();

    for (final path in ['../climbing.jpg', '${directory.path}/absolute.jpg', 'x.jpg']) {
      expect(
        await store.writeDownloaded(
          projectFilePath: project,
          relativePath: path,
          bytes: bytes,
          digest: sha256.convert(bytes).toString(),
        ),
        isFalse,
      );
    }
    for (final path in ['../secret.txt', secret.path]) {
      expect(store.holds(projectFilePath: project, relativePath: path), isFalse);
      expect(await store.read(projectFilePath: project, relativePath: path), isNull);
    }

    expect(directory.listSync(recursive: true).whereType<File>().map((file) => file.path), [
      secret.path,
    ]);
  });

  test('a file hashed in an isolate has the digest of a file hashed here', () async {
    for (final length in [10, ocptDigestInIsolateThreshold + 1]) {
      final bytes = Uint8List(length)..[length - 1] = 7;

      expect(await ocptFileDigestOf(bytes), sha256.convert(bytes).toString());
    }
  });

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
