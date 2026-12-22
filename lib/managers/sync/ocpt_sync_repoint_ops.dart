// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_join_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_changeset_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_pairing_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_project_pairing.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_flow_status.dart';

/// Move an already paired project to another relay, keeping its token.
///
/// `OcptSyncManager.repointProjectToRelay` exposes this, and its doc comment holds the reasoning;
/// this class holds the work. The steps that need the manager itself — the transport it opens, the
/// snapshot it publishes and the session it starts — are handed in.
abstract final class OcptSyncRepointOps {
  /// Re-save the pairing of [projectId] to [relayBaseUri], push the edits of [database] to it,
  /// publish a snapshot through [publishSnapshot] and start the session through [startSession].
  static Future<StatusWithExtraInfo<OcptSyncFlowStatus>> repoint({
    required OcptPairingService pairingService,
    required OcptChangesetService changesetService,
    required OcptProjectDatabase database,
    required String projectId,
    required Uri relayBaseUri,
    required String enrolmentSecret,
    required String deviceId,
    required String Function(OcptProjectPairing pairing) relayIdOf,
    required OcptRemoteStorage Function(OcptProjectPairing pairing) openStorage,
    required Future<StatusWithExtraInfo<OcptSyncFlowStatus>> Function(
      OcptRemoteStorage storage,
      OcptSequenceNumber sequenceUpTo,
    )
    publishSnapshot,
    required Future<void> Function(OcptRemoteStorage storage, String relayId) startSession,
    required LogsHelper logger,
  }) async {
    final pairing = await pairingService.loadPairing(database: database, projectId: projectId);
    if (pairing == null) {
      // Re-pointing only ever moves an already-paired project to a new relay; pairing a new one is
      // `pairProjectToRelay`'s job.
      return const StatusWithExtraInfo(status: OcptSyncFlowStatus.notPaired);
    }
    final token = pairing.token;

    await pairingService.savePairing(
      database: database,
      projectId: projectId,
      relayBaseUri: relayBaseUri,
      token: token,
    );

    final newPairing = OcptProjectPairing(relayBaseUri: relayBaseUri, token: token);
    final relayId = relayIdOf(newPairing);
    final storage = openStorage(newPairing);

    final pushed = await changesetService.pushLocalEdits(
      database: database,
      storage: storage,
      relayId: relayId,
      deviceId: deviceId,
    );
    if (!pushed.status.isSuccess) {
      return StatusWithExtraInfo(
        status: OcptSyncJoinOps.flowStatusOf(pushed.status),
        extraInfo: pushed.extraInfo,
      );
    }

    final sequenceUpTo = await changesetService.appliedSequence(
      database: database,
      relayId: relayId,
    );
    final published = await publishSnapshot(storage, sequenceUpTo);
    if (!published.status.isSuccess) {
      return published;
    }

    await startSession(storage, relayId);

    logger.i("A project was re-pointed at another relay: $projectId");

    return const StatusWithExtraInfo(status: OcptSyncFlowStatus.ok);
  }
}
