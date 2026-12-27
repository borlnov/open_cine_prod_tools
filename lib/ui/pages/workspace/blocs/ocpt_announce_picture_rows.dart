// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';

/// Tell the open modes that pictures were written, and with them rows of the SQL tables
/// [ownerTableNames], so that they read again what they show: what a write asks for once the mode
/// that started it was left, and another may have read the project before the write landed.
///
/// The sync manager is [syncManager], else the one the global manager registered, else none, which
/// is the case of a test that registers no manager: nothing is told then.
void ocptAnnouncePictureRows(Set<String> ownerTableNames, {OcptSyncManager? syncManager}) {
  var manager = syncManager;
  final managers = AbsGlobalManager.instance?.managers;
  if (manager == null && managers != null && managers.isRegistered<OcptSyncManager>()) {
    manager = managers.get<OcptSyncManager>();
  }

  manager?.announceLocalChanges(
    OcptAppliedChanges(tableNames: {'assets', ...ownerTableNames}, screenplayIds: const {}),
  );
}
