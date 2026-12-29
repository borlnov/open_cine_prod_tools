// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_secrets_unavailable_exception.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_file_probe_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_join_attempt.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_pairing_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_snapshot_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_flow_status.dart';
import 'package:path/path.dart' as p;

/// Join a project shared through a relay: materialise the snapshot a relay holds, or pair a project
/// already on this device, and keep the relay pairing of the outcome.
///
/// `OcptSyncManager` exposes these as `joinFromRelay` and `pairExistingProject`, whose doc comments
/// hold the reasoning; this class holds the work and borrows the manager's own logger.
abstract final class OcptSyncJoinOps {
  /// Fetch [storage]'s latest snapshot and materialise it as a new project under
  /// [parentDirectoryPath], pairing it with the relay [relayBaseUri] before handing back the
  /// `.ocpt` path it landed at, or the path of the same project already on this device.
  ///
  /// The place the project is about to land at is marked as joined in [propertiesManager], under
  /// the invite's [projectId], before anything is written there (ADR 0046); the screenplays it
  /// holds are added once unpacked. Every way out but success removes what was unpacked and the
  /// marks written here. A project already here is not marked: it is this device's.
  /// The addresses the snapshot says this device wrote are forgotten first
  /// ([_forgetClaimedAddresses]), with the device id asked only when it holds one.
  static Future<ResultWithStatus<OcptSyncFlowStatus, String>> joinFromRelay({
    required OcptRemoteStorage storage,
    required OcptSnapshotService snapshotService,
    required String parentDirectoryPath,
    required OcptPairingService pairingService,
    required Uri relayBaseUri,
    required String token,
    required String projectId,
    required OcptPropertiesManager propertiesManager,
    required LogsHelper logger,
  }) async {
    if (!pairingService.secretsManager.isAvailable) {
      // Downloading a whole project to find out it cannot be paired would be a waste.
      return const ResultWithStatus(status: OcptSyncFlowStatus.secureStorageUnavailable);
    }

    final fetch = await storage.fetchLatestSnapshot();
    if (!fetch.status.isSuccess) {
      return ResultWithStatus(status: flowStatusOf(fetch.status), extraInfo: fetch.extraInfo);
    }
    final fetched = fetch.value;
    if (fetched == null) {
      // Ask whoever shared the project to open it once so a first snapshot can be published.
      return const ResultWithStatus(status: OcptSyncFlowStatus.emptyRelay);
    }
    final (descriptor, bytes) = fetched;

    final attempt = OcptSyncJoinAttempt(propertiesManager: propertiesManager, logger: logger);
    var status = OcptSyncFlowStatus.snapshotFailed;
    String? resultPath;
    OcptProjectDatabase? database;
    try {
      final applied = await snapshotService.applySnapshot(
        bytes: bytes,
        parentDirectoryPath: parentDirectoryPath,
        descriptor: descriptor,
        numberIfTaken: true,
        writtenPaths: attempt.writtenPaths,
        onDestination: (path) => attempt.claim(path: path, projectId: projectId),
      );
      final projectFilePath = applied.value;
      if (attempt.isNotRecorded) {
        status = OcptSyncFlowStatus.joinNotRecorded;
      } else if (applied.status.isSuccess && projectFilePath != null) {
        database = OcptProjectDatabase(File(projectFilePath));
        final snapshottedId = await readSnapshottedProjectId(database);
        final takenProjectFilePath = applied.extraInfo;
        if (snapshottedId != projectId) {
          // The relay is asked for the project of the invite, and a snapshot is only ever
          // published under the id its own pairing holds.
          logger.e("A joined snapshot carries no relay pairing of the project invited");
        } else if (takenProjectFilePath is String &&
            OcptSyncFileProbeOps.readPairing(takenProjectFilePath, logger)?.projectId ==
                projectId) {
          // The same project is already here, and two copies of one project must not live on one
          // device: the copy just unpacked is dropped.
          logger.i("A joined project was already on this device: $projectId");
          status = OcptSyncFlowStatus.alreadyHere;
          resultPath = takenProjectFilePath;
        } else if (!await attempt.mark(
          path: projectFilePath,
          projectId: projectId,
          screenplayIds: [
            for (final row in await database.select(database.ocptScreenplaysTable).get()) row.id,
          ],
        )) {
          status = OcptSyncFlowStatus.joinNotRecorded;
        } else {
          await _forgetClaimedAddresses(
            database,
            projectFilePath,
            propertiesManager.loadOrCreateDeviceId,
          );
          await pairingService.savePairing(
            database: database,
            projectId: projectId,
            relayBaseUri: relayBaseUri,
            token: token,
          );
          status = OcptSyncFlowStatus.ok;
          resultPath = projectFilePath;
          logger.i("A project was joined from a relay: $projectId");
        }
      }
    } on OcptSecretsUnavailableException {
      status = OcptSyncFlowStatus.secureStorageUnavailable;
    } catch (error, stackTrace) {
      logger.e("A project couldn't be joined: ${error.runtimeType}", null, stackTrace);
      status = OcptSyncFlowStatus.snapshotFailed;
    } finally {
      await database?.close();
    }

    if (status != OcptSyncFlowStatus.ok) {
      await attempt.undo();
    }

    return ResultWithStatus(status: status, value: resultPath);
  }

  /// Add to the marks of the joined project of id [projectId] the screenplays [database] holds
  /// now, as its share is about to stop: they are what tells it from then on, and an action of a
  /// received schema may have changed them since they were recorded.
  static Future<void> rememberScreenplays(
    OcptProjectDatabase database,
    String projectId,
    OcptPropertiesManager propertiesManager,
    LogsHelper logger,
  ) async {
    final isRecorded = await propertiesManager.rememberJoinedScreenplays(
      projectId: projectId,
      screenplayIds: [
        for (final row in await database.select(database.ocptScreenplaysTable).get()) row.id,
      ],
    );
    if (!isRecorded) {
      logger.w("The screenplays of a joined project couldn't be recorded");
    }
  }

  /// Pair the project already on this device at [projectFilePath] with the relay [relayBaseUri],
  /// saving [token] for it exactly as [joinFromRelay] does for a project it just materialised.
  static Future<StatusWithExtraInfo<OcptSyncFlowStatus>> pairExistingProject({
    required String projectFilePath,
    required OcptPairingService pairingService,
    required Uri relayBaseUri,
    required String token,
  }) async {
    final database = OcptProjectDatabase(File(projectFilePath));
    var status = OcptSyncFlowStatus.ok;
    try {
      final projectId = await readSnapshottedProjectId(database);
      if (projectId == null) {
        status = OcptSyncFlowStatus.snapshotFailed;
      } else {
        await pairingService.savePairing(
          database: database,
          projectId: projectId,
          relayBaseUri: relayBaseUri,
          token: token,
        );
      }
    } on OcptSecretsUnavailableException {
      status = OcptSyncFlowStatus.secureStorageUnavailable;
    } finally {
      await database.close();
    }

    return StatusWithExtraInfo(status: status);
  }

  /// Get the [OcptSyncFlowStatus] a failed [OcptRemoteStorageStatus] stands for.
  static OcptSyncFlowStatus flowStatusOf(OcptRemoteStorageStatus status) => switch (status) {
    OcptRemoteStorageStatus.ok => OcptSyncFlowStatus.ok,
    OcptRemoteStorageStatus.rejected ||
    OcptRemoteStorageStatus.outdated ||
    OcptRemoteStorageStatus.unsupported => OcptSyncFlowStatus.rejected,
    OcptRemoteStorageStatus.unreachable => OcptSyncFlowStatus.unreachable,
  };

  /// Get the relay-side project id a freshly materialised snapshot already carries in its own
  /// `sync_pairings` row.
  ///
  /// Read directly off the table rather than through [OcptPairingService.loadPairing]: that method
  /// also requires the project's token to already sit in secure storage, which a joiner's fresh
  /// install never has yet — the whole reason a join is the one saving that pairing, not reading an
  /// existing one.
  ///
  /// Returns null when the snapshot carries no such row: it cannot be identified on the relay it
  /// was fetched from, and a snapshot from the network is not trusted to have one.
  static Future<String?> readSnapshottedProjectId(OcptProjectDatabase database) async {
    final row = await database.select(database.ocptSyncPairingsTable).getSingleOrNull();
    return row?.projectId;
  }

  /// Empty, in [database], the freshly joined project whose file is [projectFilePath], every
  /// `assets.path` that is an address outside the folder of its own asset and that no stamp
  /// attributes to another device than this one (ADR 0046). Unpacking a snapshot points the files
  /// it carries inside that folder; any other address the snapshot says is ours, or gives no
  /// author, is one this device never wrote.
  static Future<void> _forgetClaimedAddresses(
    OcptProjectDatabase database,
    String projectFilePath,
    Future<String> Function() loadDeviceId,
  ) async {
    final folder = p.dirname(projectFilePath);
    final assets = database.ocptAssetsTable;
    final addresses = [
      for (final row in await database.select(assets).get())
        if (ocptIsReferencedAssetPath(row.path) && !_isInAssetFolder(folder, row)) row.id,
    ];
    if (addresses.isEmpty) {
      return;
    }

    final deviceId = await loadDeviceId();
    final stamps =
        await (database.select(database.ocptRowFieldVersionsTable)..where(
              (table) =>
                  table.targetTableName.equals(assets.actualTableName) &
                  table.columnName.equals(assets.path.name),
            ))
            .get();
    final authors = {for (final stamp in stamps) stamp.rowId: stamp.deviceId};
    await (database.update(assets)..where(
          (table) => table.id.isIn([
            for (final id in addresses)
              if (authors[id] == null || authors[id] == deviceId) id,
          ]),
        ))
        .write(const OcptAssetsTableCompanion(path: Value('')));
  }

  /// Tell whether the address of [row] lies inside the folder of its own asset, beside the project
  /// file whose folder is [projectFolder].
  static bool _isInAssetFolder(String projectFolder, OcptAssetRow row) {
    final folder = ocptOwnedAssetFolderOfId(row.id);

    return folder != null && p.isWithin(p.joinAll([projectFolder, ...folder.split('/')]), row.path);
  }
}
