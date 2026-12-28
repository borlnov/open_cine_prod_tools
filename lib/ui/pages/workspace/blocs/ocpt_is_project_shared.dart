// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';

/// Tell whether [project] is shared, so that what is erased in it is erased on other devices too.
///
/// The sync manager is [syncManager], else the one the global manager registered, else none: the
/// project is then not shared.
Future<bool> ocptIsProjectShared(
  OcptOpenProjectModel? project, {
  OcptSyncManager? syncManager,
}) async {
  var manager = syncManager;
  final managers = AbsGlobalManager.instance?.managers;
  if (manager == null && managers != null && managers.isRegistered<OcptSyncManager>()) {
    manager = managers.get<OcptSyncManager>();
  }

  return manager != null &&
      project != null &&
      await manager.loadPairedProjectId(project.fileDatabase) != null;
}
