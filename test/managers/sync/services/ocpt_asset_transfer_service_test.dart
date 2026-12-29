// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_relay_remote_storage.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_transfer_failure.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';

import 'ocpt_asset_transfer_test_doubles.dart';

/// Short delays, so that a retry is waited for in real time.
const _retryDelays = [
  Duration(milliseconds: 40),
  Duration(milliseconds: 80),
  Duration(milliseconds: 120),
];

/// Run the tests of [OcptAssetTransferService].
void main() {
  late TestDevice device;
  late BlobMemoryStorage storage;
  late List<OcptAssetTransferService> services;

  OcptAssetTransferService serviceOf({Future<void> Function()? pushChangesets}) {
    final service = OcptAssetTransferService(
      logger: const SilentLogger(),
      database: device.database,
      projectFilePath: device.projectFilePath,
      storage: storage,
      pushChangesets: pushChangesets,
      retryDelays: _retryDelays,
    );
    services.add(service);

    return service;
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

  group('on add', () {
    test('sends the thumbnail, lets the changesets go, then sends the image', () async {
      final photo = TestPhoto('a1', 'cuff');
      await device.addPhoto(photo);
      final service = serviceOf(pushChangesets: () async => storage.log.add('push'))..start();

      await service.noteAssetAdded('a1');

      expect(storage.log, ['put:${photo.thumbnailDigest}', 'push', 'put:${photo.imageDigest}']);
      expect(storage.blobs[photo.imageDigest], photo.image);
      final records = await OcptAssetTransferOps.loadRecords(device.database);
      expect(records[photo.imageDigest]?.uploadedAt, isNotNull);
      expect(records[photo.thumbnailDigest]?.uploadedAt, isNotNull);
    });

    test('a group sends every thumbnail, pushes once, then sends every image', () async {
      final photos = [for (var i = 0; i < 6; i++) TestPhoto('a$i', 'photo $i')];
      for (final photo in photos) {
        await device.addPhoto(photo);
      }
      final service = serviceOf(pushChangesets: () async => storage.log.add('push'))..start();

      await service.noteAssetsAdded([for (final photo in photos) photo.assetId]);

      final push = storage.log.indexOf('push');
      expect(storage.log.where((line) => line == 'push'), hasLength(1));
      expect(storage.log.sublist(0, push).toSet(), {
        for (final photo in photos) 'put:${photo.thumbnailDigest}',
      });
      expect(storage.log.sublist(push + 1).toSet(), {
        for (final photo in photos) 'put:${photo.imageDigest}',
      });
    });

    test('offline, keeps the files to be sent by the next catch-up', () async {
      final photo = TestPhoto('a1', 'cuff');
      await device.addPhoto(photo);
      storage.isOffline = true;
      final service = serviceOf()..start();

      await service.noteAssetAdded('a1');
      expect(storage.blobs, isEmpty);
      final failed = await OcptAssetTransferOps.loadRecords(device.database);
      expect(failed[photo.imageDigest]?.failure, OcptAssetTransferFailure.unreachable.name);
      expect(failed[photo.imageDigest]?.uploadedAt, isNull);

      storage.isOffline = false;
      await service.catchUp();

      expect(storage.blobs.keys, containsAll([photo.imageDigest, photo.thumbnailDigest]));
      final sent = await OcptAssetTransferOps.loadRecords(device.database);
      expect(sent[photo.imageDigest]?.uploadedAt, isNotNull);
      expect(sent[photo.imageDigest]?.failure, isNull);
    });

    test('against an older relay sends nothing but still pushes the changesets', () async {
      final photo = TestPhoto('a1', 'cuff');
      await device.addPhoto(photo);
      storage.isOld = true;
      var pushes = 0;
      final service = serviceOf(pushChangesets: () async => pushes++)..start();

      await service.catchUp();
      await service.noteAssetAdded('a1');

      expect(service.isRelaySupported, isFalse);
      expect(storage.blobs, isEmpty);
      expect(pushes, 1);
    });
  });

  group('one transfer at a time', () {
    test('an upload cut is sent again by the next catch-up', () async {
      final photo = TestPhoto('a1', 'cuff');
      await device.addPhoto(photo);
      storage.cutPuts = 2;
      final service = serviceOf()..start();

      await service.catchUp();
      expect(storage.blobs, isEmpty);

      await service.catchUp();
      expect(storage.blobs.keys, containsAll([photo.imageDigest, photo.thumbnailDigest]));
    });

    test('catch-ups asked for during a long one run once more, never together', () async {
      final photo = TestPhoto('a1', 'cuff');
      await device.addPhoto(photo);
      final gate = storage.listGate = Completer<void>();
      final service = serviceOf()..start();

      final runs = [service.catchUp(), service.catchUp(), service.catchUp(), service.catchUp()];
      await eventually(() => storage.log.where((line) => line == 'list').length == 1);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(storage.log.where((line) => line == 'list'), hasLength(1));

      gate.complete();
      await Future.wait(runs);

      expect(storage.log.where((line) => line == 'list'), hasLength(2));
      expect(storage.putCounts[photo.imageDigest], 1);
      expect(storage.putCounts[photo.thumbnailDigest], 1);
    });

    test('a catch-up that waited for an upload that failed sends the file itself', () async {
      final photo = TestPhoto('a1', 'cuff');
      await device.addPhoto(photo);
      final gate = storage.putGate = Completer<void>();
      storage.cutPuts = 1;
      final service = serviceOf()..start();

      final added = service.noteAssetAdded('a1');
      await eventually(() => storage.putCounts.isNotEmpty);
      final catchUp = service.catchUp();
      await eventually(() => storage.log.contains('list'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      gate.complete();
      await Future.wait([added, catchUp]);

      expect(storage.blobs.keys, containsAll([photo.imageDigest, photo.thumbnailDigest]));
      expect(storage.putCounts[photo.thumbnailDigest], 2);
      expect(storage.putCounts[photo.imageDigest], 1);
    });

    test('a photo added during a catch-up goes up once', () async {
      final photo = TestPhoto('a1', 'cuff');
      await device.addPhoto(photo);
      final gate = storage.putGate = Completer<void>();
      final service = serviceOf()..start();

      final catchUp = service.catchUp();
      await eventually(() => storage.putCounts.isNotEmpty);
      final added = service.noteAssetAdded('a1');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      gate.complete();
      await Future.wait([catchUp, added]);

      expect(storage.putCounts[photo.imageDigest], 1);
      expect(storage.putCounts[photo.thumbnailDigest], 1);
    });
  });

  group('over a transport whose connection is cut', () {
    test('an upload that never settles is resent once by the catch-up that follows', () async {
      final photo = TestPhoto('a1', 'cuff');
      await device.addPhoto(photo);
      final hanging = _HangingPutClient();
      final healthy = _BlobRelayClient();
      final clients = [hanging, healthy];
      final relay = _SilentRelayStorage(
        logger: const SilentLogger(),
        relayBaseUri: Uri.https('relay.example.org'),
        projectId: 'project-1',
        token: 'token',
        buildOwnedHttpClient: () => clients.removeAt(0),
      );
      addTearDown(relay.dispose);
      final service = OcptAssetTransferService(
        logger: const SilentLogger(),
        database: device.database,
        projectFilePath: device.projectFilePath,
        storage: relay,
        retryDelays: _retryDelays,
      );
      services.add(service);
      service.start();

      final adding = service.noteAssetAdded('a1');
      await hanging.uploading.future;
      relay.reconnectEventsSocket();
      await adding;
      expect(healthy.stored, isNot(contains(photo.thumbnailDigest)));

      await service.catchUp();

      expect(healthy.stored.keys, containsAll([photo.imageDigest, photo.thumbnailDigest]));
      expect(healthy.putCounts[photo.thumbnailDigest], 1);
      expect(healthy.putCounts[photo.imageDigest], 1);
    }, timeout: const Timeout(Duration(seconds: 10)));
  });

  group('on receive', () {
    test('fetches the thumbnail of a row that arrives, and not its image', () async {
      final photo = TestPhoto('a1', 'cuff');
      storage.blobs[photo.thumbnailDigest] = photo.thumbnail;
      storage.blobs[photo.imageDigest] = photo.image;
      serviceOf().start();

      await device.addPhoto(photo, withFiles: false);
      await eventually(() => device.has(photo.thumbnailPath));

      expect(device.has(photo.imagePath), isFalse);
      expect(storage.log, ['get:${photo.thumbnailDigest}']);
    });

    test('tries again after 2, 5 and 15 seconds then on a ping, when the relay lacks it', () async {
      final photo = TestPhoto('a1', 'cuff');
      final service = serviceOf()..start();

      await device.addPhoto(photo, withFiles: false);
      final gets = 'get:${photo.thumbnailDigest}';
      // The first try and the three that follow it.
      await eventually(() => storage.log.where((line) => line == gets).length == 4);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(storage.log.where((line) => line == gets).length, 4);
      final failed = await OcptAssetTransferOps.loadRecords(device.database);
      expect(failed[photo.thumbnailDigest]?.failure, OcptAssetTransferFailure.unknownBlob.name);
      expect(failed[photo.thumbnailDigest]?.attempts, 4);

      storage.blobs[photo.thumbnailDigest] = photo.thumbnail;
      storage.pings.add(null);
      await eventually(() => device.has(photo.thumbnailPath));
      await Future<void>.delayed(const Duration(milliseconds: 100));

      final healed = await OcptAssetTransferOps.loadRecords(device.database);
      expect(healed[photo.thumbnailDigest]?.failure, isNull);
      expect(healed[photo.thumbnailDigest]?.attempts, 0);
      expect(service.isRunning, isTrue);
    });

    test('keeps a download only when it hashes to its digest', () async {
      final photo = TestPhoto('a1', 'cuff');
      storage.blobs[photo.thumbnailDigest] = photo.thumbnail;
      storage.corrupted[photo.thumbnailDigest] = Uint8List.fromList([1, 2, 3]);
      final service = serviceOf()..start();

      await device.addPhoto(photo, withFiles: false);
      await eventually(() => storage.log.contains('get:${photo.thumbnailDigest}'));
      await Future<void>.delayed(const Duration(milliseconds: 150));

      expect(device.has(photo.thumbnailPath), isFalse);
      final records = await OcptAssetTransferOps.loadRecords(device.database);
      expect(records[photo.thumbnailDigest]?.failure, OcptAssetTransferFailure.digestMismatch.name);
      expect(service.isRunning, isTrue);
    });
  });

  group('images', () {
    test('are downloaded ahead for what is prefetched and on demand for the rest', () async {
      final ahead = TestPhoto('a1', 'cuff');
      final other = TestPhoto('a2', 'collar');
      for (final photo in [ahead, other]) {
        storage.blobs[photo.thumbnailDigest] = photo.thumbnail;
        storage.blobs[photo.imageDigest] = photo.image;
        await device.addPhoto(photo, withFiles: false);
      }
      final service = serviceOf()..start();

      service.prefetch({'a1'});
      await eventually(() => device.has(ahead.imagePath));
      await eventually(() => device.has(other.thumbnailPath));
      expect(device.has(other.imagePath), isFalse);

      final status = await service.requestImage('a2');

      expect(status, OcptBlobStatus.ok);
      expect(device.has(other.imagePath), isTrue);
    });

    test('asked for one photo of a person, fetches no other', () async {
      final asked = TestPhoto('a1', 'face');
      final other = TestPhoto('a2', 'other face');
      for (final photo in [asked, other]) {
        storage.blobs[photo.thumbnailDigest] = photo.thumbnail;
        storage.blobs[photo.imageDigest] = photo.image;
        await device.addPhoto(photo, withFiles: false, kind: OcptAssetKind.personPhoto);
      }
      final service = serviceOf()..start();
      await service.catchUp();
      expect(device.has(asked.thumbnailPath), isTrue);
      expect(device.has(other.thumbnailPath), isTrue);
      expect(device.has(asked.imagePath), isFalse);

      expect(await service.requestImage('a1'), OcptBlobStatus.ok);
      await service.catchUp();

      expect(device.has(asked.imagePath), isTrue);
      expect(device.has(other.imagePath), isFalse);
      expect(storage.log, isNot(contains('get:${other.imageDigest}')));
    });

    test('an image the relay lacks is unknown, and fetched at the ping that brings it', () async {
      final photo = TestPhoto('a1', 'cuff');
      storage.blobs[photo.thumbnailDigest] = photo.thumbnail;
      await device.addPhoto(photo, withFiles: false);
      final service = serviceOf()..start();
      await service.catchUp();
      expect(device.has(photo.thumbnailPath), isTrue);

      final status = await service.requestImage('a1');
      expect(status, OcptBlobStatus.unknownBlob);

      storage.blobs[photo.imageDigest] = photo.image;
      storage.pings.add(null);
      await eventually(() => device.has(photo.imagePath));
    });
  });

  group('catch-up', () {
    test('sends what the relay lacks and fetches what is missing here, both ways', () async {
      final mine = TestPhoto('a1', 'cuff');
      final theirs = TestPhoto('a2', 'collar');
      await device.addPhoto(mine);
      await device.addPhoto(theirs, withFiles: false);
      storage.blobs[theirs.thumbnailDigest] = theirs.thumbnail;
      storage.blobs[theirs.imageDigest] = theirs.image;
      final service = serviceOf()..start();
      service.prefetch({'a2'});

      await service.catchUp();

      expect(storage.blobs[mine.imageDigest], mine.image);
      expect(storage.blobs[mine.thumbnailDigest], mine.thumbnail);
      await eventually(() => device.has(theirs.imagePath));
      expect(device.has(theirs.thumbnailPath), isTrue);
      // The thumbnails go up before the images.
      final puts = storage.log.where((line) => line.startsWith('put:')).toList();
      expect(puts, ['put:${mine.thumbnailDigest}', 'put:${mine.imageDigest}']);
    });

    test('forgets a blob the relay no longer lists, and sends it again', () async {
      final photo = TestPhoto('a1', 'cuff');
      await device.addPhoto(photo);
      final service = serviceOf()..start();
      await service.catchUp();
      expect(
        (await OcptAssetTransferOps.loadRecords(device.database))[photo.imageDigest],
        isNotNull,
      );

      storage.blobs.clear();
      await service.catchUp();

      expect(storage.blobs.keys, contains(photo.imageDigest));
      final record = (await OcptAssetTransferOps.loadRecords(device.database))[photo.imageDigest];
      expect(record?.uploadedAt, isNotNull);
    });

    test('a relay that has the blobs of the files already is left alone', () async {
      final photo = TestPhoto('a1', 'cuff');
      await device.addPhoto(photo);
      storage.blobs[photo.imageDigest] = photo.image;
      storage.blobs[photo.thumbnailDigest] = photo.thumbnail;
      final service = serviceOf()..start();

      await service.catchUp();

      expect(storage.log.where((line) => line.startsWith('put:')), isEmpty);
      final records = await OcptAssetTransferOps.loadRecords(device.database);
      expect(records[photo.imageDigest]?.uploadedAt, isNotNull);
    });

    test('an older relay stops every transfer, until a catch-up finds it updated', () async {
      final photo = TestPhoto('a1', 'cuff');
      await device.addPhoto(photo);
      storage.isOld = true;
      final service = serviceOf()..start();

      await service.catchUp();
      expect(service.isRelaySupported, isFalse);
      expect(storage.log, ['list']);

      storage.isOld = false;
      await service.catchUp();

      expect(service.isRelaySupported, isTrue);
      expect(storage.blobs.keys, contains(photo.imageDigest));
    });

    test('an offline relay changes nothing', () async {
      final photo = TestPhoto('a1', 'cuff');
      await device.addPhoto(photo);
      storage.isOffline = true;
      final service = serviceOf()..start();

      await service.catchUp();

      expect(service.isRelaySupported, isTrue);
      expect(storage.blobs, isEmpty);
    });
  });

  test('announces what moved, and never throws on a closed project', () async {
    final photo = TestPhoto('a1', 'cuff');
    await device.addPhoto(photo);
    final service = serviceOf()..start();
    var announced = 0;
    service.changes.listen((_) => announced++);

    await service.catchUp();
    await eventually(() => announced > 0);

    await device.database.close();
    await service.catchUp();
    await service.noteAssetAdded('a1');
  });
}

/// An HTTP client whose uploads never settle by themselves.
class _HangingPutClient extends http.BaseClient {
  /// Completes when the first upload was sent.
  final Completer<void> uploading = Completer<void>();

  /// Hang on a put, answer nothing else.
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (request.method == 'PUT') {
      if (!uploading.isCompleted) {
        uploading.complete();
      }

      return Completer<http.StreamedResponse>().future;
    }

    return Future.value(http.StreamedResponse(Stream.value(utf8.encode('[]')), 200));
  }
}

/// An HTTP client standing for a relay that keeps the blobs it is sent.
class _BlobRelayClient extends http.BaseClient {
  /// The blobs held, by id.
  final Map<String, List<int>> stored = {};

  /// How many times each blob was sent, by id.
  final Map<String, int> putCounts = {};

  /// Keep the blob of a put, list the ids on a get.
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.method == 'PUT') {
      final id = request.url.pathSegments.last;
      putCounts[id] = (putCounts[id] ?? 0) + 1;
      stored[id] = await request.finalize().expand((chunk) => chunk).toList();

      return http.StreamedResponse(const Stream.empty(), 200);
    }

    return http.StreamedResponse(Stream.value(utf8.encode(jsonEncode(stored.keys.toList()))), 200);
  }
}

/// A relay transport that opens no socket.
class _SilentRelayStorage extends OcptRelayRemoteStorage {
  /// Emit nothing, opening no socket.
  @override
  Stream<void> get newWorkStream => const Stream.empty();

  /// Emit nothing, opening no socket.
  @override
  Stream<String> get presenceStream => const Stream.empty();

  /// Class constructor
  _SilentRelayStorage({
    required super.logger,
    required super.relayBaseUri,
    required super.projectId,
    required super.token,
    required super.buildOwnedHttpClient,
  });
}
