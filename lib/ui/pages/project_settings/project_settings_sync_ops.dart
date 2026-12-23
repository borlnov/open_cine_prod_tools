// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';

/// Keep the sync session of a project in step with what the project settings page does to it.
///
/// Stateless: the managers and the project are handed in.
abstract final class OcptProjectSettingsSyncOps {
  /// Restart the sync session the move stopped, now against the moved project's own (freshly
  /// opened) database, mirroring `OcptWorkspaceBloc._startSyncSessionIfPaired` step for step:
  /// the very same `sync_pairings` row is read and the session started the very same way, since the
  /// move touched nothing about the pairing itself, only which file and connection it lives on.
  ///
  /// A project counts as paired only when both halves of its pairing are still there; any failure
  /// along the way is logged through [logger] rather than left to escape as an unhandled error.
  /// Nothing is done when a manager or the project is missing.
  static Future<void> restartIfPaired({
    required OcptSyncManager? syncManager,
    required OcptPropertiesManager? propertiesManager,
    required OcptOpenProjectModel? project,
    required LogsHelper logger,
  }) async {
    if (syncManager == null || propertiesManager == null || project == null) {
      return;
    }

    try {
      final database = project.fileDatabase;
      final row = await database.select(database.ocptSyncPairingsTable).getSingleOrNull();
      if (row != null) {
        final pairing = await syncManager.pairingService.loadPairing(
          database: database,
          projectId: row.projectId,
        );

        if (pairing != null) {
          final deviceId = await propertiesManager.loadOrCreateDeviceId();
          await syncManager.startSyncSession(
            projectId: row.projectId,
            database: database,
            deviceId: deviceId,
            relayId: OcptSyncManager.relayIdFor(pairing),
            storage: syncManager.openRelayRemoteStorage(pairing, row.projectId),
            projectFilePath: project.path,
          );
        }
      }
    } catch (error, stackTrace) {
      logger.w(
        "Could not restart the sync session after moving the project: ${error.runtimeType}",
        null,
        stackTrace,
      );
    }
  }
}
