// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_dart_result/act_dart_result.dart';
import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_erasure_scrub.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_history_erasure_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_knowledge_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_merge_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_row_stamp_key.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_row_stamp_version.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_synchronised_tables.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_changeset.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_stamp.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_merge_failure.dart';
import 'package:open_cine_prod_tools/types/ocpt_merge_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_parked_changeset_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';
import 'package:uuid/uuid.dart';

/// How an attempt to apply one received changeset went: applied (with what it touched), parked for
/// a reason, or failed on the database.
class _OcptApplyAttempt {
  /// What the changeset touched, when it was applied.
  final OcptAppliedChanges changes;

  /// Why it has to be parked, or null.
  final OcptParkedChangesetReason? parkedReason;

  /// What failed on the database, or null.
  final Object? failure;

  /// Create the attempt that applied, touching [changes].
  const _OcptApplyAttempt.applied(this.changes) : parkedReason = null, failure = null;

  /// Create the attempt that has to park the changeset, for [parkedReason].
  const _OcptApplyAttempt.parked(OcptParkedChangesetReason this.parkedReason)
    : changes = OcptAppliedChanges.none,
      failure = null;

  /// Create the attempt that failed on the database, with [failure] as detail.
  const _OcptApplyAttempt.failed(this.failure)
    : changes = OcptAppliedChanges.none,
      parkedReason = null;
}

/// Turn a replica's own un-pushed local edits into a changeset and append it to a relay
/// ([pushLocalEdits]), and apply every changeset a relay holds that this replica hasn't seen yet
/// ([pullAndApply]) — the outbound and inbound halves of the changeset engine
/// (`docs/architecture/sync.md`). [syncOnce] is the two run back to back, which is what makes two
/// replicas pointed at the same [OcptRemoteStorage] converge.
///
/// A "relay" here is any [OcptRemoteStorage] this replica is paired with, named by a `relayId` —
/// the same identifier `sync_relay_cursors.relayId` keys a replica's own delivery state by, since a
/// device can be paired with more than one relay over its lifetime.
class OcptChangesetService extends AbsOcptService {
  /// The databases whose knowledge of the other devices this service has seeded.
  static final _isSeeded = Expando<bool>('knowledgeSeeded');

  /// The per-column merge every incoming changeset is applied through.
  final OcptMergeService mergeService;

  /// Class constructor
  const OcptChangesetService({required super.logger, required this.mergeService});

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  ///
  /// Initialises the services this one owns, in the order they are listed in its constructor.
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    await mergeService.initLifeCycle();
  }

  /// Generate the un-pushed local edits of [database] for [deviceId] and append them to [storage]
  /// as one changeset, then advance [relayId]'s own `outboxHighWaterMark` so the same
  /// edit is never sent to it twice.
  ///
  /// "Un-pushed" means every `row_field_versions` stamp this device itself wrote
  /// (`deviceId == deviceId`) at a version higher than what [relayId] has already been sent — a
  /// stamp a merge wrote for a change that arrived from another device is never re-emitted, which
  /// is exactly why `OcptRowStampService`'s version is a device-monotone clock rather than a
  /// per-column one (see its own doc comment). When there is nothing to push, this does nothing:
  /// no changeset is appended and [relayId]'s cursor is left untouched.
  ///
  /// A [storage] that cannot take the changeset is answered as its own status (and detail), with
  /// the cursor left untouched too; only a failure of [database] itself still throws. A stamp
  /// naming a table, a column or a row that does not exist is refused the same way: `unreachable`,
  /// its `extraInfo` an [OcptSyncMergeFailure] for the sync session to go offline on.
  ///
  /// Every stamped column is read back off its own table's **current** row — tombstones included,
  /// so a delete is pushed like any other edit — grouped by `(tableName, rowId)` first so a row
  /// edited on several columns in the same or different transactions still costs one row read. A
  /// row's own id is never parsed back out of anything: it is exactly what the stamp itself already
  /// carries under `row_field_versions.rowId`, `ocptCompositeRowStampKey`'s own encoding for the
  /// one composite case (`shot_characters`'s `{shotId, roleId}`) included, and what
  /// `_readCurrentRow` matches a table's own primary key against through
  /// `ocptCompositeRowStampKeySqlExpression` rather than splitting it back apart.
  @useResult
  Future<StatusWithExtraInfo<OcptRemoteStorageStatus>> pushLocalEdits({
    required OcptProjectDatabase database,
    required OcptRemoteStorage storage,
    required String relayId,
    required String deviceId,
  }) async {
    // The edits of a text are recorded in the history first, so they leave with the rest.
    final sealed = await mergeService.sealScreenplayTexts(fileDatabase: database);
    if (!sealed.status.isSuccess) {
      return StatusWithExtraInfo(
        status: OcptRemoteStorageStatus.unreachable,
        extraInfo: OcptSyncMergeFailure(
          error: sealed.extraInfo ?? StateError("The sealing of the screenplay texts failed"),
          stackTrace: StackTrace.current,
        ),
      );
    }

    await _seedKnowledge(database, deviceId);

    final highWaterMark = await _outboxHighWaterMark(database: database, relayId: relayId);
    final stamps = await _unpushedStamps(
      database: database,
      deviceId: deviceId,
      highWaterMark: highWaterMark,
    );

    if (stamps.isEmpty) {
      return const StatusWithExtraInfo(status: OcptRemoteStorageStatus.ok);
    }

    final tablesByName = {
      for (final table in ocptSynchronisedTables(database)) table.actualTableName: table,
    };

    final grouped = <(String tableName, String rowId), List<OcptRowFieldVersionRow>>{};
    for (final stamp in stamps) {
      grouped.putIfAbsent((stamp.targetTableName, stamp.rowId), () => []).add(stamp);
    }

    // The floor stamps (`ocptFloorStampVersion`) of the rows that leave: what a creation says of
    // its columns nobody typed in, which the other replicas create the row with.
    final floors =
        await (database.select(database.ocptRowFieldVersionsTable)..where(
              (table) =>
                  table.deviceId.equals(deviceId) & table.version.equals(ocptFloorStampVersion),
            ))
            .get();
    for (final floor in floors) {
      final row = grouped[(floor.targetTableName, floor.rowId)];
      if (row != null &&
          !ocptLocalTombstonedTables.contains(floor.targetTableName) &&
          !ocptIsLocalColumn(floor.targetTableName, floor.columnName)) {
        row.add(floor);
      }
    }

    final fieldStamps = <OcptFieldStamp>[];
    for (final MapEntry(key: (tableName, rowId), value: rowStamps) in grouped.entries) {
      final table = tablesByName[tableName];
      if (table == null) {
        // Every stamp is written by `OcptRowStampService` alongside a write to the very table it
        // names, so this would mean the sidecar and the synchronised-table rule have drifted apart
        // — a bug worth failing loudly on rather than silently dropping an edit.
        return _refusal(
          "row_field_versions names table '$tableName', which is not part of the "
          "synchronised table set",
        );
      }

      final row = await _readCurrentRow(database: database, table: table, rowId: rowId);
      if (row == null) {
        return _refusal(
          "No row '$rowId' found in '${table.actualTableName}' to build a changeset from",
        );
      }

      final columnsByDartName = {
        for (final column in table.$columns) ocptDartFieldName(column.name): column,
      };

      for (final stamp in rowStamps) {
        final column = columnsByDartName[stamp.columnName];
        if (column == null) {
          // Every stamp names a column of the very table it was written alongside
          // (`OcptRowStampService`), so this would mean a stamp and its own table's columns have
          // drifted apart — a bug worth failing loudly on rather than silently dropping the edit.
          return _refusal(
            "row_field_versions stamps column '${stamp.columnName}' of '$tableName', which no "
            "column of that table maps to",
          );
        }

        fieldStamps.add(
          OcptFieldStamp(
            tableName: tableName,
            rowId: rowId,
            columnName: stamp.columnName,
            value: row[column.name],
            version: stamp.version,
            deviceId: stamp.deviceId,
          ),
        );
      }
    }

    final maxVersion = stamps.map((stamp) => stamp.version).reduce((a, b) => a > b ? a : b);

    final appended = await storage.append(
      OcptChangesetEnvelope(
        changesetId: const Uuid().v4(),
        originDeviceId: deviceId,
        lamport: maxVersion,
        createdAt: DateTime.now(),
        payload: OcptChangeset(
          fieldStamps: fieldStamps,
          knowledge: {
            for (final entry in (await OcptKnowledgeOps.load(database)).entries)
              if (!entry.value.isEmpty && entry.key != deviceId) entry.key: entry.value,
          },
          sinceVersion: highWaterMark,
          quietTicks: await OcptKnowledgeOps.loadQuietTicksBetween(
            database: database,
            deviceId: deviceId,
            from: highWaterMark,
            to: maxVersion,
          ),
        ).encode(),
      ),
    );
    if (!appended.status.isSuccess) {
      // Nothing was appended, so the high-water mark stays where it was and the same edits are
      // pushed again by the next run.
      return StatusWithExtraInfo(status: appended.status, extraInfo: appended.extraInfo);
    }

    await _advanceOutboxHighWaterMark(
      database: database,
      relayId: relayId,
      highWaterMark: maxVersion,
    );

    return const StatusWithExtraInfo(status: OcptRemoteStorageStatus.ok);
  }

  /// Apply every changeset [relayId] holds that this replica hasn't read yet to [database]'s own
  /// file, and advance [relayId]'s `lastAppliedSequence` past every one of them.
  ///
  /// This is a replica catching up: it reads [relayId]'s current `sync_relay_cursors.
  /// lastAppliedSequence` (`0` when this replica has never pulled from it before), asks [storage]
  /// for everything appended since, and hands each one's decoded [OcptChangeset] to
  /// [mergeService] in turn — a replica that was offline across several changesets catches up in
  /// this one call, not one per changeset. When [storage] has nothing new, this does nothing: no
  /// merge runs and [relayId]'s cursor is left untouched.
  ///
  /// **A changeset never blocks the others.** One the merge cannot apply — a row naming one this
  /// replica does not hold yet, a table or a column it does not know, a payload it cannot read — is
  /// parked in `sync_parked_changesets` and the cursor moves past it. Every parked changeset is
  /// tried again at the start of each pull and after each changeset applied, so one waiting for a
  /// row that arrives later (through this relay or another) applies as soon as it can. Once a
  /// changeset of a device is parked, the later ones of that device are parked behind it; the other
  /// devices' are not held back. Parking is safe because the resolution of a column is
  /// commutative: the order changesets apply in does not change the result.
  ///
  /// Returns what applying any of those changesets touched ([OcptAppliedChanges], empty when
  /// nothing was applied) or the status of a [storage] that could not be read, with nothing
  /// applied. [beforeApply] runs once, before the first changeset the pull applies (parked ones
  /// replayed included), and is awaited: it writes what the person is typing, so that the stamp of
  /// that edit exists before the peer's write meets it. It is not run again for the others of the
  /// pull: a backlog would write, and have the mode read its data again, once per changeset, and
  /// what is typed meanwhile is told by the bases of its save. A failure of the
  /// project database while applying one answers `unreachable` with its detail and the cursor is
  /// not advanced, so the next pull reads the batch again; the changesets applied before it stay
  /// applied.
  @useResult
  Future<ResultWithStatus<OcptRemoteStorageStatus, OcptAppliedChanges>> pullAndApply({
    required OcptProjectDatabase database,
    required OcptRemoteStorage storage,
    required String relayId,
    bool retriesEveryParked = false,
    Future<void> Function()? beforeApply,
  }) async {
    final hook = _oncePerPull(beforeApply);
    await _seedKnowledge(database, null);
    var changes = await _replayParked(
      database: database,
      retriesEveryParked: retriesEveryParked,
      beforeApply: hook,
    );

    final cursor = await _lastAppliedSequence(database: database, relayId: relayId);
    final read = await storage.readSince(cursor);
    final stored = read.value;
    if (!read.status.isSuccess || stored == null) {
      return ResultWithStatus(status: read.status, extraInfo: read.extraInfo);
    }
    if (stored.isEmpty) {
      return ResultWithStatus(status: OcptRemoteStorageStatus.ok, value: changes);
    }

    var highestSequence = cursor;
    for (final entry in stored) {
      if (await _isParked(database: database, relayId: relayId, sequence: entry.sequenceNumber)) {
        // Read again after a failure of the database kept the cursor back: already parked, and
        // with the reason it was parked for.
        if (entry.sequenceNumber > highestSequence) {
          highestSequence = entry.sequenceNumber;
        }
        continue;
      }

      final isBehindParked = await _hasParkedChangesetOf(
        database: database,
        relayId: relayId,
        originDeviceId: entry.envelope.originDeviceId,
      );
      final attempt = isBehindParked
          ? const _OcptApplyAttempt.parked(OcptParkedChangesetReason.missingDependency)
          : await _tryApply(
              database,
              entry.envelope.payload,
              entry.sequenceNumber,
              beforeApply: hook,
            );
      final failure = attempt.failure;
      if (failure != null) {
        // The cursor stays where it was, so the next pull reads this changeset again.
        return ResultWithStatus(status: OcptRemoteStorageStatus.unreachable, extraInfo: failure);
      }

      final reason = attempt.parkedReason;
      if (reason != null) {
        await _park(database: database, relayId: relayId, entry: entry, reason: reason);
      } else {
        changes = changes.merge(attempt.changes);
      }

      if (entry.sequenceNumber > highestSequence) {
        highestSequence = entry.sequenceNumber;
      }
    }

    // What a changeset of this batch was waiting for may have come with the rest of it.
    changes = changes.merge(await _replayParked(database: database, beforeApply: hook));

    // Before the cursor moves, so that a run cut here reads these again, as one does that could
    // not reach the transport to blank them.
    final heldBack = await OcptHistoryErasureOps.blankRead(
      database: database,
      storage: storage,
      entries: stored,
      logger: logger,
    );

    await _advanceLastAppliedSequence(
      database: database,
      relayId: relayId,
      sequence: heldBack == null ? highestSequence : OcptSequenceNumber(heldBack.value - 1),
    );

    return ResultWithStatus(status: OcptRemoteStorageStatus.ok, value: changes);
  }

  /// Summarise the changesets this replica holds parked, whatever relay carried them: how many, and
  /// the reason most of them wait for (null when none does) — what the sync status panel shows.
  Future<({int count, OcptParkedChangesetReason? dominantReason})> parkedSummary({
    required OcptProjectDatabase database,
  }) async {
    final rows = await database.select(database.ocptSyncParkedChangesetsTable).get();

    final counts = <OcptParkedChangesetReason, int>{};
    for (final row in rows) {
      counts[row.reason] = (counts[row.reason] ?? 0) + 1;
    }

    OcptParkedChangesetReason? dominant;
    for (final reason in OcptParkedChangesetReason.values) {
      if ((counts[reason] ?? 0) > (counts[dominant] ?? 0)) {
        dominant = reason;
      }
    }

    return (count: rows.length, dominantReason: dominant);
  }

  /// Bring the erasures of [database] up to date, as [deviceId]: write the fact
  /// (`person_erasures`, stamped, pushed with the next changeset) of every erasure this replica
  /// recorded only locally (`local_erasures`, a project erased from before facts existed), record
  /// in `local_erasures` every erasure the facts name and this replica lacks (a project joined
  /// from a snapshot), and scrub what the facts say is erased. Does nothing once everything
  /// agrees. An old local erasure of a person who is **live and not blank** (a version restore
  /// brought them back under a build that did not know the facts) is no erasure any more: it is
  /// forgotten rather than turned into a fact that would erase them.
  Future<void> syncErasureFacts({
    required OcptProjectDatabase database,
    required String deviceId,
  }) => database.transaction(() async {
    await _forgetRestoredErasures(database);
    final missing = await database
        .customSelect(
          'SELECT l.person_id AS id, l.erased_at AS at FROM local_erasures l '
          'WHERE l.person_id NOT IN (SELECT person_id FROM person_erasures)',
        )
        .get();
    if (missing.isNotEmpty) {
      final stamps = await OcptRowStampService.seed(database: database, deviceId: deviceId);
      for (final row in missing) {
        final id = row.read<String>('id');
        await OcptRowStampService.writeAndStamp(
          database: database,
          table: database.ocptPersonErasuresTable,
          rowId: id,
          current: null,
          next: OcptPersonErasureRow(
            personId: id,
            erasedAt: (await (database.select(
              database.ocptLocalErasuresTable,
            )..where((table) => table.personId.equals(id))).getSingle()).erasedAt.toUtc(),
            isDeleted: false,
          ),
          stamps: stamps,
        );
      }
      await stamps.flush(database);
    }

    if ((await OcptErasureScrub.erasedIdsOf(database)).isNotEmpty) {
      await OcptErasureScrub.scrub(database: database, ownDeviceId: deviceId);
    }
  });

  /// Tell whether [database] holds a `scenes` row no stamp names: a project shared before `scenes`
  /// was synchronised, whose rows were never pushed (see [stampUnstampedScenes]).
  Future<bool> hasUnstampedScenes({required OcptProjectDatabase database}) async =>
      (await _unstampedScenes(database: database)).isNotEmpty;

  /// Stamp, as written by [deviceId], every `scenes` row of [database] that no stamp names yet.
  ///
  /// The upgrade step of a project that was shared before `scenes` was synchronised: its rows were
  /// never stamped, so none of them was ever pushed, and each replica holds scene ids of its own.
  /// Once stamped they leave with the next push, and the duplicates the replicas minted for the
  /// same scene are folded together by the derivation that follows their arrival. A stamp needs
  /// the device id, which a schema migration does not have, hence a step of the session. Does
  /// nothing once every row is stamped.
  Future<void> stampUnstampedScenes({
    required OcptProjectDatabase database,
    required String deviceId,
  }) => database.transaction(() async {
    final unstamped = await _unstampedScenes(database: database);
    if (unstamped.isEmpty) {
      return;
    }

    final stamps = await OcptRowStampService.seed(database: database, deviceId: deviceId);
    for (final row in unstamped) {
      stamps.stampExistingRow(table: database.ocptScenesTable, rowId: row.id, row: row);
    }
    await stamps.flush(database);
  });

  /// Run [pushLocalEdits] followed by [pullAndApply], against the very same [relayId]: what a
  /// replica
  /// runs to both publish what it changed and absorb what everyone else did, in one call. Returns
  /// whatever [pullAndApply] returns — [pushLocalEdits] never merges anything inbound, so it never
  /// raises a conflict of its own.
  Future<ResultWithStatus<OcptRemoteStorageStatus, OcptAppliedChanges>> syncOnce({
    required OcptProjectDatabase database,
    required OcptRemoteStorage storage,
    required String relayId,
    required String deviceId,
    bool retriesEveryParked = false,
    Future<void> Function()? beforeApply,
  }) async {
    final pushed = await pushLocalEdits(
      database: database,
      storage: storage,
      relayId: relayId,
      deviceId: deviceId,
    );
    if (!pushed.status.isSuccess) {
      return ResultWithStatus(status: pushed.status, extraInfo: pushed.extraInfo);
    }

    return pullAndApply(
      database: database,
      storage: storage,
      relayId: relayId,
      retriesEveryParked: retriesEveryParked,
      beforeApply: beforeApply,
    );
  }

  /// Count how many of [deviceId]'s own `row_field_versions` stamps against [database] have not
  /// been
  /// pushed to [relayId] yet — i.e. carry a version higher than [relayId]'s current
  /// `outboxHighWaterMark`.
  ///
  /// A read-only count, never a lookup [pushLocalEdits] itself needs: exactly the stamps that call
  /// would push on its very next run, without reading any of their rows back off their own
  /// tables — which is the part of [pushLocalEdits] this skips, and why this is cheap enough for a
  /// sync session's status to compute on every failed run. Behaviourally inert on its own: nothing
  /// about calling this changes [relayId]'s cursor or anything else in [database].
  Future<int> countUnpushedEdits({
    required OcptProjectDatabase database,
    required String relayId,
    required String deviceId,
  }) async {
    final highWaterMark = await _outboxHighWaterMark(database: database, relayId: relayId);
    final stamps = await _unpushedStamps(
      database: database,
      deviceId: deviceId,
      highWaterMark: highWaterMark,
    );

    return stamps.length;
  }

  /// Get the position of [relayId]'s changeset log this replica's file already reflects, as an
  /// [OcptSequenceNumber] — its `lastAppliedSequence`, [OcptSequenceNumber.zero] when this replica
  /// has pulled nothing from [relayId] yet.
  ///
  /// What a snapshot published in the same breath as a push declares as its own
  /// [OcptSnapshotDescriptor.sequenceUpTo]: the relay keeps the copy reaching the furthest (and a
  /// relay of an earlier release drops every changeset at or below that number), so it has to be a
  /// position **in the relay's log** that the snapshot really covers. A changeset parked for
  /// [relayId] is not in the file, so the position stops short of the lowest one.
  /// `outboxHighWaterMark` is not one — it is a Lamport version of this device's own stamps, a
  /// number of another nature — and a relay already holding another replica's changesets would
  /// lose those this file never applied. A changeset this replica has just pushed sits above that
  /// position, where a joiner applies it again, harmlessly, since applying one is idempotent.
  /// Behaviourally inert on its own, exactly like [countUnpushedEdits]: nothing about calling this
  /// changes [relayId]'s cursor or anything else in [database].
  Future<OcptSequenceNumber> appliedSequence({
    required OcptProjectDatabase database,
    required String relayId,
  }) async {
    final applied = await _lastAppliedSequence(database: database, relayId: relayId);
    final lowestParked =
        await (database.select(database.ocptSyncParkedChangesetsTable)
              ..where((table) => table.relayId.equals(relayId))
              ..orderBy([(table) => OrderingTerm.asc(table.sequence)])
              ..limit(1))
            .getSingleOrNull();

    // A changeset this replica holds parked is not in its file: the copy must not claim it.
    return lowestParked == null || lowestParked.sequence > applied.value
        ? applied
        : OcptSequenceNumber(lowestParked.sequence - 1);
  }

  /// Forget what this replica has exchanged with [relayId]: its delivery cursors are brought back
  /// to zero and the changesets parked from its log are dropped. The cursor row itself is kept,
  /// never created: it is the trace that the project was shared, which decides which files may be
  /// read.
  ///
  /// A project freshly paired under a new project id starts an empty log, even on a relay this
  /// replica already talked to under another id (a project unshared, then hosted again on the same
  /// address): the cursors of the old log would hold back every edit from the push and skip the
  /// first changesets of the new one, and the relay only creates a project on its first append.
  Future<void> forgetRelay({required OcptProjectDatabase database, required String relayId}) =>
      database.transaction(() async {
        await (database.update(
          database.ocptSyncRelayCursorsTable,
        )..where((table) => table.relayId.equals(relayId))).write(
          const OcptSyncRelayCursorsTableCompanion(
            lastAppliedSequence: Value(0),
            outboxHighWaterMark: Value(0),
          ),
        );
        await (database.delete(
          database.ocptSyncParkedChangesetsTable,
        )..where((table) => table.relayId.equals(relayId))).go();
      });

  /// Forget the `local_erasures` of the people who have no fact and whose row is live and not
  /// blank.
  Future<void> _forgetRestoredErasures(OcptProjectDatabase database) async {
    final stale = await database
        .customSelect(
          'SELECT l.person_id AS id FROM local_erasures l '
          'WHERE l.person_id NOT IN (SELECT person_id FROM person_erasures)',
        )
        .get();
    for (final entry in stale) {
      final id = entry.read<String>('id');
      final row = await (database.select(
        database.ocptPeopleTable,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      final isBlank =
          row == null ||
          row.copyWithCompanion(OcptErasureScrub.personErasureCompanion) ==
              row.copyWith(isDeleted: true);
      if (!isBlank && !row.isDeleted) {
        await (database.delete(
          database.ocptLocalErasuresTable,
        )..where((table) => table.personId.equals(id))).go();
      }
    }
  }

  /// Seed what [database] knows of the other devices' writes from the stamps it holds, for the
  /// devices it has no record of (a project brought up to date, a copy of another replica's file),
  /// and forget the quiet ticks nobody can still need. Once per open project: the writes of a
  /// device applied since are recorded as they are applied. Does nothing when the merge service
  /// has no device id to tell its own writes by.
  Future<void> _seedKnowledge(OcptProjectDatabase database, String? knownDeviceId) async {
    final ownDeviceId = knownDeviceId ?? await mergeService.deviceId?.call();
    if (ownDeviceId != null && _isSeeded[database] != true) {
      await OcptKnowledgeOps.seed(database: database, ownDeviceId: ownDeviceId);
      await OcptKnowledgeOps.pruneQuietTicks(database: database, ownDeviceId: ownDeviceId);
      _isSeeded[database] = true;
    }
  }

  /// Get the stamps [deviceId] wrote at a version above [highWaterMark] that a changeset carries:
  /// not the ones of a column that is local to each replica, nor of a table kept local, which an
  /// earlier build, or the restore of an old version, may have left behind.
  Future<List<OcptRowFieldVersionRow>> _unpushedStamps({
    required OcptProjectDatabase database,
    required String deviceId,
    required int highWaterMark,
  }) async {
    final stamps =
        await (database.select(database.ocptRowFieldVersionsTable)..where(
              (table) =>
                  table.deviceId.equals(deviceId) & table.version.isBiggerThanValue(highWaterMark),
            ))
            .get();

    return [
      for (final stamp in stamps)
        if (!ocptLocalTombstonedTables.contains(stamp.targetTableName) &&
            !ocptIsLocalColumn(stamp.targetTableName, stamp.columnName))
          stamp,
    ];
  }

  /// Get every `scenes` row of [database] that no `row_field_versions` stamp names.
  Future<List<OcptSceneRow>> _unstampedScenes({required OcptProjectDatabase database}) async {
    final scenes = await database.select(database.ocptScenesTable).get();
    if (scenes.isEmpty) {
      return const [];
    }

    final stamped =
        (await (database.select(database.ocptRowFieldVersionsTable)..where(
                  (table) => table.targetTableName.equals(database.ocptScenesTable.actualTableName),
                ))
                .get())
            .map((row) => row.rowId)
            .toSet();

    return scenes.where((row) => !stamped.contains(row.id)).toList();
  }

  /// Get [beforeApply] as a hook that runs it the first time it is asked, and never again: what
  /// one pull flushes before applying its changesets.
  Future<void> Function()? _oncePerPull(Future<void> Function()? beforeApply) {
    if (beforeApply == null) {
      return null;
    }

    var isDone = false;

    return () async {
      if (isDone) {
        return;
      }
      isDone = true;
      await beforeApply();
    };
  }

  /// Decode and apply the changeset [payload], and say how it went: applied, parked for a reason,
  /// or failed on the database.
  Future<_OcptApplyAttempt> _tryApply(
    OcptProjectDatabase database,
    Uint8List payload,
    OcptSequenceNumber sequence, {
    Future<void> Function()? beforeApply,
  }) async {
    OcptChangeset? changeset;
    try {
      changeset = OcptChangeset.decode(payload);
    } catch (_) {
      logger.w("The changeset at sequence ${sequence.value} cannot be read: it is parked");
    }

    if (changeset == null) {
      return const _OcptApplyAttempt.parked(OcptParkedChangesetReason.unreadable);
    }

    // A changeset of an older format applies like any other: the text it stamps as a column is a
    // local column here and is dropped, and a snapshot row it carries is ignored. The text itself
    // reaches the others once its sender updates and seals its own.
    final isOlder = changeset.format < OcptChangeset.currentFormat;
    // What this replica's person is typing is written first, so that its stamp exists and knows
    // what it replaces when the changeset meets it.
    await beforeApply?.call();
    final applied = await mergeService.applyChangeset(fileDatabase: database, changeset: changeset);

    return switch (applied.status) {
      OcptMergeStatus.ok => _OcptApplyAttempt.applied(applied.value ?? OcptAppliedChanges.none),
      OcptMergeStatus.unknownTable || OcptMergeStatus.unknownColumn => _OcptApplyAttempt.parked(
        isOlder ? OcptParkedChangesetReason.olderPeer : OcptParkedChangesetReason.newerPeer,
      ),
      OcptMergeStatus.missingDependency => _OcptApplyAttempt.parked(
        isOlder ? OcptParkedChangesetReason.olderPeer : OcptParkedChangesetReason.missingDependency,
      ),
      OcptMergeStatus.databaseError => _OcptApplyAttempt.failed(applied.extraInfo),
    };
  }

  /// Keep [entry] aside in `sync_parked_changesets`, for [reason].
  Future<void> _park({
    required OcptProjectDatabase database,
    required String relayId,
    required OcptStoredChangeset entry,
    required OcptParkedChangesetReason reason,
  }) async {
    logger.w("The changeset at sequence ${entry.sequenceNumber.value} is parked: ${reason.name}");

    // What concerns an erased person's own rows does not stay in it.
    final stripped = await OcptErasureScrub.stripPayload(
      database: database,
      payload: entry.envelope.payload,
    );

    await database
        .into(database.ocptSyncParkedChangesetsTable)
        .insertOnConflictUpdate(
          OcptSyncParkedChangesetsTableCompanion.insert(
            relayId: relayId,
            sequence: entry.sequenceNumber.value,
            changesetId: entry.envelope.changesetId,
            originDeviceId: entry.envelope.originDeviceId,
            payload: stripped ?? entry.envelope.payload,
            reason: reason,
            parkedAt: DateTime.now(),
          ),
        );
  }

  /// Tell whether the changeset at [sequence] of [relayId] is already parked.
  Future<bool> _isParked({
    required OcptProjectDatabase database,
    required String relayId,
    required OcptSequenceNumber sequence,
  }) async {
    final rows =
        await (database.select(database.ocptSyncParkedChangesetsTable)
              ..where(
                (table) => table.relayId.equals(relayId) & table.sequence.equals(sequence.value),
              )
              ..limit(1))
            .get();

    return rows.isNotEmpty;
  }

  /// Tell whether a changeset written by [originDeviceId] is parked from [relayId]: whatever that
  /// device sent after it, through the same relay, has to wait behind it, so its edits still apply
  /// in the order it made them. Another relay's order says nothing about this one's.
  Future<bool> _hasParkedChangesetOf({
    required OcptProjectDatabase database,
    required String relayId,
    required String originDeviceId,
  }) async {
    final rows =
        await (database.select(database.ocptSyncParkedChangesetsTable)
              ..where(
                (table) =>
                    table.relayId.equals(relayId) & table.originDeviceId.equals(originDeviceId),
              )
              ..limit(1))
            .get();

    return rows.isNotEmpty;
  }

  /// Try again every parked changeset, whichever relay carried it — what one is waiting for may
  /// arrive through another — in the order they were parked, until a whole pass applies none, and
  /// answer what they touched.
  ///
  /// A parked changeset that still cannot be applied stays parked, and holds back the later ones of
  /// its own device on its own relay for this pass; the other devices' changesets are not held
  /// back.
  ///
  /// Only the changesets waiting for another one (`missingDependency`) are tried, since what they
  /// wait for can arrive at any time; the others — an unknown table or column, an older or newer
  /// peer, an unreadable payload — only change with a new build, so [retriesEveryParked], set once
  /// per session, tries them too. One that is not tried still holds back its device.
  Future<OcptAppliedChanges> _replayParked({
    required OcptProjectDatabase database,
    bool retriesEveryParked = false,
    Future<void> Function()? beforeApply,
  }) async {
    var changes = OcptAppliedChanges.none;

    var progressed = true;
    while (progressed) {
      progressed = false;

      final parked =
          await (database.select(database.ocptSyncParkedChangesetsTable)..orderBy([
                (table) => OrderingTerm.asc(table.parkedAt),
                (table) => OrderingTerm.asc(table.sequence),
              ]))
              .get();
      final blockedDevices = <String>{};

      for (final row in parked) {
        if (blockedDevices.contains('${row.relayId}|${row.originDeviceId}')) {
          continue;
        }

        if (!retriesEveryParked && row.reason != OcptParkedChangesetReason.missingDependency) {
          blockedDevices.add('${row.relayId}|${row.originDeviceId}');
          continue;
        }

        final attempt = await _tryApply(
          database,
          row.payload,
          OcptSequenceNumber(row.sequence),
          beforeApply: beforeApply,
        );
        if (attempt.parkedReason != null || attempt.failure != null) {
          blockedDevices.add('${row.relayId}|${row.originDeviceId}');
          continue;
        }

        await (database.delete(database.ocptSyncParkedChangesetsTable)..where(
              (table) => table.relayId.equals(row.relayId) & table.sequence.equals(row.sequence),
            ))
            .go();
        changes = changes.merge(attempt.changes);
        progressed = true;
      }
    }

    return changes;
  }

  /// Get [relayId]'s current `lastAppliedSequence` against [database], or [OcptSequenceNumber.zero]
  /// when this replica has never pulled anything from it yet.
  Future<OcptSequenceNumber> _lastAppliedSequence({
    required OcptProjectDatabase database,
    required String relayId,
  }) async {
    final row = await (database.select(
      database.ocptSyncRelayCursorsTable,
    )..where((table) => table.relayId.equals(relayId))).getSingleOrNull();

    return OcptSequenceNumber(row?.lastAppliedSequence ?? 0);
  }

  /// Upsert [relayId]'s `sync_relay_cursors` row so its `lastAppliedSequence` reads [sequence],
  /// leaving `outboxHighWaterMark` — the unrelated write-side cursor — untouched.
  Future<void> _advanceLastAppliedSequence({
    required OcptProjectDatabase database,
    required String relayId,
    required OcptSequenceNumber sequence,
  }) => database
      .into(database.ocptSyncRelayCursorsTable)
      .insertOnConflictUpdate(
        OcptSyncRelayCursorsTableCompanion.insert(
          relayId: relayId,
          lastAppliedSequence: Value(sequence.value),
        ),
      );

  /// Get [relayId]'s current `outboxHighWaterMark` against [database], or `0` when this replica has
  /// never pushed anything to it yet.
  Future<int> _outboxHighWaterMark({
    required OcptProjectDatabase database,
    required String relayId,
  }) async {
    final row = await (database.select(
      database.ocptSyncRelayCursorsTable,
    )..where((table) => table.relayId.equals(relayId))).getSingleOrNull();

    return row?.outboxHighWaterMark ?? 0;
  }

  /// Upsert [relayId]'s `sync_relay_cursors` row so its `outboxHighWaterMark` reads
  /// [highWaterMark], leaving `lastAppliedSequence` — the unrelated read-side cursor — untouched.
  Future<void> _advanceOutboxHighWaterMark({
    required OcptProjectDatabase database,
    required String relayId,
    required int highWaterMark,
  }) => database
      .into(database.ocptSyncRelayCursorsTable)
      .insertOnConflictUpdate(
        OcptSyncRelayCursorsTableCompanion.insert(
          relayId: relayId,
          outboxHighWaterMark: Value(highWaterMark),
        ),
      );

  /// Get [table]'s current row named [rowId] out of [database], as its own raw SQL cell values
  /// keyed
  /// by SQL column name — tombstones included, no filter applied, and never run through a drift
  /// data class's `toJson()` (see `OcptFieldStamp`'s own doc comment for why) — by matching [rowId]
  /// against [table]'s own primary key through `ocptCompositeRowStampKeySqlExpression` rather than
  /// a typed, per-table query: this is what lets this service work over any [TableInfo]
  /// `ocptSynchronisedTables` hands it, with no hand-maintained per-table row lookup to keep in
  /// step with the schema.
  ///
  /// Answers null when no such row exists, which [pushLocalEdits] refuses.
  Future<Map<String, Object?>?> _readCurrentRow({
    required OcptProjectDatabase database,
    required TableInfo<Table, Object?> table,
    required String rowId,
  }) async {
    final primaryKeyColumns = table.$primaryKey.toList();
    final rowIdExpression = ocptCompositeRowStampKeySqlExpression(
      primaryKeyColumns.map((column) => '"${column.name}"'),
    );

    final row = await database
        .customSelect(
          'SELECT * FROM "${table.actualTableName}" WHERE $rowIdExpression = ?',
          variables: [Variable<String>(rowId)],
          readsFrom: {table},
        )
        .getSingleOrNull();

    if (row == null) {
      // No service ever deletes a synchronised row (CLAUDE.md): a tombstone is still a row, so a
      // stamped rowId with no matching row at all means the stamp and the table have drifted
      // apart — a bug worth surfacing rather than silently dropping the edit.
      logger.e(
        "row_field_versions stamps a row '$rowId' of '${table.actualTableName}' that no longer "
        "exists",
      );
      return null;
    }

    return row.data;
  }

  /// Answer the refusal of a push whose stamps and tables have drifted apart: the sync session
  /// quotes [message] when it goes offline, as it does for a changeset the merge refuses.
  StatusWithExtraInfo<OcptRemoteStorageStatus> _refusal(String message) => StatusWithExtraInfo(
    status: OcptRemoteStorageStatus.unreachable,
    extraInfo: OcptSyncMergeFailure(error: StateError(message), stackTrace: StackTrace.current),
  );

  /// {@macro act_life_cycle.MixinWithLifeCycleDispose.disposeLifeCycle}
  ///
  /// Disposes the services this one owns, in the reverse order they were initialised.
  @override
  Future<void> disposeLifeCycle() async {
    await mergeService.disposeLifeCycle();

    return super.disposeLifeCycle();
  }
}
