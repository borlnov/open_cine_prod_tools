// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_reader.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_asset_transfer_entry.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_transfer_state.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_event.dart';

import '../../../../../managers/sync/services/ocpt_asset_transfer_test_doubles.dart';
import 'on_set_scenarios_test_doubles.dart';

/// A sync manager whose files are moved by a real transfer service.
class _TransferringSyncManager extends Fake implements OcptSyncManager {
  /// What moves the files.
  final OcptAssetTransferService service;

  /// Get the announcements of the service.
  @override
  Stream<void> get assetTransferChanges => service.changes;

  /// Class constructor
  _TransferringSyncManager(this.service);

  /// Ask the service for the image.
  @override
  Future<OcptBlobStatus> requestAssetImage(String assetId) => service.requestImage(assetId);

  /// Name the files to the service.
  @override
  void prefetchAssets(Set<String> assetIds) => service.prefetch(assetIds);

  /// Describe the files as the service has them.
  @override
  Future<OcptAssetTransferOverview> describeAssetTransfers({
    required OcptProjectDatabase database,
    required String projectFilePath,
  }) => const OcptAssetTransferReader(logger: SilentLogger()).describe(
    database: database,
    projectFilePath: projectFilePath,
    isShared: true,
    isRelaySupported: service.isRelaySupported,
    downloadingImages: service.downloadingImages,
    ownDeviceId: 'device-1',
  );
}

/// Run the test of the on-set photos bloc over a real transfer of files.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  test('a photo the relay lacks is asked for a bounded number of times', () async {
    final shotIds = await harness.seedShots(1);
    final dayId = await harness.seedDayWithShots(DateTime.now(), shotIds);
    await harness.designate(dayId, shotIds.single);
    final shot = await harness.readShot(shotIds.single);
    final photo = TestPhoto('a1', 'cuff');
    await harness.projectsManager.assetsService.insertAsset(
      database: harness.database,
      kind: OcptAssetKind.onSetPhoto,
      id: photo.assetId,
      path: ocptOwnedImageRelativePath(assetId: 'a1', contentDigest: photo.imageDigest),
      sceneId: (await (harness.database.select(
        harness.database.ocptShotsTable,
      )..where((table) => table.id.equals(shot.id))).getSingle()).sceneId,
      contentDigest: photo.imageDigest,
      thumbnailDigest: photo.thumbnailDigest,
      byteLength: photo.image.length,
      stamps: null,
    );
    final storage = BlobMemoryStorage();
    final service = OcptAssetTransferService(
      logger: const SilentLogger(),
      database: harness.database,
      projectFilePath: harness.projectsManager.currentProject!.path,
      storage: storage,
      retryDelays: const [Duration(milliseconds: 40), Duration(milliseconds: 80)],
    )..start();
    addTearDown(service.stop);

    final modeBloc = OcptOnSetBloc(
      projectsManager: harness.projectsManager,
      propertiesManager: harness.propertiesManager,
      routerManager: harness.routerManager,
    );
    addTearDown(modeBloc.close);
    final photosBloc = OcptOnSetPhotosBloc(
      modeBloc: modeBloc,
      projectsManager: harness.projectsManager,
      syncManager: _TransferringSyncManager(service),
      isMobile: true,
    );
    addTearDown(photosBloc.close);

    final imageAsked = 'get:${photo.imageDigest}';
    await eventually(() => storage.log.contains(imageAsked));
    await Future<void>.delayed(const Duration(seconds: 2));

    // The first try and the two that follow it, for each of the two files.
    expect(storage.getCount, 6);
    expect(photosBloc.state.transfers.entries, contains(photo.assetId));
  });

  test('the viewer keeps why the image asked for did not come', () async {
    final shotIds = await harness.seedShots(1);
    final dayId = await harness.seedDayWithShots(DateTime.now(), shotIds);
    await harness.designate(dayId, shotIds.single);
    final shot = await harness.readShot(shotIds.single);
    final photo = TestPhoto('a1', 'cuff');
    final path = ocptOwnedImageRelativePath(assetId: 'a1', contentDigest: photo.imageDigest);
    final projectPath = harness.projectsManager.currentProject!.path;
    await harness.projectsManager.assetsService.insertAsset(
      database: harness.database,
      kind: OcptAssetKind.onSetPhoto,
      id: photo.assetId,
      path: path,
      sceneId: (await (harness.database.select(
        harness.database.ocptShotsTable,
      )..where((table) => table.id.equals(shot.id))).getSingle()).sceneId,
      contentDigest: photo.imageDigest,
      thumbnailDigest: photo.thumbnailDigest,
      byteLength: photo.image.length,
      stamps: null,
    );
    final thumbnail = File(ocptAssetLocalPathOf(projectPath, ocptOwnedImageThumbnailPathOf(path)));
    await thumbnail.parent.create(recursive: true);
    await thumbnail.writeAsBytes(photo.thumbnail);
    final service = OcptAssetTransferService(
      logger: const SilentLogger(),
      database: harness.database,
      projectFilePath: projectPath,
      storage: BlobMemoryStorage()..isOffline = true,
      retryDelays: const [],
    )..start();
    addTearDown(service.stop);
    final modeBloc = OcptOnSetBloc(
      projectsManager: harness.projectsManager,
      propertiesManager: harness.propertiesManager,
      routerManager: harness.routerManager,
    );
    addTearDown(modeBloc.close);
    final photosBloc = OcptOnSetPhotosBloc(
      modeBloc: modeBloc,
      projectsManager: harness.projectsManager,
      syncManager: _TransferringSyncManager(service),
      isMobile: true,
    );
    addTearDown(photosBloc.close);
    await eventually(
      () =>
          modeBloc.state.photos.isNotEmpty &&
          photosBloc.state.transfers.entryOf('a1').state == OcptAssetTransferState.thumbnailOnly,
    );

    photosBloc.add(const OcptOnSetPhotoViewerOpenedEvent(photoId: 'a1'));

    await eventually(() => photosBloc.state.viewedFailure == OcptBlobStatus.unreachable);
  });
}
