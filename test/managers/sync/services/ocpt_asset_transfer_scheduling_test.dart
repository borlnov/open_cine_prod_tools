// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_service.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';

import 'ocpt_asset_transfer_test_doubles.dart';

/// Short delays, so that a retry is waited for in real time.
const _retryDelays = [
  Duration(milliseconds: 40),
  Duration(milliseconds: 80),
  Duration(milliseconds: 120),
];

/// Run the tests of how much [OcptAssetTransferService] asks a relay for.
void main() {
  const kind = OcptAssetKind.storyboardPanelImage;
  late TestDevice device;
  late BlobMemoryStorage storage;
  late List<OcptAssetTransferService> services;

  /// Create a service of the device, whose downloads go through [store].
  OcptAssetTransferService serviceOf({
    OcptOwnedImageStore store = const OcptOwnedImageStore(),
    List<Duration> retryDelays = _retryDelays,
  }) {
    final service = OcptAssetTransferService(
      logger: const SilentLogger(),
      database: device.database,
      projectFilePath: device.projectFilePath,
      storage: storage,
      retryDelays: retryDelays,
      store: store,
    );
    services.add(service);

    return service..start();
  }

  /// Have [service] name the continuity photos [ids] again at each change it announces, as the
  /// on-set mode does.
  void wireAsOnSet(OcptAssetTransferService service, Set<String> ids) {
    service.changes.listen((_) => service.prefetch(ids));
    service.prefetch(ids);
  }

  /// Make [count] pictures.
  List<TestPhoto> picturesOf(int count) => [
    for (var i = 0; i < count; i++) TestPhoto('a$i', 'picture $i'),
  ];

  /// Have the relay hold the files of [photo].
  void hold(TestPhoto photo) {
    storage.blobs[photo.imageDigest] = photo.image;
    storage.blobs[photo.thumbnailDigest] = photo.thumbnail;
  }

  setUp(() async {
    device = await TestDevice.create();
    storage = BlobMemoryStorage();
    services = [];
  });

  tearDown(() async {
    for (final service in services) {
      await service.stop();
    }
    await device.close();
  });

  group('a mode naming its photos again at each change', () {
    test('asks a file the relay lacks a bounded number of times', () async {
      final photo = TestPhoto('a1', 'cuff');
      await device.addPhoto(photo, withFiles: false);
      wireAsOnSet(serviceOf(), {'a1'});

      await Future<void>.delayed(const Duration(seconds: 2));

      // The first try and the three that follow it, for the thumbnail and for the image.
      expect(storage.getCount, lessThanOrEqualTo(8));
    });

    test('asks a relay that cannot be reached a bounded number of times', () async {
      final photo = TestPhoto('a1', 'cuff');
      await device.addPhoto(photo, withFiles: false);
      storage.isOffline = true;
      wireAsOnSet(serviceOf(), {'a1'});

      await Future<void>.delayed(const Duration(seconds: 2));

      expect(storage.getCount, lessThanOrEqualTo(4));
    });

    test('downloads nothing over and over on a full disk', () async {
      final photos = picturesOf(20);
      for (final photo in photos) {
        hold(photo);
        await device.addPhoto(photo, withFiles: false);
      }
      wireAsOnSet(serviceOf(store: FullDiskStore()), {for (final photo in photos) photo.assetId});

      await Future<void>.delayed(const Duration(seconds: 2));

      expect(storage.getCount, lessThanOrEqualTo(4));
    });
  });

  test('a ping right after a row does not cancel the fetch of its files', () async {
    final photo = TestPhoto('a1', 'cuff');
    hold(photo);
    serviceOf();

    await device.addPhoto(photo, withFiles: false, kind: kind);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    storage.pings.add(null);

    await eventually(() => device.has(photo.imagePath) && device.has(photo.thumbnailPath));
  });

  test('pings following one another closely do not hold the fetches back', () async {
    final photo = TestPhoto('a1', 'cuff');
    hold(photo);
    serviceOf();
    final pinging = Timer.periodic(
      const Duration(milliseconds: 50),
      (_) => storage.pings.add(null),
    );
    addTearDown(pinging.cancel);

    await device.addPhoto(photo, withFiles: false, kind: kind);

    await eventually(() => device.has(photo.imagePath), timeout: const Duration(seconds: 2));
  });

  test('following an owner who sends a hundred images asks a few times per file', () async {
    final photos = picturesOf(100);
    storage.latency = const Duration(milliseconds: 10);
    for (final photo in photos) {
      storage.blobs[photo.thumbnailDigest] = photo.thumbnail;
    }
    serviceOf();
    for (final photo in photos) {
      await device.addPhoto(photo, withFiles: false, kind: kind);
    }
    for (final photo in photos) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      storage.blobs[photo.imageDigest] = photo.image;
      storage.pings.add(null);
    }

    await eventually(
      () => photos.every((photo) => device.has(photo.imagePath)),
      timeout: const Duration(seconds: 15),
    );
    // Each thumbnail once; each image its tries, then once when the relay lists it.
    expect(storage.getCount, lessThanOrEqualTo(6 * photos.length));
    expect(storage.peakGets, lessThanOrEqualTo(4));
  }, timeout: const Timeout(Duration(seconds: 40)));

  test('a full disk is not asked to take the same files at each new row', () async {
    final photos = picturesOf(20);
    for (final photo in photos) {
      hold(photo);
    }
    serviceOf(store: FullDiskStore());
    for (final photo in photos) {
      await device.addPhoto(photo, withFiles: false, kind: kind);
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }

    expect(storage.bytesSent, lessThanOrEqualTo(4 * photos.first.image.length + 200));
  }, timeout: const Timeout(Duration(seconds: 40)));

  test('two assets holding one picture download it once', () async {
    final first = TestPhoto('a1', 'cuff');
    final second = TestPhoto('a2', 'cuff');
    hold(first);
    await device.addPhoto(first, withFiles: false, kind: kind);
    await device.addPhoto(second, withFiles: false, kind: kind);
    final service = serviceOf();

    await service.catchUp();

    expect(device.has(first.imagePath) && device.has(second.imagePath), isTrue);
    expect(device.has(first.thumbnailPath) && device.has(second.thumbnailPath), isTrue);
    expect(storage.getCount, 2);
  });

  test('a copy that arrived does not stop the other from being tried again', () async {
    final first = TestPhoto('a1', 'cuff');
    final second = TestPhoto('a2', 'cuff');
    final service = serviceOf();
    // The second asset's folder cannot be made: a file stands where it goes.
    File('${device.directory.path}/assets/a2')
      ..createSync(recursive: true)
      ..writeAsBytesSync([0]);
    hold(first);
    await device.addPhoto(first, withFiles: false, kind: kind);
    await device.addPhoto(second, withFiles: false, kind: kind);
    await service.catchUp();
    expect(device.has(first.imagePath), isTrue);
    expect(device.has(second.imagePath), isFalse);

    File('${device.directory.path}/assets/a2').deleteSync();
    await service.requestImage('a2');

    expect(device.has(second.imagePath), isTrue);
  });

  test('nothing is written once the transfers stopped', () async {
    final photo = TestPhoto('a1', 'cuff');
    hold(photo);
    final gate = storage.getGate = Completer<void>();
    final service = serviceOf();
    await device.addPhoto(photo, withFiles: false, kind: kind);
    await eventually(() => storage.runningGets == 2);

    await service.stop();
    gate.complete();
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(Directory('${device.directory.path}/assets').existsSync(), isFalse);
  });

  test('a ping while documents cannot be written still asks the relay for them', () async {
    final awaited = TestPhoto('d1', 'release');
    final unwritable = TestPhoto('d2', 'permit');
    final picture = TestPhoto('a1', 'cuff');
    storage.blobs[unwritable.imageDigest] = unwritable.image;
    await device.addPhoto(awaited, withFiles: false, kind: OcptAssetKind.document);
    await device.addPhoto(unwritable, withFiles: false, kind: OcptAssetKind.document);
    await device.addPhoto(picture, withFiles: false, kind: kind);
    // Pauses long enough to outlast the test.
    final service = serviceOf(store: FullDiskStore(), retryDelays: const [Duration(minutes: 1)]);
    expect(await service.requestImage('d1'), OcptBlobStatus.unknownBlob);
    expect(await service.requestImage('a1'), OcptBlobStatus.unknownBlob);
    expect(await service.requestImage('d2'), OcptBlobStatus.notWritten);
    storage.log.clear();

    storage.pings.add(null);

    await eventually(() => storage.log.contains('has:${awaited.imageDigest}'));
  });
}
