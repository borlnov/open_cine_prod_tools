// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_sync_device_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_asset_transfer_entry.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_presence_roster.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:path/path.dart' as p;

import 'on_set_photo_test_doubles.dart';

/// A sync manager whose files arrive when the test says so, and which does nothing else.
class ArrivalsSyncManager extends Fake implements OcptSyncManager {
  /// What the test announces as applied by the sync.
  // Closed by [registerArrivalsSyncManager], which the lint cannot follow.
  // ignore: close_sinks
  final applied = StreamController<OcptAppliedChanges>.broadcast();

  /// What the test announces as arrived on this device.
  // Closed as [applied] is.
  // ignore: close_sinks
  final arrivals = StreamController<Set<OcptAssetKind>>.broadcast();

  /// Get the changes the test feeds.
  @override
  Stream<OcptAppliedChanges> get appliedChanges => applied.stream;

  /// Get the arrivals the test feeds.
  @override
  Stream<Set<OcptAssetKind>> get assetArrivals => arrivals.stream;

  /// Get no sync status: no session runs.
  @override
  Null get syncStatus => null;

  /// Get a stream that never emits.
  @override
  Stream<OcptSyncStatus?> get syncStatusChanges => const Stream.empty();

  /// Get no presence roster: nobody else is there.
  @override
  Null get presenceRoster => null;

  /// Get a stream that never emits.
  @override
  Stream<OcptPresenceRoster?> get presenceRosterChanges => const Stream.empty();

  /// Get no local edits.
  @override
  Stream<void> get localEdits => const Stream.empty();

  /// Get the service reading the names of the devices, the real one.
  @override
  OcptSyncDeviceService get deviceService => const OcptSyncDeviceService(logger: SilentLogger());

  /// Get a stream that never emits.
  @override
  Stream<void> get assetTransferChanges => const Stream.empty();

  /// Ignore the mode: nobody is there to be told.
  @override
  void updatePresenceMode(OcptWorkspaceMode mode) {}

  /// Describe no transfer: nothing is moving.
  @override
  Future<OcptAssetTransferOverview> describeAssetTransfers({
    required OcptProjectDatabase database,
    required String projectFilePath,
  }) async => OcptAssetTransferOverview.none;

  /// Ignore it: nothing is fetched.
  @override
  void prefetchAssets(Set<String> assetIds) {}

  /// Stop nothing: no session runs.
  @override
  Future<void> stopSyncSession() async {}

  /// Ignore it: there is nothing to tell.
  @override
  void announceLocalEdit() {}

  /// Ignore them: there is nothing to tell.
  @override
  void announceLocalChanges(OcptAppliedChanges changes) {}

  /// Ignore it: nothing is sent.
  @override
  Future<void> announceAssetAdded(String assetId) async {}
}

/// Register an [ArrivalsSyncManager] for the duration of the running test.
ArrivalsSyncManager registerArrivalsSyncManager() {
  final manager = ArrivalsSyncManager();
  final managers = OcptGlobalManager.instance.managers..registerSingleton<OcptSyncManager>(manager);
  addTearDown(() async {
    await managers.unregister<OcptSyncManager>();
    // Not awaited: a test's fake clock never completes a future of the outer zone.
    unawaited(manager.applied.close());
    unawaited(manager.arrivals.close());
  });

  return manager;
}

/// Build the files of an image the app owns, told apart by [size].
OcptEncodedImage testOwnedImage({int size = 32}) {
  final image = testPngBytes(width: size, height: size);
  final thumbnail = testPngBytes(width: 8, height: size % 8 + 8);

  return OcptEncodedImage(
    imageBytes: image,
    thumbnailBytes: thumbnail,
    contentDigest: sha256.convert(image).toString(),
    thumbnailDigest: sha256.convert(thumbnail).toString(),
  );
}

/// Take the owned files of the project in [folder] away, as on a device which has only received
/// its rows.
void hideOwnedFiles(Directory folder) =>
    Directory(p.join(folder.path, 'assets')).renameSync(p.join(folder.path, 'away'));

/// Put back the files [hideOwnedFiles] took away, as their download does.
void restoreOwnedFiles(Directory folder) =>
    Directory(p.join(folder.path, 'away')).renameSync(p.join(folder.path, 'assets'));
