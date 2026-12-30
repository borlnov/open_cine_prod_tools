// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_dart_result/act_dart_result.dart';
import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_erasure_scrub.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_cast_disagreement_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_concurrency_detector.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_knowledge_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_screenplay_merge_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_row_stamp_key.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_row_stamp_version.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_row_stamp_winner.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_scene_naming_tables.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_stored_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_synchronised_tables.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_version_coverage.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_changeset.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_stamp.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_merge_failure.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_merge_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_quiet_tick_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_screenplay_merge_outcome.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

/// The Dart name of the column that holds the id of a row.
const _idColumn = 'id';

/// Thrown inside [OcptMergeService.applyChangeset]'s transaction when the changeset names a table
/// or a column this replica does not know, or when the merge of a screenplay's text fails, so the
/// transaction rolls back what the changeset had already applied; caught by the same method, which
/// answers it as a status. It never leaves the service.
class _OcptMergeRefusal implements Exception {
  /// Which of the two the changeset got wrong.
  final OcptMergeStatus status;

  /// Why, as the sync session quotes it when it goes offline.
  final OcptSyncMergeFailure failure;

  /// Class constructor
  _OcptMergeRefusal({required this.status, required String message})
    : failure = OcptSyncMergeFailure(error: StateError(message), stackTrace: StackTrace.current);

  /// Build the refusal of a screenplay text merge that failed: [failure] is what it answered, and
  /// the type of what failed is what the sync session quotes when it goes offline.
  _OcptMergeRefusal.databaseFailure(StatusWithExtraInfo<MixinResultStatus> merged)
    : status = OcptMergeStatus.databaseError,
      failure = OcptSyncMergeFailure(
        error: merged.extraInfo ?? StateError("The merge of a screenplay's text failed"),
        stackTrace: StackTrace.current,
      );
}

/// Apply an incoming [OcptChangeset] to a project's own file, per column: the **inbound** half of
/// the changeset engine (`docs/architecture/sync.md`), and the one that actually makes two replicas
/// converge — `OcptChangesetService.pushLocalEdits` only ever reads a project, this is what writes
/// one back.
///
/// [applyChangeset] runs in one transaction against **`OcptOpenProjectModel.fileDatabase`**, never
/// `database`: a changeset arriving while the user previews an old version belongs to the working
/// copy, not to the read-only replica on screen (see that model's own doc comment). Because
/// `fileDatabase` is never the preview connection, `OcptProjectDatabase.refusesUserWrite` is never
/// consulted here at all — that guard exists for user edits mistakenly handed the preview database,
/// and an incoming merge is not a user edit in the first place.
///
/// Per `(tableName, rowId)` group of the incoming changeset, the winning columns — those whose
/// incoming `(version, deviceId)` beats the column's own local stamp, or which carry no local stamp
/// at all ([ocptIncomingStampWins]) — are overlaid, as raw SQL cell values, onto the current row's
/// own complete raw state (or `{}` for a row this replica has never seen) and written back whole: a
/// losing column keeps its current value and its current stamp untouched, exactly where it stood
/// before this changeset arrived.
///
/// `screenplays.fountainText` is not resolved this way, nor exchanged column by column at all: it
/// is local to each replica (`ocptSynchronisedLocalColumns`), and a stamp naming it is dropped.
/// What replicas exchange of a text is its revisions (`screenplay_revisions`, immutable
/// synchronised rows, applied like any other), merged into the working text once they are in
/// ([OcptScreenplayMergeService]). [screenplayMergeService] is nullable so this class stays cheaply
/// testable against tables that have nothing to do with screenplays (see this class's own tests):
/// `OcptSyncManager` is the one place that always wires a real one for the running app.
///
/// A changeset is applied **in two phases** ([_applyGroups]): every generic row first — `scenes`
/// rows included, which are synchronised for their identity columns, `charStart` and `charEnd`
/// staying local, and the revisions of a text — then the texts, merged from their revisions, and
/// what is derived from them, once per screenplay touched. The derivation finds the rows the author
/// wrote and matches them instead of minting its own. A group naming a table that is local to each
/// replica but that an older build synchronised (`ocptLocalTombstonedTables`) is ignored.
/// Along the way it finds the writes of one column that two replicas made without knowing of one
/// another (`OcptConcurrencyDetector`): the winner stays the one the stamps pick, what loses is
/// written to `sync_conflicts`, once every row of the changeset is applied, and what this replica
/// has now applied of the writer's versions is recorded for the changesets it pushes. Without a
/// [deviceId] nothing of the sort happens.
/// A changeset that cannot be applied at all ([OcptMergeStatus.unknownTable],
/// [OcptMergeStatus.unknownColumn], [OcptMergeStatus.missingDependency]) leaves the file as it was,
/// and is for the caller to park (`OcptChangesetService.pullAndApply`).
class OcptMergeService extends AbsOcptService {
  /// The extended SQLite result codes of a constraint a changeset fails for want of a row it
  /// depends on: a foreign key (`SQLITE_CONSTRAINT_FOREIGNKEY`), and a column with no value
  /// (`SQLITE_CONSTRAINT_NOTNULL`) — a row this replica does not hold, written only in part by a
  /// changeset that edits one of its columns.
  static const _missingDependencyCodes = {787, 1299};

  /// The merge of the screenplay texts a changeset's revisions bring, or `null` to leave them
  /// unmerged (see this class's own doc comment).
  final OcptScreenplayMergeService? screenplayMergeService;

  /// Resolves the device id this replica writes as, or null to leave concurrency detection off
  /// (see this class's own doc comment): what a write of this replica's own is told from another's
  /// by.
  final OcptDeviceIdGetter? deviceId;

  /// Class constructor
  const OcptMergeService({required super.logger, this.screenplayMergeService, this.deviceId});

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  ///
  /// Initialises the services this one owns, in the order they are listed in its constructor.
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    await screenplayMergeService?.initLifeCycle();
  }

  /// Seal the working text of every screenplay of [fileDatabase] into its history, before a push
  /// collects what to send: see [OcptScreenplayMergeService.sealAll]. Answers `ok` with nothing
  /// done when no screenplay merge service is configured.
  @useResult
  Future<OcptDatabaseOutcome> sealScreenplayTexts({
    required OcptProjectDatabase fileDatabase,
  }) async =>
      await screenplayMergeService?.sealAll(fileDatabase: fileDatabase) ??
      const OcptDatabaseOutcome(status: OcptDatabaseStatus.ok);

  /// Apply every field stamp [changeset] carries to [fileDatabase], row group by row group, in one
  /// transaction with `PRAGMA defer_foreign_keys = ON` — a changeset can legitimately arrive in an
  /// order that violates a foreign key part way through (ADR 0010), exactly the situation
  /// `OcptProjectVersionsService.restoreVersion` already defers the same way — and return what it
  /// touched ([OcptAppliedChanges]), for the caller to announce.
  ///
  /// A changeset naming a table or a column this replica does not know is refused whole: the
  /// transaction rolls back and the answer is [OcptMergeStatus.unknownTable] or
  /// [OcptMergeStatus.unknownColumn], its `extraInfo` an [OcptSyncMergeFailure]. A failure of the
  /// database itself still raises.
  @useResult
  Future<ResultWithStatus<OcptMergeStatus, OcptAppliedChanges>> applyChangeset({
    required OcptProjectDatabase fileDatabase,
    required OcptChangeset changeset,
  }) async {
    if (changeset.fieldStamps.isEmpty) {
      return const ResultWithStatus(status: OcptMergeStatus.ok, value: OcptAppliedChanges.none);
    }

    // A text typed here and not sealed yet is no row of the history: an episode another replica
    // deleted would take it with it, unseen. It is recorded first, so that the deletion meets
    // the work it did not know of and tells it.
    if (changeset.fieldStamps.any(
      (stamp) =>
          stamp.tableName == fileDatabase.ocptScreenplaysTable.actualTableName &&
          stamp.columnName == 'isDeleted' &&
          (stamp.value == 1 || stamp.value == true),
    )) {
      final sealed = await sealScreenplayTexts(fileDatabase: fileDatabase);
      if (!sealed.status.isSuccess) {
        return ResultWithStatus(
          status: OcptMergeStatus.databaseError,
          extraInfo: OcptSyncMergeFailure(
            error: sealed.extraInfo ?? StateError("The sealing of the screenplay texts failed"),
            stackTrace: StackTrace.current,
          ),
        );
      }
    }

    final tablesByName = {
      for (final table in ocptSynchronisedTables(fileDatabase)) table.actualTableName: table,
    };

    final grouped = <(String tableName, String rowId), List<OcptFieldStamp>>{};
    for (final stamp in changeset.fieldStamps) {
      grouped.putIfAbsent((stamp.tableName, stamp.rowId), () => []).add(_inStoredForm(stamp));
    }

    ResultWithStatus<OcptMergeStatus, OcptAppliedChanges> result;
    try {
      final applied = await _applyGroups(
        fileDatabase: fileDatabase,
        changeset: changeset,
        grouped: grouped,
        tablesByName: tablesByName,
      );
      result = ResultWithStatus(status: OcptMergeStatus.ok, value: applied);
    } on _OcptMergeRefusal catch (refusal) {
      result = ResultWithStatus(status: refusal.status, extraInfo: refusal.failure);
    } on SqliteException catch (error, stackTrace) {
      if (!_missingDependencyCodes.contains(error.extendedResultCode)) {
        rethrow;
      }

      // A row of the changeset names, or is, one this replica does not hold yet: the transaction
      // has been rolled back.
      logger.w("An incoming changeset names a row this replica does not hold yet");
      result = ResultWithStatus(
        status: OcptMergeStatus.missingDependency,
        extraInfo: OcptSyncMergeFailure(error: error, stackTrace: stackTrace),
      );
    }

    return result;
  }

  /// Get [stamp] with its value in the form this build stores it: an earlier build writes a
  /// calendar day as its local midnight with its offset, which is brought to the day it names
  /// before it is compared with anything or written (ADR 0048).
  OcptFieldStamp _inStoredForm(OcptFieldStamp stamp) {
    final value = ocptCanonicalRawValue(stamp.tableName, stamp.columnName, stamp.value);

    return identical(value, stamp.value)
        ? stamp
        : OcptFieldStamp(
            tableName: stamp.tableName,
            rowId: stamp.rowId,
            columnName: stamp.columnName,
            value: value,
            version: stamp.version,
            deviceId: stamp.deviceId,
          );
  }

  /// Apply every group of [grouped] to [fileDatabase] in one transaction, and give what they
  /// touched. Throws [_OcptMergeRefusal] when a group names an unknown table or column, which rolls
  /// the transaction back.
  ///
  /// **In two phases.** The generic groups come first, every row of every table, `scenes`, the
  /// rows naming them and the revisions of a text included; the texts and what is derived from them
  /// come last. A merged text reconciles the scene index, the cast and the breakdown against the
  /// rows of the replica that wrote it, which must therefore already be here: reconciling first
  /// would mint a second copy of each. A screenplay is derived once its text was merged, or when
  /// only its scenes were sent.
  Future<OcptAppliedChanges> _applyGroups({
    required OcptProjectDatabase fileDatabase,
    required OcptChangeset changeset,
    required Map<(String tableName, String rowId), List<OcptFieldStamp>> grouped,
    required Map<String, TableInfo<Table, Object?>> tablesByName,
  }) => fileDatabase.transaction(() async {
    await fileDatabase.customStatement('PRAGMA defer_foreign_keys = ON');

    final touchedScreenplayIds = <String>{};
    final touchedTableNames = <String>{};
    final ownDeviceId = await deviceId?.call();
    final before = ownDeviceId == null
        ? const <String, OcptVersionCoverage>{}
        : await _knowledgeBefore(fileDatabase, changeset, ownDeviceId);
    final detector = ownDeviceId == null
        ? null
        : OcptConcurrencyDetector(
            database: fileDatabase,
            ownDeviceId: ownDeviceId,
            changeset: changeset,
            before: before,
            ownQuietKind: (version) => OcptKnowledgeOps.quietKind(
              database: fileDatabase,
              deviceId: ownDeviceId,
              version: version,
            ),
            tablesByName: tablesByName,
          );
    final erasedBefore = ownDeviceId == null
        ? const <String>[]
        : await OcptErasureScrub.erasedIdsOf(fileDatabase);
    final ownVersionBefore = ownDeviceId == null
        ? 0
        : await _highestOwnVersion(fileDatabase, ownDeviceId);
    final revisionsTableName = fileDatabase.ocptScreenplayRevisionsTable.actualTableName;
    final scenesTableName = fileDatabase.ocptScenesTable.actualTableName;

    for (final group in grouped.entries) {
      final MapEntry(key: (tableName, rowId), value: incomingStamps) = group;
      if (ocptLocalTombstonedTables.contains(tableName)) {
        // A table an older build synchronised and this one keeps to itself: what it sent is its
        // own copy of something this replica has too.
        continue;
      }

      final table = tablesByName[tableName];
      if (table == null) {
        // Every stamp inside a changeset was itself built off `ocptSynchronisedTables`
        // (`OcptChangesetService.pushLocalEdits`), so this means the sender and this replica
        // disagree about which tables are synchronised — a protocol-level bug worth failing
        // loudly on rather than silently dropping the edit.
        logger.e("An incoming changeset names table '$tableName', unknown to this replica");
        throw _OcptMergeRefusal(
          status: OcptMergeStatus.unknownTable,
          message: "Table '$tableName' is not part of the synchronised table set",
        );
      }

      if (_namesAnotherRow(table: table, rowId: rowId, incoming: incomingStamps)) {
        // Dropped rather than refused: a refusal would hold back every later changeset of its
        // writer on every member.
        logger.w(
          "An incoming changeset writes a row of table '$tableName' under another row's id: what "
          "it carries for that row is dropped",
        );
        continue;
      }

      await _applyRowGroup(
        database: fileDatabase,
        table: table,
        rowId: rowId,
        incoming: incomingStamps,
        detector: detector,
        ownDeviceId: ownDeviceId,
      );
      touchedTableNames.add(tableName);

      final screenplayId = tableName == revisionsTableName || tableName == scenesTableName
          ? await _screenplayIdOfRow(database: fileDatabase, tableName: tableName, rowId: rowId)
          : null;
      if (screenplayId != null) {
        touchedScreenplayIds.add(screenplayId);
      }
    }

    final mergeService = screenplayMergeService;
    if (mergeService != null &&
        ownDeviceId != null &&
        touchedTableNames.any(ocptSceneNamingTables.contains)) {
      // Rows written under a scene another replica folded away follow the survivor, and shots
      // under a scene it cut from the text are detached, before the texts are derived.
      final stamps = await OcptRowStampService.seed(database: fileDatabase, deviceId: ownDeviceId);
      await mergeService.screenplayService.followFoldsAndDetach(
        database: fileDatabase,
        stamps: stamps,
      );
      await stamps.flush(fileDatabase);
    }
    final derived = mergeService == null
        ? const <String>{}
        : await _mergeTextsAndDerive(
            mergeService: mergeService,
            database: fileDatabase,
            touchedScreenplayIds: touchedScreenplayIds,
          );

    if (ownDeviceId != null) {
      final settled = await detector!.settle();
      if (settled > 0) {
        touchedTableNames.add(fileDatabase.ocptSyncConflictsTable.actualTableName);
      }
      if (touchedTableNames.any(const {'role_candidates', 'roles'}.contains)) {
        final stamps = await OcptRowStampService.seed(
          database: fileDatabase,
          deviceId: ownDeviceId,
        );
        if (await OcptCastDisagreementOps.record(database: fileDatabase, stamps: stamps) > 0) {
          touchedTableNames.add(fileDatabase.ocptSyncConflictsTable.actualTableName);
        }
        await stamps.flush(fileDatabase);
      }
      // Only a changeset that touches what an erasure concerns can bring an erased person back.
      // The parked payloads were stripped when they were parked: they are read again for a person
      // this changeset newly says is erased only, and a conflict is a candidate when it came with
      // the changeset or was written for it, unless a new fact asks for all of them.
      if (touchedTableNames.any(OcptErasureScrub.touchingTables.contains) &&
          await _hasErasure(fileDatabase)) {
        final newFacts = {
          for (final id in await OcptErasureScrub.erasedIdsOf(fileDatabase))
            if (!erasedBefore.contains(id)) id,
        };
        final scope = newFacts.isNotEmpty
            ? OcptScrubScope(parkedErasedIds: newFacts)
            : OcptScrubScope(
                parkedErasedIds: const {},
                conflictIds: {
                  ..._rowIdsOf(changeset, 'sync_conflicts'),
                  ...detector.recordedConflictIds,
                },
                decisionIds: _rowIdsOf(changeset, 'sync_conflict_decisions'),
              );
        if (await OcptErasureScrub.scrub(
              database: fileDatabase,
              ownDeviceId: ownDeviceId,
              scope: scope,
            ) >
            0) {
          touchedTableNames.addAll(OcptErasureScrub.touchingTables);
        }
      }
      await _recordKnowledge(
        database: fileDatabase,
        changeset: changeset,
        ownDeviceId: ownDeviceId,
        before: before,
      );
      await _recordEngineTicks(
        database: fileDatabase,
        ownDeviceId: ownDeviceId,
        versionBefore: ownVersionBefore,
        incoming: {
          for (final stamp in changeset.fieldStamps)
            if (stamp.deviceId == ownDeviceId && stamp.version != ocptFloorStampVersion)
              stamp.version,
        },
      );
    }

    return OcptAppliedChanges(
      tableNames: {...touchedTableNames, if (derived.isNotEmpty) ...ocptDerivedTableNames},
      screenplayIds: derived,
    );
  });

  /// Get what this replica had applied of each device before [changeset], seeding the knowledge
  /// of the writer from the stamps the file holds when it has none (a file copied from a replica
  /// that had applied it).
  Future<Map<String, OcptVersionCoverage>> _knowledgeBefore(
    OcptProjectDatabase database,
    OcptChangeset changeset,
    String ownDeviceId,
  ) async {
    final known = await OcptKnowledgeOps.load(database);
    for (final writer in {for (final stamp in changeset.fieldStamps) stamp.deviceId}) {
      if (writer != ownDeviceId && !known.containsKey(writer)) {
        final seeded = await OcptKnowledgeOps.seedDevice(database: database, deviceId: writer);
        if (seeded != null) {
          known[writer] = seeded;
        }
      }
    }

    return known;
  }

  /// Get the ids of the rows of [tableName] that [changeset] carries a stamp of.
  Set<String> _rowIdsOf(OcptChangeset changeset, String tableName) => {
    for (final stamp in changeset.fieldStamps)
      if (stamp.tableName == tableName) stamp.rowId,
  };

  /// Tell whether a person was erased in [database].
  Future<bool> _hasErasure(OcptProjectDatabase database) async =>
      (await database.customSelect('SELECT 1 FROM person_erasures LIMIT 1').get()).isNotEmpty;

  /// Get the highest version of the stamps [ownDeviceId] wrote, 0 when none.
  Future<int> _highestOwnVersion(OcptProjectDatabase database, String ownDeviceId) async {
    final row = await database
        .customSelect(
          'SELECT MAX(version) AS highest FROM row_field_versions WHERE device_id = ?',
          variables: [Variable<String>(ownDeviceId)],
        )
        .getSingle();

    return row.read<int?>('highest') ?? 0;
  }

  /// Record that the writes of the device that wrote [changeset] are applied, in the range the
  /// changeset covers: above the version it says it starts at, up to the highest it carries. A
  /// changeset that does not say where it starts covers each version it carries, and no other.
  Future<void> _recordKnowledge({
    required OcptProjectDatabase database,
    required OcptChangeset changeset,
    required String ownDeviceId,
    required Map<String, OcptVersionCoverage> before,
  }) async {
    final versionsByDevice = <String, Set<int>>{};
    for (final stamp in changeset.fieldStamps) {
      // A floor stamp is no write of its device: nothing of it is known or unknown.
      if (stamp.deviceId != ownDeviceId && stamp.version != ocptFloorStampVersion) {
        versionsByDevice.putIfAbsent(stamp.deviceId, () => {}).add(stamp.version);
      }
    }

    final isOneWriter = versionsByDevice.length == 1;
    for (final MapEntry(key: writer, value: versions) in versionsByDevice.entries) {
      final highest = versions.reduce((a, b) => a > b ? a : b);
      final since = isOneWriter ? changeset.sinceVersion : null;
      var current = before[writer];
      if (since != null && since < highest) {
        await OcptKnowledgeOps.record(
          database: database,
          deviceId: writer,
          from: since,
          to: highest,
          current: current,
        );
      } else {
        for (final version in versions.toList()..sort()) {
          await OcptKnowledgeOps.record(
            database: database,
            deviceId: writer,
            from: version - 1,
            to: version,
            current: current,
          );
          current = (current ?? OcptVersionCoverage.empty).add(from: version - 1, to: version);
        }
      }
    }
  }

  /// Record as engine ticks the versions this replica stamped while applying the changeset: what
  /// it derived, the conflicts it recorded and what it scrubbed were no person's edit. The stamps
  /// of the changeset itself, when it is an echo of this replica's own, are [incoming] and are not.
  Future<void> _recordEngineTicks({
    required OcptProjectDatabase database,
    required String ownDeviceId,
    required int versionBefore,
    required Set<int> incoming,
  }) async {
    if (await _highestOwnVersion(database, ownDeviceId) <= versionBefore) {
      return;
    }

    final rows = await database
        .customSelect(
          'SELECT DISTINCT version FROM row_field_versions WHERE device_id = ? AND version > ?',
          variables: [Variable<String>(ownDeviceId), Variable<int>(versionBefore)],
        )
        .get();
    for (final row in rows) {
      final version = row.read<int>('version');
      if (!incoming.contains(version)) {
        await OcptKnowledgeOps.recordQuietTick(
          database: database,
          deviceId: ownDeviceId,
          version: version,
          kind: OcptQuietTickKind.engine,
        );
      }
    }
  }

  /// Merge the text of every screenplay of [touchedScreenplayIds] from its revisions, and derive
  /// what depends on the text of the ones whose merge did not write one. Answers the screenplays
  /// whose text or derived data were rewritten, and throws [_OcptMergeRefusal] when a step fails,
  /// which rolls the changeset back.
  Future<Set<String>> _mergeTextsAndDerive({
    required OcptScreenplayMergeService mergeService,
    required OcptProjectDatabase database,
    required Set<String> touchedScreenplayIds,
  }) async {
    final rewritten = <String>{};
    for (final screenplayId in touchedScreenplayIds) {
      final merged = await mergeService.mergeScreenplay(
        fileDatabase: database,
        screenplayId: screenplayId,
      );
      if (merged.isError) {
        // Thrown for the transaction to roll back what the changeset had already applied.
        throw _OcptMergeRefusal.databaseFailure(merged);
      }

      switch (merged.value) {
        case OcptScreenplayMergeOutcome.waiting:
          // Thrown for the transaction to roll back: the changeset is parked and tried again once
          // the revision it waits for has arrived.
          throw _OcptMergeRefusal(
            status: OcptMergeStatus.missingDependency,
            message: "A revision of a screenplay waits for one that has not arrived",
          );
        case OcptScreenplayMergeOutcome.written:
          // A merge that wrote a text has derived everything already.
          rewritten.add(screenplayId);
          continue;
        case OcptScreenplayMergeOutcome.unchanged || null:
          break;
      }

      final derived = await mergeService.deriveFromCurrentText(
        fileDatabase: database,
        screenplayId: screenplayId,
      );
      if (!derived.status.isSuccess) {
        throw _OcptMergeRefusal(
          status: OcptMergeStatus.databaseError,
          message: "The derivation of a screenplay's data failed",
        );
      }

      rewritten.add(screenplayId);
    }

    return rewritten;
  }

  /// Get the screenplay the row [rowId] of [tableName] (a `scenes` or `screenplay_revisions` row)
  /// belongs to, or null when this replica holds no such row.
  Future<String?> _screenplayIdOfRow({
    required OcptProjectDatabase database,
    required String tableName,
    required String rowId,
  }) async {
    final row = await database
        .customSelect(
          'SELECT screenplay_id FROM "$tableName" WHERE id = ?',
          variables: [Variable<String>(rowId)],
        )
        .getSingleOrNull();

    return row?.read<String>('screenplay_id');
  }

  /// Tell whether [incoming], the stamps of the group of [table] named [rowId], carries a value of
  /// a primary key column that is not that column's part of [rowId]. The row is written under the
  /// values its columns carry and its stamps under [rowId], and a changeset states both itself:
  /// such a group would write one row under the stamps of another. A group carrying only some of
  /// the key columns, or none, is judged on those it carries.
  bool _namesAnotherRow({
    required TableInfo<Table, Object?> table,
    required String rowId,
    required List<OcptFieldStamp> incoming,
  }) {
    final keyColumns = [for (final column in table.$primaryKey) ocptDartFieldName(column.name)];
    final keyParts = ocptRowStampKeyParts(rowId, keyColumns.length);

    return incoming.any((stamp) {
      final index = keyColumns.indexOf(stamp.columnName);

      return index >= 0 && (index >= keyParts.length || stamp.value != keyParts[index]);
    });
  }

  /// Apply every incoming stamp of one `(tableName, rowId)` group, each column through the
  /// [ocptIncomingStampWins] overlay.
  ///
  /// A stamp naming a column local to each replica (`ocptSynchronisedLocalColumns`) is dropped:
  /// nothing stamps such a column, so a sender that did is not following the rule, and what this
  /// replica holds there is its own — the text of a screenplay an older build still stamped
  /// included.
  Future<void> _applyRowGroup({
    required OcptProjectDatabase database,
    required TableInfo<Table, Object?> table,
    required String rowId,
    required List<OcptFieldStamp> incoming,
    required OcptConcurrencyDetector? detector,
    required String? ownDeviceId,
  }) async {
    final genericIncoming = [
      for (final stamp in incoming)
        if (!ocptIsLocalColumn(table.actualTableName, stamp.columnName)) stamp,
    ];
    if (genericIncoming.isEmpty) {
      return;
    }

    final localStamps = await _localStamps(
      database: database,
      tableName: table.actualTableName,
      rowId: rowId,
    );

    await detector?.observe(
      table: table,
      rowId: rowId,
      incoming: genericIncoming,
      allLocalStamps: localStamps,
    );

    // The floors of a row are the creator's whose `id` stamp wins: two creations whose ids met
    // apart, the loser's floors never leave its device, so the floors cannot be settled by the
    // devices alone, or the replicas would keep different ones for ever.
    final incomingId = genericIncoming.where((stamp) => stamp.columnName == _idColumn).firstOrNull;
    final localId = localStamps[_idColumn];
    var idWinnerDevice = localId?.deviceId;
    if (incomingId != null &&
        ocptIncomingStampWins(
          incomingVersion: incomingId.version,
          incomingDeviceId: incomingId.deviceId,
          localVersion: localId?.version,
          localDeviceId: localId?.deviceId,
        )) {
      idWinnerDevice = incomingId.deviceId;
    }

    bool wins(OcptFieldStamp stamp) {
      final local = localStamps[stamp.columnName];
      if (stamp.version == ocptFloorStampVersion &&
          local != null &&
          local.version == ocptFloorStampVersion &&
          idWinnerDevice != null) {
        return stamp.deviceId == idWinnerDevice && local.deviceId != idWinnerDevice;
      }

      return ocptIncomingStampWins(
        incomingVersion: stamp.version,
        incomingDeviceId: stamp.deviceId,
        localVersion: local?.version,
        localDeviceId: local?.deviceId,
      );
    }

    final genericWinners = [
      for (final stamp in genericIncoming)
        if (wins(stamp)) stamp,
    ];

    if (genericWinners.isNotEmpty) {
      await _applyGenericWinners(
        database: database,
        table: table,
        rowId: rowId,
        winners: await _withoutClaimedAddresses(
          database: database,
          table: table,
          rowId: rowId,
          winners: genericWinners,
          pathAuthor: localStamps[database.ocptAssetsTable.path.name]?.deviceId,
          ownDeviceId: ownDeviceId,
        ),
      );
    }
  }

  /// Get [winners] with no path where one of them brings an `assets.path` that is an address and
  /// claims [ownDeviceId] as its author (ADR 0046): this device is the only one an address of its
  /// own is followed for, and a changeset states its authors itself. The stamp is kept, its value
  /// emptied. The address the row already holds, stamped as this device's, is its own coming back.
  Future<List<OcptFieldStamp>> _withoutClaimedAddresses({
    required OcptProjectDatabase database,
    required TableInfo<Table, Object?> table,
    required String rowId,
    required List<OcptFieldStamp> winners,
    required String? pathAuthor,
    required String? ownDeviceId,
  }) async {
    final path = database.ocptAssetsTable.path.name;
    bool isClaimed(OcptFieldStamp stamp) =>
        stamp.columnName == path &&
        stamp.deviceId == ownDeviceId &&
        switch (stamp.value) {
          final String value => ocptIsReferencedAssetPath(value),
          _ => false,
        };

    if (table.actualTableName != database.ocptAssetsTable.actualTableName ||
        !winners.any(isClaimed)) {
      return winners;
    }

    final held = (await _readCurrentRow(database: database, table: table, rowId: rowId))?[path];
    final isOwnAlready = pathAuthor == null || pathAuthor == ownDeviceId;

    return [
      for (final stamp in winners)
        if (isClaimed(stamp) && !(isOwnAlready && stamp.value == held))
          OcptFieldStamp(
            tableName: stamp.tableName,
            rowId: stamp.rowId,
            columnName: stamp.columnName,
            value: '',
            version: stamp.version,
            deviceId: stamp.deviceId,
          )
        else
          stamp,
    ];
  }

  /// Overlay [winners] onto [table]'s row [rowId] in [database] and advance `row_field_versions`
  /// for exactly those columns — the generic per-column resolution every synchronised column goes
  /// through.
  Future<void> _applyGenericWinners({
    required OcptProjectDatabase database,
    required TableInfo<Table, Object?> table,
    required String rowId,
    required List<OcptFieldStamp> winners,
  }) async {
    final currentRow = await _readCurrentRow(database: database, table: table, rowId: rowId);
    final merged = currentRow == null ? <String, Object?>{} : Map<String, Object?>.of(currentRow);

    final columnsByDartName = {
      for (final column in table.$columns) ocptDartFieldName(column.name): column,
    };

    for (final winner in winners) {
      final column = columnsByDartName[winner.columnName];
      if (column == null) {
        // Every incoming stamp names a column of the very table it was generated from
        // (`OcptChangesetService.pushLocalEdits`), so this would mean the sender and this
        // replica's own schema have drifted apart — a bug worth failing loudly on rather than
        // silently dropping the edit.
        throw _OcptMergeRefusal(
          status: OcptMergeStatus.unknownColumn,
          message:
              "An incoming changeset stamps column '${winner.columnName}' of "
              "'${table.actualTableName}', "
              "which no column of that table maps to",
        );
      }

      merged[column.name] = winner.value;
    }

    await _upsertWholeRow(database: database, table: table, merged: merged);

    await database.batch(
      (batch) => batch.insertAllOnConflictUpdate(database.ocptRowFieldVersionsTable, [
        for (final winner in winners)
          OcptRowFieldVersionsTableCompanion.insert(
            targetTableName: table.actualTableName,
            rowId: rowId,
            columnName: winner.columnName,
            version: winner.version,
            deviceId: winner.deviceId,
          ),
      ]),
    );
  }

  /// Get every local `row_field_versions` stamp already recorded for [tableName]'s row [rowId],
  /// keyed
  /// by its own `columnName` — what [_applyRowGroup] compares each incoming stamp against.
  Future<Map<String, OcptRowFieldVersionRow>> _localStamps({
    required OcptProjectDatabase database,
    required String tableName,
    required String rowId,
  }) async {
    final rows = await (database.select(
      database.ocptRowFieldVersionsTable,
    )..where((table) => table.targetTableName.equals(tableName) & table.rowId.equals(rowId))).get();

    return {for (final row in rows) row.columnName: row};
  }

  /// Write [merged] — a complete row of [table], keyed by its columns' own SQL names, each value
  /// already the raw SQL cell value `OcptFieldStamp` itself carries (see its own doc comment) —
  /// back through a raw, parametrised `INSERT ... ON CONFLICT DO UPDATE`, naming every column by
  /// its own SQL name and its own primary key for the `ON CONFLICT` target: the generic upsert this
  /// merge needs for a table it only knows as a bare [TableInfo].
  ///
  /// A typed `Insertable`/`insertOnConflictUpdate` cannot do this generically: each generated table
  /// class overrides `validateIntegrity` (and `into()`'s own dispatch) against its **own** row
  /// type, fixed at build time, never the type this method was handed [table] as — so an
  /// `Insertable` built against the erased `TableInfo<Table, Object?>` this merge iterates over is
  /// rejected at runtime the moment drift's own generated code asks it for the concrete row type
  /// back. `GeneratedDatabase.customInsert` has no such row type to satisfy: it binds [Variable]s
  /// to `?` placeholders positionally and leaves interpreting them to SQLite itself, which is
  /// exactly the level this merge can stay generic at — and since every value is already the exact
  /// raw SQL primitive the column holds, a bare `Variable<Object>` is all a placeholder ever needs:
  /// drift's own `SqlTypes.mapToSqlVariable` dispatches on the value's own runtime type, not on a
  /// [Variable]'s static type argument, so an `int`, a `double`, a `String` (an enum's `toSql`
  /// output and a `storeDateTimeAsText` timestamp alike), a `Uint8List` or `null` all bind exactly
  /// as they already stand — with no per-`DriftSqlType` dispatch of this merge's own to keep in
  /// step with the schema.
  Future<void> _upsertWholeRow({
    required OcptProjectDatabase database,
    required TableInfo<Table, Object?> table,
    required Map<String, Object?> merged,
  }) async {
    final columns = table.$columns;
    final localDefaults = ocptSynchronisedLocalColumns[table.actualTableName] ?? const {};
    // A row this replica receives for the first time starts a local column at its default, which
    // the derivation closing the transaction then recomputes.
    final variables = [
      for (final column in columns)
        Variable<Object>(merged[column.name] ?? localDefaults[column.name]),
    ];

    final columnNames = [for (final column in columns) '"${column.name}"'];
    final primaryKeyNames = table.$primaryKey.map((column) => column.name).toSet();
    final updateAssignments = [
      for (final column in columns)
        if (!primaryKeyNames.contains(column.name) && !localDefaults.containsKey(column.name))
          '"${column.name}" = excluded."${column.name}"',
    ];

    final conflictAction = updateAssignments.isEmpty
        ? 'DO NOTHING'
        : 'DO UPDATE SET ${updateAssignments.join(', ')}';

    await database.customInsert(
      'INSERT INTO "${table.actualTableName}" (${columnNames.join(', ')}) '
      'VALUES (${columns.map((_) => '?').join(', ')}) '
      'ON CONFLICT (${primaryKeyNames.map((name) => '"$name"').join(', ')}) $conflictAction',
      variables: variables,
      updates: {table},
    );
  }

  /// Get [table]'s current row named [rowId], as its own raw SQL cell values keyed by SQL column
  /// name
  /// (see `OcptChangesetService`'s own reader for why this reads raw rather than through a drift
  /// data class's `toJson()`), or `null` when this replica has never seen that row before — unlike
  /// `OcptChangesetService`'s own reader, a missing row is the ordinary case here, not a bug: it is
  /// exactly what a brand-new row inserted on another replica looks like on this one, the first
  /// time its changeset arrives.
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

    return row?.data;
  }

  /// {@macro act_life_cycle.MixinWithLifeCycleDispose.disposeLifeCycle}
  ///
  /// Disposes the services this one owns, in the reverse order they were initialised.
  @override
  Future<void> disposeLifeCycle() async {
    await screenplayMergeService?.disposeLifeCycle();

    return super.disposeLifeCycle();
  }
}
