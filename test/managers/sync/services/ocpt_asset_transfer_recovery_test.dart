// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_service.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';

import 'ocpt_asset_transfer_test_doubles.dart';

/// Run the tests of how [OcptAssetTransferService] gets over a relay or a disk that failed.
void main() {
  late TestDevice device;
  late BlobMemoryStorage storage;
  late OcptAssetTransferService service;

  /// Create the service of [device].
  OcptAssetTransferService build() => OcptAssetTransferService(
    logger: const SilentLogger(),
    database: device.database,
    projectFilePath: device.projectFilePath,
    storage: storage,
  )..start();

  /// Write the rows of [count] photos, their files being on the relay when [isHeld].
  Future<List<TestPhoto>> addPhotos(int count, {bool isHeld = true}) async {
    final photos = [for (var i = 0; i < count; i++) TestPhoto('a$i', 'picture $i')];
    for (final photo in photos) {
      if (isHeld) {
        storage.blobs[photo.thumbnailDigest] = photo.thumbnail;
      }
      await device.addPhoto(photo, withFiles: false);
    }

    return photos;
  }

  setUp(() async {
    device = await TestDevice.create();
    storage = BlobMemoryStorage();
  });

  tearDown(() async {
    await service.stop();
    await device.close();
  });

  test('every file arrives after the relay answered errors for a while', () async {
    storage.isRefusing = true;
    service = build();
    final photos = await addPhotos(12);
    await eventually(() => storage.getCount > 0);
    await Future<void>.delayed(const Duration(seconds: 1));

    storage.isRefusing = false;

    await eventually(
      () => photos.every((photo) => device.has(photo.thumbnailPath)),
      timeout: const Duration(seconds: 15),
    );
  });

  test('a local copy that cannot be read is asked of the relay', () async {
    service = build();
    final held = TestPhoto('a1', 'same');
    final wanted = TestPhoto('a2', 'same');
    await device.addPhoto(held);
    storage.blobs[wanted.thumbnailDigest] = wanted.thumbnail;
    final copy = ocptAssetLocalPathOf(device.projectFilePath, held.thumbnailPath);
    await Process.run('chmod', ['000', copy]);

    await device.addPhoto(wanted, withFiles: false);

    await eventually(() => device.has(wanted.thumbnailPath));
  });
}
