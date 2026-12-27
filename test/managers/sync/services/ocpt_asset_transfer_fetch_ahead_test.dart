// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_service.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';

import 'ocpt_asset_transfer_test_doubles.dart';

/// Short delays, so that a retry is waited for in real time.
const _retryDelays = [Duration(milliseconds: 40), Duration(milliseconds: 80)];

/// The kinds of picture every device fetches in full as soon as it can.
const _fetchedAhead = [OcptAssetKind.storyboardPanelImage, OcptAssetKind.floorPlanUnderlay];

/// Run the tests of the pictures [OcptAssetTransferService] fetches without being asked.
void main() {
  late TestDevice sharer;
  late TestDevice device;
  late BlobMemoryStorage storage;
  late List<OcptAssetTransferService> services;

  OcptAssetTransferService serviceOf(TestDevice owner) {
    final service = OcptAssetTransferService(
      logger: const SilentLogger(),
      database: owner.database,
      projectFilePath: owner.projectFilePath,
      storage: storage,
      retryDelays: _retryDelays,
    );
    services.add(service);

    return service;
  }

  setUp(() async {
    sharer = await TestDevice.create();
    device = await TestDevice.create();
    storage = BlobMemoryStorage();
    services = [];
  });

  tearDown(() async {
    for (final service in services) {
      await service.stop();
    }
    await sharer.close();
    await device.close();
  });

  /// Tell whether both files of [photo] are on [owner].
  bool hasBoth(TestDevice owner, TestPhoto photo) =>
      owner.has(photo.imagePath) && owner.has(photo.thumbnailPath);

  /// Put [photos] of [kind] on the sharer and send their files to the relay, their rows alone on
  /// the other device.
  Future<void> share(List<TestPhoto> photos, {required OcptAssetKind kind}) async {
    for (final photo in photos) {
      await sharer.addPhoto(photo, kind: kind);
      await device.addPhoto(photo, kind: kind, withFiles: false);
    }
    final sending = serviceOf(sharer)..start();
    await sending.catchUp();
  }

  for (final kind in _fetchedAhead) {
    test('a device that joins fetches every ${kind.name} in full', () async {
      final photo = TestPhoto('a1', 'kitchen');
      await share([photo], kind: kind);
      final service = serviceOf(device)..start();

      await service.catchUp();

      expect(hasBoth(device, photo), isTrue);
    });

    test('a ${kind.name} added after the share arrives with nothing asked', () async {
      serviceOf(device).start();
      final sending = serviceOf(sharer)..start();
      final photo = TestPhoto('a1', 'kitchen');
      await sharer.addPhoto(photo, kind: kind);
      await sending.noteAssetAdded('a1');

      await device.addPhoto(photo, kind: kind, withFiles: false);

      await eventually(() => hasBoth(device, photo));
    });
  }

  test('a continuity photo is fetched in full only when it is named or asked for', () async {
    final photo = TestPhoto('a1', 'cuff');
    await share([photo], kind: OcptAssetKind.onSetPhoto);
    final service = serviceOf(device)..start();

    await service.catchUp();

    expect(device.has(photo.thumbnailPath), isTrue);
    expect(device.has(photo.imagePath), isFalse);
  });

  test('every thumbnail is asked for before the images', () async {
    final photos = [for (var i = 0; i < 9; i++) TestPhoto('a$i', 'photo $i')];
    await share(photos, kind: OcptAssetKind.storyboardPanelImage);
    storage.log.clear();
    final service = serviceOf(device)..start();

    await service.catchUp();

    final gets = storage.log.where((line) => line.startsWith('get:')).toList();
    expect(gets, hasLength(18));
    expect(gets.take(9).toSet(), {for (final photo in photos) 'get:${photo.thumbnailDigest}'});
  });

  test('two assets holding the same picture both get their files', () async {
    final first = TestPhoto('a1', 'kitchen');
    final second = TestPhoto('a2', 'kitchen');
    await share([first, second], kind: OcptAssetKind.storyboardPanelImage);
    final service = serviceOf(device)..start();

    await service.catchUp();

    expect(hasBoth(device, first), isTrue);
    expect(hasBoth(device, second), isTrue);
  });

  test('offline, nothing is asked again until the connection is back', () async {
    final photo = TestPhoto('a1', 'kitchen');
    await share([photo], kind: OcptAssetKind.storyboardPanelImage);
    storage
      ..isOffline = true
      ..log.clear();
    final service = serviceOf(device)..start();
    // As the on-set mode does: what is named is named again at each change.
    service.changes.listen((_) => service.prefetch({'a1'}));

    await service.catchUp();
    await service.requestImage('a1');
    // The reading the new rows call for is over.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final asked = storage.log.length;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(storage.log, hasLength(asked));

    storage.isOffline = false;
    await service.catchUp();

    expect(hasBoth(device, photo), isTrue);
  });

  test('a relay without blobs is asked nothing more than once', () async {
    final photos = [for (var i = 0; i < 9; i++) TestPhoto('a$i', 'photo $i')];
    await share(photos, kind: OcptAssetKind.storyboardPanelImage);
    storage
      ..isOld = true
      ..log.clear();
    final service = serviceOf(device)..start();

    await service.catchUp();
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(service.isRelaySupported, isFalse);
    expect(storage.log, ['list']);
  });

  test('a file that cannot be written does not keep the others from arriving', () async {
    final photos = [for (var i = 0; i < 9; i++) TestPhoto('a$i', 'photo $i')];
    await share(photos, kind: OcptAssetKind.storyboardPanelImage);
    // A file where the folder of the first asset goes: nothing can be written under it.
    File('${device.directory.path}/assets/a0')
      ..createSync(recursive: true)
      ..writeAsStringSync('');
    final service = serviceOf(device)..start();

    await service.catchUp();

    expect(photos.skip(1).every((photo) => hasBoth(device, photo)), isTrue);
    expect(device.has(photos.first.imagePath), isFalse);
  });

  test('only a continuity photo being fetched moves the changes told', () async {
    for (final kind in [..._fetchedAhead, OcptAssetKind.onSetPhoto]) {
      final photo = TestPhoto('a-${kind.name}', kind.name);
      storage.blobs[photo.imageDigest] = photo.image;
      storage.blobs[photo.thumbnailDigest] = photo.thumbnail;
      final service = serviceOf(device)..start();
      var told = 0;
      service.changes.listen((_) => told++);

      await device.addPhoto(photo, withFiles: false, kind: kind);
      await eventually(() => device.has(photo.thumbnailPath));
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(told > 0, kind == OcptAssetKind.onSetPhoto, reason: kind.name);
      await service.stop();
    }
  });

  test('each file that arrives is told with its kind, a send or a failure is not', () async {
    final photo = TestPhoto('a1', 'kitchen');
    await sharer.addPhoto(photo, kind: OcptAssetKind.floorPlanUnderlay);
    await device.addPhoto(photo, withFiles: false, kind: OcptAssetKind.floorPlanUnderlay);
    final sending = serviceOf(sharer)..start();
    final sent = <OcptAssetKind>[];
    sending.arrivals.listen(sent.add);
    final service = serviceOf(device)..start();
    final arrived = <OcptAssetKind>[];
    service.arrivals.listen(arrived.add);

    // The relay holds nothing yet: asking fails, and nothing arrived.
    await service.catchUp();
    await sending.catchUp();
    expect(arrived, isEmpty);

    await service.catchUp();
    await Future<void>.delayed(Duration.zero);

    expect(arrived, [OcptAssetKind.floorPlanUnderlay, OcptAssetKind.floorPlanUnderlay]);
    expect(sent, isEmpty);
  });
}
