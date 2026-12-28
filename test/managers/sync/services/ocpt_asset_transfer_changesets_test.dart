// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';
import 'dart:typed_data';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_storyboard_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_asset_transfer_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// Run the test of the files of a picture reaching a device through real changesets.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  test('the files of a panel added elsewhere arrive after its row, a ping following', () async {
    final tempDir = await Directory.systemTemp.createTemp('ocpt_asset_changesets_');
    addTearDown(() => tempDir.delete(recursive: true));
    final relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
    final storage = BlobMemoryStorage();

    final a = await OcptSyncReplica.first('device-a');
    addTearDown(a.close);
    await a.database
        .into(a.database.ocptShotsTable)
        .insert(
          OcptShotsTableCompanion.insert(
            id: 'shot-1',
            screenplayId: ocptSyncReplicaScreenplayId,
            position: 0,
            sortKey: const Value('a'),
          ),
        );
    await a.sync(relay);
    final bDirectory = Directory('${tempDir.path}/b')..createSync();
    final b = await a.copyTo('device-b', File('${bDirectory.path}/movie.ocpt'));
    addTearDown(b.close);
    await b.sync(relay);

    final service = OcptAssetTransferService(
      logger: const SilentLogger(),
      database: b.database,
      projectFilePath: '${bDirectory.path}/movie.ocpt',
      storage: storage,
    )..start();
    addTearDown(service.stop);

    final image = Uint8List.fromList([1, 2, 3, 4]);
    final thumbnail = Uint8List.fromList([5, 6]);
    final encoded = OcptEncodedImage(
      imageBytes: image,
      thumbnailBytes: thumbnail,
      contentDigest: sha256.convert(image).toString(),
      thumbnailDigest: sha256.convert(thumbnail).toString(),
    );
    storage.blobs[encoded.contentDigest] = image;
    storage.blobs[encoded.thumbnailDigest] = thumbnail;
    final aDirectory = Directory('${tempDir.path}/a')..createSync();
    final added =
        await OcptStoryboardService(
              logger: const SilentLogger(),
              assetsService: OcptAssetsService(
                logger: const SilentLogger(),
                deviceId: () async => a.deviceId,
              ),
              deviceId: () async => a.deviceId,
              joinedProjects: _noneJoined,
            )
            .addPanelWithImage(
              database: a.database,
              shotId: 'shot-1',
              projectFilePath: '${aDirectory.path}/movie.ocpt',
              image: encoded,
              label: 'frame',
            )
            .valueOrFail;

    await a.sync(relay);
    await b.sync(relay);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    storage.pings.add(null);

    final row = await (b.database.select(
      b.database.ocptAssetsTable,
    )..where((table) => table.id.equals(added.assetId))).getSingle();
    await eventually(() => File('${bDirectory.path}/${row.path}').existsSync());
  });
}
