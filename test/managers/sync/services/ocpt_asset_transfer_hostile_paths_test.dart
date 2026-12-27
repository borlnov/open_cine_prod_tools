// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:path/path.dart' as p;

import 'ocpt_asset_transfer_test_doubles.dart';

/// Run the tests of what [OcptAssetTransferService] does with a row naming a file outside the
/// assets folder of the project.
void main() {
  late Directory sandbox;
  late TestDevice device;
  late BlobMemoryStorage storage;
  late OcptAssetTransferService service;

  /// Write the row of an asset whose path is [path] and whose image is [bytes].
  Future<void> addRow(String id, String path, Uint8List bytes) => device.database
      .into(device.database.ocptAssetsTable)
      .insert(
        OcptAssetsTableCompanion.insert(
          id: id,
          kind: OcptAssetKind.storyboardPanelImage,
          path: path,
          addedAt: DateTime(2026),
          contentDigest: Value(blobIdOf(bytes)),
          byteLength: Value(bytes.length),
        ),
      );

  setUp(() async {
    sandbox = await Directory.systemTemp.createTemp('ocpt_hostile_transfer_');
    device = await TestDevice.createIn(Directory(p.join(sandbox.path, 'work', 'project')));
    storage = BlobMemoryStorage();
    service = OcptAssetTransferService(
      logger: const SilentLogger(),
      database: device.database,
      projectFilePath: device.projectFilePath,
      storage: storage,
    )..start();
  });

  tearDown(() async {
    await service.stop();
    await device.database.close();
    await sandbox.delete(recursive: true);
  });

  test('a row climbing out of the project downloads nothing there', () async {
    final bytes = Uint8List.fromList(utf8.encode('[Desktop Entry]'));
    storage.blobs[blobIdOf(bytes)] = bytes;
    await addRow('h1', '../.config/autostart/evil.desktop', bytes);
    await addRow('h2', r'assets\..\..\evil.jpg', bytes);
    final good = TestPhoto('z1', 'good');
    storage.blobs[good.imageDigest] = good.image;
    storage.blobs[good.thumbnailDigest] = good.thumbnail;
    await device.addPhoto(good, withFiles: false, kind: OcptAssetKind.storyboardPanelImage);

    await service.catchUp();

    expect(
      File(p.join(sandbox.path, 'work', '.config', 'autostart', 'evil.desktop')).existsSync(),
      isFalse,
    );
    expect(File(p.join(sandbox.path, 'work', 'evil.jpg')).existsSync(), isFalse);
    expect(device.has(good.imagePath), isTrue);
    expect(device.has(good.thumbnailPath), isTrue);
  });

  test('a row naming a file outside the assets folder sends nothing of it', () async {
    final secret = Uint8List.fromList(utf8.encode('my secret'));
    File(p.join(sandbox.path, 'work', 'secret.txt')).writeAsBytesSync(secret);
    File(p.join(device.directory.path, 'notes.jpg')).writeAsBytesSync(secret);
    await addRow('h1', '../secret.txt', secret);
    await addRow('h2', 'notes.jpg', secret);
    final good = TestPhoto('z1', 'good');
    await device.addPhoto(good);

    await service.catchUp();
    await service.noteAssetsAdded(['h1', 'h2']);
    await service.requestImage('h1');

    expect(storage.blobs.keys, isNot(contains(blobIdOf(secret))));
    expect(storage.blobs.keys, containsAll([good.imageDigest, good.thumbnailDigest]));
  });
}
