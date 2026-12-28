// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';

import 'ocpt_asset_transfer_test_doubles.dart';

/// Run the tests of what the transfers do with the files of erased people.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late TestDevice device;
  late BlobMemoryStorage storage;
  late OcptAssetTransferService service;
  late int removals;

  final photo = TestPhoto('asset-1', 'ada');

  void build() {
    service = OcptAssetTransferService(
      logger: const SilentLogger(),
      database: device.database,
      projectFilePath: device.projectFilePath,
      storage: storage,
      onFilesRemoved: () async => removals++,
      retryDelays: const [],
      pingListingInterval: const Duration(milliseconds: 10),
    )..start();
  }

  Set<String> digestsOf(TestPhoto of) => {of.imageDigest, of.thumbnailDigest};

  Set<String> deleted() => {
    for (final line in storage.log)
      if (line.startsWith('delete:')) line.substring('delete:'.length),
  };

  void holdOnRelay(TestPhoto of) {
    storage.blobs[of.imageDigest] = of.image;
    storage.blobs[of.thumbnailDigest] = of.thumbnail;
  }

  setUp(() async {
    device = await TestDevice.create();
    storage = BlobMemoryStorage();
    removals = 0;
  });

  tearDown(() async {
    await service.stop();
    await device.close();
  });

  test('an erasure removes the files here, then on the relay', () async {
    await device.addPhoto(photo, personId: 'ada', kind: OcptAssetKind.personPhoto);
    holdOnRelay(photo);
    build();
    await service.catchUp();

    await device.erase('ada', assetIds: ['asset-1']);

    await eventually(() => storage.blobs.isEmpty);
    expect(device.has(photo.imagePath), isFalse);
    expect(device.has(photo.thumbnailPath), isFalse);
    expect(removals, 1);
  });

  test('a catch-up deletes what is listed of the erased, every time', () async {
    await device.addPhoto(photo, personId: 'ada', kind: OcptAssetKind.personPhoto);
    await device.erase('ada', assetIds: ['asset-1']);
    holdOnRelay(photo);
    build();

    await service.catchUp();
    expect(storage.blobs, isEmpty);

    // Another device sent them again.
    holdOnRelay(photo);
    await service.catchUp();

    expect(storage.blobs, isEmpty);
  });

  test('nothing is asked deleted when nothing erased is listed', () async {
    await device.addPhoto(photo, personId: 'ada', kind: OcptAssetKind.personPhoto);
    await device.erase('ada', assetIds: ['asset-1']);
    build();

    await service.catchUp();
    await service.catchUp();

    expect(deleted(), isEmpty);
  });

  test('a blob a row to keep holds stays on the relay', () async {
    final twin = TestPhoto('asset-2', 'ada');
    await device.addPhoto(photo, personId: 'ada', kind: OcptAssetKind.personPhoto);
    await device.addPhoto(twin, personId: 'bob', kind: OcptAssetKind.personPhoto);
    holdOnRelay(photo);
    build();

    await device.erase('ada', assetIds: ['asset-1']);
    await service.catchUp();

    expect(storage.blobs.keys.toSet(), digestsOf(photo));
    expect(deleted(), isEmpty);
    expect(device.has(twin.imagePath), isTrue);
  });

  test('a shared blob the relay lost is sent again from the row kept', () async {
    final twin = TestPhoto('asset-2', 'ada');
    await device.addPhoto(photo, personId: 'ada', kind: OcptAssetKind.personPhoto);
    await device.addPhoto(twin, personId: 'bob', kind: OcptAssetKind.personPhoto);
    build();
    await service.catchUp();

    await device.erase('ada', assetIds: ['asset-1']);

    await eventually(() => storage.blobs.length == 2);
    expect(storage.blobs.keys.toSet(), digestsOf(photo));
  });

  test('a relay that cannot be reached is asked again at the next catch-up', () async {
    await device.addPhoto(photo, personId: 'ada', kind: OcptAssetKind.personPhoto);
    holdOnRelay(photo);
    storage.isOffline = true;
    build();
    await service.catchUp();
    await device.erase('ada', assetIds: ['asset-1']);
    await eventually(() => !device.has(photo.imagePath));

    storage.isOffline = false;
    await service.catchUp();

    expect(storage.blobs, isEmpty);
  });

  test('a relay that deletes nothing still takes and gives the other files', () async {
    final other = TestPhoto('asset-2', 'bob');
    await device.addPhoto(photo, personId: 'ada', kind: OcptAssetKind.personPhoto);
    await device.addPhoto(other);
    await device.erase('ada', assetIds: ['asset-1']);
    holdOnRelay(photo);
    storage.cannotDelete = true;
    build();

    await service.catchUp();

    expect(storage.blobs.keys, containsAll(digestsOf(other)));
    expect(service.isRelaySupported, isTrue);
    storage.cannotDelete = false;
    await service.catchUp();
    expect(storage.blobs.keys.toSet(), digestsOf(other));
  });

  test('an upload under way when the person is erased is followed by a deletion', () async {
    await device.addPhoto(photo, personId: 'ada', kind: OcptAssetKind.personPhoto);
    build();
    await service.catchUp();
    storage.putGate = Completer<void>();
    final sending = service.noteAssetAdded('asset-1');
    await eventually(() => storage.putCounts[photo.thumbnailDigest] == 2);

    await device.erase('ada', assetIds: ['asset-1']);
    await eventually(() => !device.has(photo.imagePath));
    storage.putGate!.complete();
    await sending;

    await eventually(() => storage.blobs.isEmpty);
  });

  test('a download ending after the erasure leaves no file', () async {
    await device.addPhoto(
      photo,
      personId: 'ada',
      kind: OcptAssetKind.personPhoto,
      withFiles: false,
    );
    holdOnRelay(photo);
    storage.getGate = Completer<void>();
    build();
    final asked = service.requestImage('asset-1');
    await eventually(() => storage.runningGets > 0);

    await device.erase('ada', assetIds: ['asset-1']);
    storage.getGate!.complete();
    await asked;
    await service.stop();

    expect(await asked, isNot(OcptBlobStatus.ok));
    expect(device.has(photo.imagePath), isFalse);
    expect(device.has(photo.thumbnailPath), isFalse);
  });

  test('a download ending after its row was deleted leaves no file', () async {
    await device.addPhoto(photo, withFiles: false);
    holdOnRelay(photo);
    storage.getGate = Completer<void>();
    build();
    final asked = service.requestImage('asset-1');
    await eventually(() => storage.runningGets > 0);

    await (device.database.update(device.database.ocptAssetsTable))
        .write(const OcptAssetsTableCompanion(isDeleted: Value(true)));
    storage.getGate!.complete();
    await asked;
    await service.stop();

    expect(device.has(photo.imagePath), isFalse);
  });

  /// How many listings the relay was asked for.
  int listings() => storage.log.where((line) => line == 'list').length;

  /// Let what the writes started settle.
  Future<void> settled() => Future<void>.delayed(const Duration(milliseconds: 200));

  test('the last holder of a shared photo erased, the blobs go while the session runs', () async {
    final twin = TestPhoto('asset-2', 'ada');
    await device.addPhoto(photo, personId: 'ada', kind: OcptAssetKind.personPhoto);
    await device.addPhoto(twin, personId: 'bob', kind: OcptAssetKind.personPhoto);
    build();
    await service.catchUp();
    final before = listings();
    await device.erase('ada', assetIds: ['asset-1']);
    await eventually(() => listings() > before);
    await settled();
    expect(storage.blobs.keys.toSet(), digestsOf(photo));

    await device.erase('bob', assetIds: ['asset-2']);

    await eventually(() => storage.blobs.isEmpty);
  });

  test('a listing that failed is asked again at the next write', () async {
    await device.addPhoto(photo, personId: 'ada', kind: OcptAssetKind.personPhoto);
    build();
    await service.catchUp();
    final before = listings();
    storage.isRefusing = true;
    await device.erase('ada', assetIds: ['asset-1']);
    await eventually(() => listings() > before);
    await settled();

    storage.isRefusing = false;
    await device.addPhoto(TestPhoto('asset-2', 'bob'));

    await eventually(() => !storage.blobs.containsKey(photo.imageDigest));
  });

  test('a relay that deletes nothing is not asked again at each write', () async {
    await device.addPhoto(photo, personId: 'ada', kind: OcptAssetKind.personPhoto);
    build();
    await service.catchUp();
    storage.cannotDelete = true;
    final before = listings();
    await device.erase('ada', assetIds: ['asset-1']);
    await eventually(() => listings() > before);
    await settled();
    final asked = listings();

    await device.addPhoto(TestPhoto('asset-2', 'bob'));
    await settled();

    expect(listings(), asked);
  });

  test('nothing is deleted on the relay before the device has caught up', () async {
    await device.addPhoto(photo, personId: 'ada', kind: OcptAssetKind.personPhoto);
    holdOnRelay(photo);
    build();

    await device.erase('ada', assetIds: ['asset-1']);
    await eventually(() => !device.has(photo.imagePath));
    await settled();

    expect(deleted(), isEmpty);
    await service.catchUp();
    expect(storage.blobs, isEmpty);
  });

  test('a shared blob sent again never holds back the removal of files', () async {
    final twin = TestPhoto('asset-2', 'ada');
    final other = TestPhoto('asset-3', 'carol');
    await device.addPhoto(photo, personId: 'ada', kind: OcptAssetKind.personPhoto);
    await device.addPhoto(twin, personId: 'bob', kind: OcptAssetKind.personPhoto);
    await device.addPhoto(other, personId: 'carol', kind: OcptAssetKind.personPhoto);
    build();
    await service.catchUp();
    storage.blobs.remove(photo.imageDigest);
    storage.putGate = Completer<void>();
    await device.erase('ada', assetIds: ['asset-1']);
    await eventually(() => storage.putCounts[photo.imageDigest] == 2);

    await device.erase('carol', assetIds: ['asset-3']);

    await eventually(() => !device.has(other.imagePath));
    storage.putGate!.complete();
  });

  test('a shared document sent again waits for its turn among the documents', () async {
    final shared = TestPhoto('asset-1', 'contract');
    final twin = TestPhoto('asset-2', 'contract');
    final long = TestPhoto('asset-3', 'long');
    for (final (file, person) in [(shared, 'ada'), (twin, 'bob')]) {
      await device.addPhoto(
        file,
        personId: person,
        kind: OcptAssetKind.document,
        withThumbnail: false,
      );
    }
    build();
    await service.catchUp();
    await eventually(() => storage.blobs.containsKey(shared.imageDigest));
    storage.blobs.remove(shared.imageDigest);
    storage.putGate = Completer<void>();
    await device.addPhoto(long, kind: OcptAssetKind.document, withThumbnail: false);
    unawaited(service.noteAssetAdded('asset-3'));
    await eventually(() => storage.putCounts.containsKey(long.imageDigest));

    await device.erase('ada', assetIds: ['asset-1']);
    await settled();

    expect(storage.putCounts[shared.imageDigest], 1);
    storage.putGate!.complete();
    await eventually(() => storage.putCounts[shared.imageDigest] == 2);
  });

  test('the shared blobs a relay lost are sent again no more than four at a time', () async {
    final erased = <String>[];
    for (var i = 0; i < 5; i++) {
      await device.addPhoto(
        TestPhoto('asset-$i', 'shared $i'),
        personId: 'ada',
        kind: OcptAssetKind.personPhoto,
      );
      await device.addPhoto(
        TestPhoto('twin-$i', 'shared $i'),
        personId: 'bob',
        kind: OcptAssetKind.personPhoto,
      );
      erased.add('asset-$i');
    }
    build();
    await service.catchUp();
    storage.blobs.clear();
    storage.log.clear();
    storage.putGate = Completer<void>();

    await device.erase('ada', assetIds: erased);
    await eventually(() => storage.log.any((line) => line.startsWith('put:')));
    await settled();

    expect(storage.log.where((line) => line.startsWith('put:')), hasLength(4));
    storage.putGate!.complete();
    await eventually(() => storage.blobs.length == 10);
  });
}
