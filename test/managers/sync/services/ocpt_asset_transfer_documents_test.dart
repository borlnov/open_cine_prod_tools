// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_transfer_failure.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';

import 'ocpt_asset_transfer_test_doubles.dart';

/// Short delays, so that a retry is waited for in real time.
const _retryDelays = [Duration(milliseconds: 40), Duration(milliseconds: 80)];

/// The kinds of the files a device never fetches on its own.
const _documentKinds = [OcptAssetKind.document, OcptAssetKind.receipt];

/// A document of a test: one file, as bytes, with its digest and no thumbnail.
class _Document {
  /// The id of the asset.
  final String assetId;

  /// What the asset is.
  final OcptAssetKind kind;

  /// The bytes of the file.
  final Uint8List bytes;

  /// The digest of the file.
  String get digest => blobIdOf(bytes);

  /// The path of the file relative to the project file.
  String get path =>
      ocptOwnedDocumentRelativePath(assetId: assetId, contentDigest: digest, extension: 'pdf');

  /// Create the document [assetId] whose file holds [name].
  _Document(this.assetId, String name, {this.kind = OcptAssetKind.document})
    : bytes = Uint8List.fromList(utf8.encode('document $name'));

  /// Write the row of this document on [device], and its file when [withFile].
  Future<void> addTo(TestDevice device, {bool withFile = true}) async {
    await device.database
        .into(device.database.ocptAssetsTable)
        .insert(
          OcptAssetsTableCompanion.insert(
            id: assetId,
            kind: kind,
            path: path,
            addedAt: DateTime(2026),
            contentDigest: Value(digest),
            byteLength: Value(bytes.length),
          ),
        );
    if (withFile) {
      await device.writeFile(path, bytes);
    }
  }
}

/// A relay that holds back the calls of the digests [gated], and counts those running at once.
class _GatedStorage extends BlobMemoryStorage {
  /// The digests whose calls wait for [gate].
  final Set<String> gated = {};

  /// What a gated call waits for.
  final Completer<void> gate = Completer<void>();

  /// How many calls of a gated digest are running.
  int running = 0;

  /// The most gated calls that ever ran at once.
  int peak = 0;

  /// Keep the blob once the gate lets it.
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> putBlob(String blobId, Uint8List bytes) async {
    await _wait(blobId);

    return super.putBlob(blobId, bytes);
  }

  /// Answer the blob once the gate lets it.
  @override
  Future<ResultWithStatus<OcptBlobStatus, Uint8List>> getBlob(String blobId) async {
    await _wait(blobId);

    return super.getBlob(blobId);
  }

  /// Wait for [gate] when [blobId] is gated.
  Future<void> _wait(String blobId) async {
    if (!gated.contains(blobId)) {
      return;
    }
    running++;
    peak = running > peak ? running : peak;
    await gate.future;
    running--;
  }
}

/// A relay that refuses the digests [refused] for their size.
class _SmallCapStorage extends BlobMemoryStorage {
  /// The digests refused.
  final Set<String> refused = {};

  /// Refuse the blob when it is one of [refused].
  @override
  Future<StatusWithExtraInfo<OcptBlobStatus>> putBlob(String blobId, Uint8List bytes) async {
    if (!refused.contains(blobId)) {
      return super.putBlob(blobId, bytes);
    }
    log.add('put:$blobId');

    return const StatusWithExtraInfo(status: OcptBlobStatus.payloadTooLarge);
  }
}

/// Run the tests of the documents and receipts [OcptAssetTransferService] moves.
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

  for (final kind in _documentKinds) {
    test('the author sends a ${kind.name} without being asked', () async {
      final document = _Document('d1', 'release', kind: kind);
      await document.addTo(sharer);
      final service = serviceOf(sharer)..start();

      await service.noteAssetAdded('d1');

      await eventually(() => storage.blobs.isNotEmpty);
      expect(storage.blobs.keys, [document.digest]);
    });

    test('a ${kind.name} is never fetched ahead, only when asked for', () async {
      final document = _Document('d1', 'release', kind: kind);
      await document.addTo(sharer);
      await document.addTo(device, withFile: false);
      await (serviceOf(sharer)..start()).catchUp();
      final service = serviceOf(device)..start();

      service.prefetch({'d1'});
      await service.catchUp();
      await Future<void>.delayed(const Duration(milliseconds: 400));

      expect(storage.getCount, 0);
      expect(device.has(document.path), isFalse);

      expect(await service.requestImage('d1'), OcptBlobStatus.ok);
      expect(device.has(document.path), isTrue);
    });
  }

  for (final kind in [
    OcptAssetKind.personPhoto,
    OcptAssetKind.locationPhoto,
    OcptAssetKind.elementPhoto,
  ]) {
    test('the thumbnail of a ${kind.name} is fetched ahead, its image is not', () async {
      final photo = TestPhoto('p1', 'face');
      await sharer.addPhoto(photo, kind: kind);
      await device.addPhoto(photo, kind: kind, withFiles: false);
      await (serviceOf(sharer)..start()).catchUp();
      final service = serviceOf(device)..start();

      await service.catchUp();

      expect(device.has(photo.thumbnailPath), isTrue);
      expect(device.has(photo.imagePath), isFalse);
    });
  }

  test('documents are sent one at a time, and hold back no thumbnail', () async {
    final gated = _GatedStorage();
    storage = gated;
    final documents = [for (var i = 0; i < 3; i++) _Document('d$i', 'file $i')];
    for (final document in documents) {
      await document.addTo(sharer);
      gated.gated.add(document.digest);
    }
    final photo = TestPhoto('p1', 'cuff');
    await sharer.addPhoto(photo);
    final service = serviceOf(sharer)..start();

    final adding = service.noteAssetsAdded(['d0', 'd1', 'd2', 'p1']);
    await eventually(() => gated.running == 1 && storage.blobs.length == 2);

    expect(gated.peak, 1);
    gated.gate.complete();
    await adding;
    await eventually(() => storage.blobs.length == 5);
    expect(gated.peak, 1);
  });

  test('a catch-up sends documents one at a time, after the pictures', () async {
    final gated = _GatedStorage();
    storage = gated;
    final documents = [for (var i = 0; i < 6; i++) _Document('d$i', 'file $i')];
    for (final document in documents) {
      await document.addTo(sharer);
      gated.gated.add(document.digest);
    }
    final photo = TestPhoto('p1', 'cuff');
    await sharer.addPhoto(photo);
    final service = serviceOf(sharer)..start();

    final catching = service.catchUp();
    await eventually(() => gated.running == 1 && storage.blobs.length == 2);
    gated.gate.complete();
    await catching;

    expect(storage.blobs, hasLength(8));
    expect(gated.peak, 1);
  });

  test('documents are fetched one at a time, and hold back no thumbnail', () async {
    final gated = _GatedStorage();
    storage = gated;
    final documents = [for (var i = 0; i < 5; i++) _Document('d$i', 'file $i')];
    for (final document in documents) {
      storage.blobs[document.digest] = document.bytes;
      await document.addTo(device, withFile: false);
      gated.gated.add(document.digest);
    }
    final service = serviceOf(device)..start();

    final asked = [for (final document in documents) service.requestImage(document.assetId)];
    await eventually(() => gated.running == 1);
    final photo = TestPhoto('p1', 'cuff');
    storage.blobs[photo.thumbnailDigest] = photo.thumbnail;
    await device.addPhoto(photo, withFiles: false);

    await eventually(() => device.has(photo.thumbnailPath));
    expect(gated.peak, 1);
    expect(service.downloadingImages, {for (final document in documents) document.digest});

    gated.gate.complete();
    expect(await Future.wait(asked), everyElement(OcptBlobStatus.ok));
    expect(gated.peak, 1);
  });

  test('a later group of pictures waits for no document of an earlier one', () async {
    final gated = _GatedStorage();
    storage = gated;
    final document = _Document('d1', 'release');
    await document.addTo(sharer);
    gated.gated.add(document.digest);
    final first = TestPhoto('p1', 'cuff');
    final second = TestPhoto('p2', 'collar');
    await sharer.addPhoto(first);
    await sharer.addPhoto(second);
    final service = serviceOf(sharer)..start();

    // The groups follow each other, as the copy of the referenced files chains them.
    var isSent = false;
    unawaited(
      service
          .noteAssetsAdded(['d1', 'p1'])
          .then((_) => service.noteAssetsAdded(['p2']))
          .then((_) => isSent = true),
    );

    await eventually(() => isSent);
    expect(storage.blobs, contains(second.thumbnailDigest));
    expect(storage.blobs, contains(second.imageDigest));
    expect(storage.blobs, isNot(contains(document.digest)));
    gated.gate.complete();
    await eventually(() => storage.blobs.containsKey(document.digest));
  });

  test('a download asked for goes before the documents still to be sent', () async {
    final gated = _GatedStorage();
    storage = gated;
    final sent = [for (var i = 0; i < 3; i++) _Document('d$i', 'file $i')];
    for (final document in sent) {
      await document.addTo(sharer);
    }
    gated.gated.add(sent.first.digest);
    final wanted = _Document('w1', 'permit');
    storage.blobs[wanted.digest] = wanted.bytes;
    await wanted.addTo(sharer, withFile: false);
    final service = serviceOf(sharer)..start();

    await service.noteAssetsAdded(['d0', 'd1', 'd2']);
    await eventually(() => gated.running == 1);
    final asked = service.requestImage('w1');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    gated.gate.complete();

    expect(await asked, OcptBlobStatus.ok);
    await eventually(() => storage.blobs.length == 4);
    expect(storage.log.where((line) => line.startsWith('put:') || line.startsWith('get:')), [
      'put:${sent[0].digest}',
      'get:${wanted.digest}',
      'put:${sent[1].digest}',
      'put:${sent[2].digest}',
    ]);
  });

  test('a file the relay finds too large is not sent again in the same session', () async {
    final small = _SmallCapStorage();
    storage = small;
    final document = _Document('d1', 'huge');
    final other = _Document('d2', 'small');
    await document.addTo(sharer);
    await other.addTo(sharer);
    small.refused.add(document.digest);
    final service = serviceOf(sharer)..start();

    await service.catchUp();
    await service.catchUp();
    await service.noteAssetAdded('d1');

    expect(storage.log.where((line) => line == 'put:${document.digest}'), hasLength(1));
    expect(storage.blobs.keys, [other.digest]);
  });

  /// Put a file where the folder of the asset [assetId] goes, so that nothing can be written.
  Future<void> block(TestDevice owner, String assetId) async {
    final file = File('${owner.directory.path}/assets/$assetId');
    await file.create(recursive: true);
  }

  test('a file that cannot be written here is told as such', () async {
    final document = _Document('d1', 'release');
    storage.blobs[document.digest] = document.bytes;
    await document.addTo(device, withFile: false);
    await block(device, 'd1');
    final service = serviceOf(device)..start();

    expect(await service.requestImage('d1'), OcptBlobStatus.notWritten);
    final records = await OcptAssetTransferOps.loadRecords(device.database);
    expect(records[document.digest]?.failure, OcptAssetTransferFailure.notWritten.name);
  });

  test('a document that cannot be written stops no picture from being asked again', () async {
    final document = _Document('d1', 'release');
    storage.blobs[document.digest] = document.bytes;
    await document.addTo(device, withFile: false);
    await block(device, 'd1');
    final service = serviceOf(device)..start();
    await service.requestImage('d1');

    final photo = TestPhoto('p1', 'cuff');
    await device.addPhoto(photo, withFiles: false);
    // Past the tries the thumbnail has on its own.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    storage.blobs[photo.thumbnailDigest] = photo.thumbnail;
    storage.pings.add(null);

    await eventually(() => device.has(photo.thumbnailPath));
  });

  test('a download ending after the transfers stopped leaves no file', () async {
    final gated = _GatedStorage();
    storage = gated;
    final document = _Document('d1', 'release');
    storage.blobs[document.digest] = document.bytes;
    gated.gated.add(document.digest);
    await document.addTo(device, withFile: false);
    final service = serviceOf(device)..start();

    final asked = service.requestImage('d1');
    await eventually(() => gated.running == 1);
    await service.stop();
    gated.gate.complete();
    await asked;

    expect(device.has(document.path), isFalse);
  });
}
