// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_reader.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_asset_transfer_entry.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_transfer_failure.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_transfer_state.dart';

import 'ocpt_asset_transfer_test_doubles.dart';

/// Run the tests of [OcptAssetTransferReader]: the state each photo is shown in.
void main() {
  late TestDevice device;
  const reader = OcptAssetTransferReader(logger: SilentLogger());

  setUp(() async => device = await TestDevice.create());
  tearDown(() => device.close());

  Future<OcptAssetTransferOverview> describe({
    bool isShared = true,
    bool isRelaySupported = true,
    Set<String> downloading = const {},
  }) => reader.describe(
    database: device.database,
    projectFilePath: device.projectFilePath,
    isShared: isShared,
    isRelaySupported: isRelaySupported,
    downloadingImages: downloading,
    ownDeviceId: 'me',
  );

  Future<void> onRelay(String digest) =>
      OcptAssetTransferOps.recordOnRelay(device.database, digest, DateTime(2026));

  test('both files and the image on the relay: on the device', () async {
    final photo = TestPhoto('a1', 'cuff');
    await device.addPhoto(photo);
    await onRelay(photo.imageDigest);

    expect((await describe()).entryOf('a1').state, OcptAssetTransferState.onDevice);
  });

  test('says nothing of the storyboard images and floor plan underlays', () async {
    await device.addPhoto(TestPhoto('a1', 'cuff'));
    await device.addPhoto(TestPhoto('a2', 'board'), kind: OcptAssetKind.storyboardPanelImage);
    await device.addPhoto(
      TestPhoto('a3', 'plan'),
      withFiles: false,
      kind: OcptAssetKind.floorPlanUnderlay,
    );

    expect((await describe()).entries.keys, ['a1']);
  });

  test('both files and the image not on the relay yet: waiting to upload', () async {
    final photo = TestPhoto('a1', 'cuff');
    await device.addPhoto(photo);

    expect((await describe()).entryOf('a1').state, OcptAssetTransferState.waitingToUpload);
  });

  test('the thumbnail alone: thumbnail only, and downloading when it is', () async {
    final photo = TestPhoto('a1', 'cuff');
    await device.addPhoto(photo, withFiles: false);
    await device.writeFile(photo.thumbnailPath, photo.thumbnail);

    final idle = (await describe()).entryOf('a1');
    final downloading = (await describe(downloading: {photo.imageDigest})).entryOf('a1');

    expect(idle.state, OcptAssetTransferState.thumbnailOnly);
    expect(idle.isImageDownloading, isFalse);
    expect(downloading.isImageDownloading, isTrue);
  });

  test('no thumbnail: on its way, then not on the relay once asked often enough', () async {
    final photo = TestPhoto('a1', 'cuff');
    await device.addPhoto(photo, withFiles: false);
    expect((await describe()).entryOf('a1').state, OcptAssetTransferState.thumbnailPending);

    for (var i = 0; i < OcptAssetTransferReader.attemptsBeforeNotOnRelay - 1; i++) {
      await OcptAssetTransferOps.recordFailure(
        device.database,
        photo.thumbnailDigest,
        OcptAssetTransferFailure.unknownBlob,
        DateTime(2026),
      );
    }
    expect((await describe()).entryOf('a1').state, OcptAssetTransferState.thumbnailPending);

    await OcptAssetTransferOps.recordFailure(
      device.database,
      photo.thumbnailDigest,
      OcptAssetTransferFailure.unknownBlob,
      DateTime(2026),
    );
    expect((await describe()).entryOf('a1').state, OcptAssetTransferState.notOnRelay);
  });

  test('the thumbnail alone and an image the relay lacks says so', () async {
    final photo = TestPhoto('a1', 'cuff');
    await device.addPhoto(photo, withFiles: false);
    await device.writeFile(photo.thumbnailPath, photo.thumbnail);
    for (var i = 0; i < OcptAssetTransferReader.attemptsBeforeNotOnRelay; i++) {
      await OcptAssetTransferOps.recordFailure(
        device.database,
        photo.imageDigest,
        OcptAssetTransferFailure.unknownBlob,
        DateTime(2026),
      );
    }

    final entry = (await describe()).entryOf('a1');

    expect(entry.state, OcptAssetTransferState.thumbnailOnly);
    expect(entry.isImageNotOnRelay, isTrue);
  });

  test('a project that is not shared shows the files as they are', () async {
    final photo = TestPhoto('a1', 'cuff');
    await device.addPhoto(photo, withFiles: false);

    final overview = await describe(isShared: false);

    expect(overview.entryOf('a1').state, OcptAssetTransferState.notShared);
    expect(overview.isRelayWithoutBlobs, isFalse);
  });

  test('an older relay shows the files as they are and says so once', () async {
    final photo = TestPhoto('a1', 'cuff');
    await device.addPhoto(photo);

    final overview = await describe(isRelaySupported: false);

    expect(overview.entryOf('a1').state, OcptAssetTransferState.notShared);
    expect(overview.isRelayWithoutBlobs, isTrue);
  });

  test('names the device that added the photo when it is another one with a name', () async {
    final photo = TestPhoto('a1', 'cuff');
    await device.addPhoto(photo, withFiles: false);
    await device.database
        .into(device.database.ocptRowFieldVersionsTable)
        .insert(
          OcptRowFieldVersionsTableCompanion.insert(
            targetTableName: 'assets',
            rowId: 'a1',
            columnName: 'path',
            version: 1,
            deviceId: 'julie-device',
          ),
        );
    await device.database
        .into(device.database.ocptSyncDevicesTable)
        .insert(
          OcptSyncDevicesTableCompanion.insert(
            deviceId: 'julie-device',
            displayName: const Value('Julie'),
          ),
        );

    expect((await describe()).entryOf('a1').deviceName, 'Julie');
    final own = await reader.describe(
      database: device.database,
      projectFilePath: device.projectFilePath,
      isShared: true,
      isRelaySupported: true,
      downloadingImages: const {},
      ownDeviceId: 'julie-device',
    );
    expect(own.entryOf('a1').deviceName, isNull);
  });
}
