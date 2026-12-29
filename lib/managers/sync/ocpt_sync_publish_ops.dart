// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_join_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_history_erasure_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_snapshot_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_effective_project_name.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_flow_status.dart';

/// Publish the full copies of a project.
///
/// `OcptSyncManager.publishSnapshot` exposes this, and its doc comment holds the reasoning.
abstract final class OcptSyncPublishOps {
  /// Package the project at [projectFilePath] and upload it to [storage], answering with the
  /// descriptor of the copy as `extraInfo` when it went through.
  ///
  /// The history mark of [storage] is forgotten before and after the upload, best effort: the
  /// copy holds what this replica holds, which may be a person it does not know was deleted, and
  /// a mark left standing would keep a device that does from cleaning the history again.
  ///
  /// [isCancelled] is asked once the copy is built and again before it is sent: once it answers
  /// true, nothing more leaves this device.
  static Future<StatusWithExtraInfo<OcptSyncFlowStatus>> publish({
    required OcptSnapshotService snapshotService,
    required OcptRemoteStorage storage,
    required String projectFilePath,
    required String projectName,
    required String appVersion,
    required OcptSequenceNumber sequenceUpTo,
    required String deviceId,
    required OcptJoinedProjects joinedProjects,
    required LogsHelper logger,
    bool Function()? isCancelled,
  }) async {
    final built = await snapshotService.buildSnapshot(
      projectFilePath: projectFilePath,
      projectName: projectName,
      appVersion: appVersion,
      sequenceUpTo: sequenceUpTo,
      deviceId: deviceId,
      joinedProjects: joinedProjects,
    );
    final snapshot = built.value;
    if (!built.status.isSuccess || snapshot == null) {
      return const StatusWithExtraInfo(status: OcptSyncFlowStatus.snapshotFailed);
    }
    final (descriptor, bytes) = snapshot;

    const cancelled = StatusWithExtraInfo<OcptSyncFlowStatus>(
      status: OcptSyncFlowStatus.snapshotFailed,
    );
    if (isCancelled?.call() ?? false) {
      return cancelled;
    }
    // Answered by a relay of an earlier release too, which keeps no mark.
    await storage.writeHistoryMark(null);
    if (isCancelled?.call() ?? false) {
      return cancelled;
    }
    final uploaded = await storage.uploadSnapshot(descriptor, bytes);
    if (!uploaded.status.isSuccess) {
      return StatusWithExtraInfo(
        status: OcptSyncJoinOps.flowStatusOf(uploaded.status),
        extraInfo: uploaded.extraInfo,
      );
    }
    await storage.writeHistoryMark(null);

    logger.i("A snapshot was published to the relay");

    return StatusWithExtraInfo(status: OcptSyncFlowStatus.ok, extraInfo: descriptor);
  }

  /// Build what a sync session publishes copies of the project at [projectFilePath] through while
  /// it cleans the history of [storage].
  static OcptHistoryCopyPublisher historyPublisher({
    required OcptSnapshotService snapshotService,
    required OcptRemoteStorage storage,
    required OcptProjectDatabase database,
    required String projectFilePath,
    required String deviceId,
    required Future<OcptJoinedProjects> Function() loadJoinedProjects,
    required LogsHelper logger,
  }) =>
      (sequenceUpTo, isCancelled) async => publish(
        snapshotService: snapshotService,
        storage: storage,
        projectFilePath: projectFilePath,
        projectName: await projectNameOf(database),
        appVersion: OcptProjectsManager.buildVersion,
        sequenceUpTo: sequenceUpTo,
        deviceId: deviceId,
        joinedProjects: await loadJoinedProjects(),
        logger: logger,
        isCancelled: isCancelled,
      );

  /// Get the name the project of [database] goes by, which a copy of it carries.
  static Future<String> projectNameOf(OcptProjectDatabase database) async {
    final info = await database.select(database.ocptProjectInfoTable).getSingleOrNull();
    final renamed = await database.select(database.ocptProjectNamesTable).getSingleOrNull();

    return ocptEffectiveProjectName(creationName: info?.name ?? '', renamed: renamed);
  }
}
