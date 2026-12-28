// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_dart_result/act_dart_result.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_changeset_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_history_erasure_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_flow_status.dart';

/// Publish a full copy of the project that claims the log up to `sequenceUpTo`, answering with its
/// [OcptSnapshotDescriptor] as `extraInfo` when it went through. `isCancelled` is asked before
/// anything is sent.
typedef OcptHistoryCopyPublisher = Future<StatusWithExtraInfo<OcptSyncFlowStatus>> Function(
  OcptSequenceNumber sequenceUpTo,
  bool Function() isCancelled,
);

/// Clean the history one transport keeps of the data of the deleted people
/// (`docs/adr/0047-a-device-cleans-what-the-relay-keeps.md`), for one sync session.
///
/// [clean] does nothing when the transport's history mark already is the one of the people this
/// replica knows were deleted. Otherwise it blanks every changeset of the log that names one,
/// publishes a new full copy over the held one, and writes the mark last: whatever step does not go
/// through leaves no mark, and the next call starts again from the log.
class OcptHistoryErasureService extends AbsOcptService {
  /// Whether the transport was found to have no history calls, so that it is not asked again.
  bool _isUnsupported;

  /// The mark given up on, because the transport kept another copy than the published one or
  /// refused a call: trying again for the same people would answer the same.
  String? _givenUpMark;

  /// Class constructor
  OcptHistoryErasureService({required super.logger}) : _isUnsupported = false, _givenUpMark = null;

  /// Clean the history of [storage], whose log [database] has read and applied as [relayId].
  ///
  /// It waits, writing no mark, while [database] holds a changeset parked, since its copy would not
  /// hold it. [isCancelled] is asked between two steps: a session that stops ends the cleaning
  /// there. Nothing is raised, and a failure is left for a later call.
  Future<void> clean({
    required OcptProjectDatabase database,
    required OcptRemoteStorage storage,
    required OcptChangesetService changesetService,
    required String relayId,
    required String deviceId,
    required OcptHistoryCopyPublisher publishCopy,
    required bool Function() isCancelled,
  }) async {
    try {
      await _clean(
        database: database,
        storage: storage,
        changesetService: changesetService,
        relayId: relayId,
        deviceId: deviceId,
        publishCopy: publishCopy,
        isCancelled: isCancelled,
      );
    } catch (error, stackTrace) {
      logger.d(
        'The history could not be cleaned this time: ${error.runtimeType}',
        null,
        stackTrace,
      );
    }
  }

  /// Do the work of [clean], raising whatever goes wrong.
  Future<void> _clean({
    required OcptProjectDatabase database,
    required OcptRemoteStorage storage,
    required OcptChangesetService changesetService,
    required String relayId,
    required String deviceId,
    required OcptHistoryCopyPublisher publishCopy,
    required bool Function() isCancelled,
  }) async {
    if (_isUnsupported) {
      return;
    }
    final recorded = await OcptHistoryErasureOps.recordedIdsOf(database);
    if (recorded.isEmpty) {
      return;
    }

    final held = await storage.readHistoryMark();
    if (!held.status.isSuccess) {
      _settleFailure(held.status, null);
      return;
    }
    if (OcptHistoryErasureOps.covers(held.value, recorded)) {
      return;
    }

    // The copy published below is this replica's file: the erasure has to be whole in it, and
    // only the facts that result are acted on. When this raises, nothing is cleaned this time.
    await changesetService.syncErasureFacts(database: database, deviceId: deviceId);
    final erasedIds = await OcptHistoryErasureOps.erasedIdsOf(database);
    final mark = OcptHistoryErasureOps.markOf(erasedIds);
    if (erasedIds.isEmpty ||
        OcptHistoryErasureOps.covers(held.value, erasedIds) ||
        _givenUpMark == mark ||
        await _isWaiting(changesetService, database)) {
      return;
    }

    if (isCancelled() || !await _blankLog(database, storage, erasedIds, mark, isCancelled)) {
      return;
    }

    if (await _isWaiting(changesetService, database) || isCancelled()) {
      return;
    }
    final sequenceUpTo = await changesetService.appliedSequence(
      database: database,
      relayId: relayId,
    );
    final isCopied = await _replaceCopy(storage, publishCopy, sequenceUpTo, mark, isCancelled);
    if (!isCopied || isCancelled()) {
      return;
    }

    final written = await storage.writeHistoryMark(mark);
    if (written.status.isSuccess) {
      logger.i('The history kept for the project was cleaned');
    } else {
      _settleFailure(written.status, mark);
    }
  }

  /// Blank every changeset of the log that holds data of [erasedIds], and tell whether all of them
  /// were.
  Future<bool> _blankLog(
    OcptProjectDatabase database,
    OcptRemoteStorage storage,
    Set<String> erasedIds,
    String mark,
    bool Function() isCancelled,
  ) async {
    final log = await storage.readSince(OcptSequenceNumber.zero);
    final entries = log.value;
    if (!log.status.isSuccess || entries == null) {
      _settleFailure(log.status, mark);
      return false;
    }

    for (final entry in entries) {
      final next = await OcptHistoryErasureOps.blanked(
        database: database,
        entry: entry,
        erasedIds: erasedIds,
      );
      if (next == null) {
        continue;
      }
      if (isCancelled()) {
        return false;
      }

      final replaced = await storage.replaceChangeset(next);
      if (!replaced.status.isSuccess) {
        _settleFailure(replaced.status, mark);
        return false;
      }
    }

    return true;
  }

  /// Publish a copy through [publishCopy] and tell whether it is the one [storage] now holds: a
  /// transport may keep a copy claiming more of the log than this one and drop it without a word.
  Future<bool> _replaceCopy(
    OcptRemoteStorage storage,
    OcptHistoryCopyPublisher publishCopy,
    OcptSequenceNumber sequenceUpTo,
    String mark,
    bool Function() isCancelled,
  ) async {
    final published = await publishCopy(sequenceUpTo, isCancelled);
    final descriptor = published.extraInfo;
    if (!published.status.isSuccess || descriptor is! OcptSnapshotDescriptor) {
      if (published.status == OcptSyncFlowStatus.rejected) {
        _givenUpMark = mark;
      }
      return false;
    }

    final latest = await storage.fetchLatestSnapshot();
    if (!latest.status.isSuccess) {
      _settleFailure(latest.status, mark);
      return false;
    }
    if (latest.value?.$1.snapshotId != descriptor.snapshotId) {
      // Another copy is held: it may have been made before the deletion was known.
      _givenUpMark = mark;
      return false;
    }

    return true;
  }

  /// Tell whether [database] holds a changeset it could not apply yet.
  Future<bool> _isWaiting(
    OcptChangesetService changesetService,
    OcptProjectDatabase database,
  ) async => (await changesetService.parkedSummary(database: database)).count > 0;

  /// Remember what a call that answered [status] says of the next one: a transport with no such
  /// call is not asked again, a refusal of [mark] is not tried again, anything else is.
  void _settleFailure(OcptRemoteStorageStatus status, String? mark) {
    if (status == OcptRemoteStorageStatus.unsupported) {
      _isUnsupported = true;
    } else if (status == OcptRemoteStorageStatus.rejected && mark != null) {
      _givenUpMark = mark;
    }
    logger.d('The history could not be cleaned this time: ${status.name}');
  }
}
