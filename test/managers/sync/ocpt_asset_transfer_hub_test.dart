// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_asset_transfer_hub.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_sync_session.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';

import 'services/ocpt_asset_transfer_test_doubles.dart';

/// A session whose status a test drives.
class _FakeSession implements OcptSyncSession {
  /// The statuses told.
  final StreamController<OcptSyncStatus> statuses = StreamController.broadcast(sync: true);

  /// The status now.
  OcptSyncStatus current = const OcptSyncStatusInSync();

  /// Get [current].
  @override
  OcptSyncStatus get status => current;

  /// Emit what [tell] is given.
  @override
  Stream<OcptSyncStatus> get statusStream => statuses.stream;

  /// Push nothing.
  @override
  Future<void> pushLocalEditsNow() async {}

  /// Make [status] the current one and tell it.
  void tell(OcptSyncStatus status) {
    current = status;
    statuses.add(status);
  }

  /// The hub asks nothing else of a session.
  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Run the tests of what [OcptAssetTransferHub] holds back while a device may be behind.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late TestDevice device;
  late BlobMemoryStorage storage;
  late _FakeSession session;
  late OcptAssetTransferHub hub;
  final photo = TestPhoto('asset-1', 'ada');

  setUp(() async {
    device = await TestDevice.create();
    storage = BlobMemoryStorage();
    session = _FakeSession();
    hub = OcptAssetTransferHub(logger: buildOcptLogsHelper('test'));
    await device.addPhoto(photo, personId: 'ada', kind: OcptAssetKind.personPhoto);
    await hub.start(
      session: session,
      database: device.database,
      projectFilePath: device.projectFilePath,
      storage: storage,
      deviceId: 'device-1',
    );
    await eventually(() => storage.blobs.length == 2);
  });

  tearDown(() async {
    await hub.dispose();
    await session.statuses.close();
    await device.close();
  });

  /// Erase the person, and expect the relay to keep the files until the status is in sync again.
  Future<void> expectKeptUntilInSync() async {
    await device.erase('ada', assetIds: ['asset-1']);
    await eventually(() => !device.has(photo.imagePath));
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(storage.blobs, hasLength(2));

    session.tell(const OcptSyncStatusInSync());
    await eventually(() => storage.blobs.isEmpty);
  }

  test('nothing is deleted on the relay after the session went offline', () async {
    session.tell(const OcptSyncStatusOffline());

    await expectKeptUntilInSync();
  });

  test('nothing is deleted on the relay after a return to the foreground', () async {
    hub.rearm();

    await expectKeptUntilInSync();
  });
}
