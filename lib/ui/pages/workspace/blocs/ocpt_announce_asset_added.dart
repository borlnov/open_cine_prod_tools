// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';

/// Send the files of the owned asset [assetId], whose row was just written, to the other devices,
/// without waiting for them to go.
///
/// The sync manager is [syncManager], else the one the global manager registered, else none, which
/// is the case of a test that registers no manager: nothing is sent then.
void ocptAnnounceAssetAdded(String assetId, {OcptSyncManager? syncManager}) {
  var manager = syncManager;
  final managers = AbsGlobalManager.instance?.managers;
  if (manager == null && managers != null && managers.isRegistered<OcptSyncManager>()) {
    manager = managers.get<OcptSyncManager>();
  }

  if (manager != null) {
    unawaited(manager.announceAssetAdded(assetId));
  }
}
