// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/ocpt_database_result_abort.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_screenplay_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_groups.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_passage.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_resolution_record.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_revision_ids.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_status.dart';

/// Reads the conflicts the merges set aside (`sync_conflicts`), writes the decisions about them,
/// and retires the old ones.
///
/// A decision is the one synchronised column of the conflict row (`resolution_record`), written
/// whole; the text it changes goes through the ordinary save path of the screenplay
/// ([OcptScreenplayService.saveScreenplayText]), so it is an edit like any other: sealed into the
/// history at the next push, and merged with whatever another replica did meanwhile. Two decisions
/// made apart are settled by `ocptMergeConflictRecords` when they meet (`OcptMergeService`), not
/// here.
class OcptConflictService extends AbsOcptService {
  /// How long a resolved conflict stays readable before it is tombstoned.
  static const resolvedRetention = Duration(days: 30);

  /// The screenplay service whose save path a decision writes its text through.
  ///
  /// Borrowed from the projects manager, which owns and disposes it.
  final OcptScreenplayService screenplayService;

  /// Resolves the device id this replica's own writes are stamped with.
  final OcptDeviceIdGetter deviceId;

  /// Class constructor
  const OcptConflictService({
    required super.logger,
    required this.screenplayService,
    required this.deviceId,
  });

  /// Load every conflict of [fileDatabase] that is not tombstoned, grouped into cards (see
  /// `ocptGroupConflicts`), oldest first.
  @useResult
  Future<OcptDatabaseResult<List<OcptConflictGroup>>> loadGroups({
    required OcptProjectDatabase fileDatabase,
  }) => guardResult("loadGroups", () async {
    final rows = await (fileDatabase.select(
      fileDatabase.ocptSyncConflictsTable,
    )..where((table) => table.isDeleted.not())).get();
    if (rows.isEmpty) {
      return const <OcptConflictGroup>[];
    }

    final screenplayIds = {for (final row in rows) row.screenplayId};
    final screenplays = await (fileDatabase.select(
      fileDatabase.ocptScreenplaysTable,
    )..where((table) => table.id.isIn(screenplayIds) & table.isDeleted.not())).get();

    final scenes = await (fileDatabase.select(
      fileDatabase.ocptScenesTable,
    )..where((table) => table.screenplayId.isIn(screenplayIds) & table.isDeleted.not())).get();

    return ocptGroupConflicts(
      rows: rows,
      screenplayTexts: {
        for (final screenplay in screenplays) screenplay.id: screenplay.fountainText,
      },
      scenes: {
        for (final id in screenplayIds)
          id: [
            for (final scene in scenes)
              if (scene.screenplayId == id) scene,
          ],
      },
    );
  });

  /// Load the device that wrote the latest screenplay revision not written by [ownDeviceId], or
  /// the empty string when there is none: who a text another replica changed is credited to.
  @useResult
  Future<OcptDatabaseResult<String>> loadLatestForeignAuthor({
    required OcptProjectDatabase fileDatabase,
    required String ownDeviceId,
  }) => guardResult("loadLatestForeignAuthor", () async {
    final table = fileDatabase.ocptScreenplayRevisionsTable;
    final row =
        await (fileDatabase.select(table)
              ..where(
                (revision) =>
                    revision.isDeleted.not() &
                    revision.authorDeviceId.isNotValue(ownDeviceId) &
                    revision.authorDeviceId.isNotValue(''),
              )
              ..orderBy([(revision) => OrderingTerm.desc(revision.authorVersion)])
              ..limit(1))
            .getSingleOrNull();

    return row?.authorDeviceId ?? '';
  });

  /// Write the decision [choice] about [group] in [database]: change the text of its screenplay as
  /// the decision requires, then record the decision on every row of the card.
  ///
  /// - [OcptConflictChoice.keep] leaves the text.
  /// - [OcptConflictChoice.takeOther] puts the version set aside where the one that stayed is
  ///   (found by its text and its context, the line being only a hint), or, for a whole text,
  ///   replaces the text. Answers [OcptConflictResolveOutcome.passageNotFound] and writes nothing
  ///   when the passage cannot be found.
  /// - [OcptConflictChoice.edit] puts [editedText] there instead; a passage that cannot be found
  ///   any more leaves the text alone and only records the result
  ///   ([OcptConflictResolveOutcome.resolvedWithoutPlacing]).
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<OcptConflictResolveOutcome>> resolve({
    required OcptProjectDatabase database,
    required OcptConflictGroup group,
    required OcptConflictChoice choice,
    String? editedText,
    DateTime? now,
  }) => guardResult("resolve", () async {
    if (database.refusesUserWrite("resolveConflict")) {
      return OcptConflictResolveOutcome.readOnly;
    }
    if (choice == OcptConflictChoice.reopened ||
        (choice == OcptConflictChoice.edit && (editedText == null || group.isFullText))) {
      return OcptConflictResolveOutcome.nothingToResolve;
    }

    return database.transaction(() async {
      final rows = await (database.select(
        database.ocptSyncConflictsTable,
      )..where((table) => table.id.isIn(group.rowIds) & table.isDeleted.not())).get();
      if (rows.isEmpty) {
        return OcptConflictResolveOutcome.nothingToResolve;
      }

      final screenplay =
          await (database.select(database.ocptScreenplaysTable)
                ..where((table) => table.id.equals(group.screenplayId) & table.isDeleted.not()))
              .getSingleOrNull();
      var outcome = OcptConflictResolveOutcome.resolved;
      String? newText;
      final replacement = choice == OcptConflictChoice.takeOther ? group.loserText : editedText;
      if (screenplay != null && replacement != null) {
        if (group.isFullText) {
          newText = replacement;
        } else {
          final span = _locate(rows, screenplay.fountainText);
          if (span == null) {
            if (choice == OcptConflictChoice.takeOther) {
              return OcptConflictResolveOutcome.passageNotFound;
            }

            outcome = OcptConflictResolveOutcome.resolvedWithoutPlacing;
          } else {
            newText = ocptReplacePassage(
              text: screenplay.fountainText,
              span: span,
              replacement: replacement,
            );
          }
        }
      }

      if (newText != null && newText != screenplay!.fountainText) {
        await screenplayService
            .saveScreenplayText(
              database: database,
              screenplayId: group.screenplayId,
              fountainText: newText,
              snapshotReason: OcptSnapshotReason.merge,
            )
            .valueOrAbort();
      }

      await _writeDecision(
        database: database,
        rows: rows,
        group: group,
        choice: choice,
        editedText: editedText,
        now: now ?? DateTime.now(),
      );

      return outcome;
    });
  });

  /// Tombstone every resolved conflict of [fileDatabase] decided more than [resolvedRetention]
  /// before [now]. Run at the start of a session: the decision of a row is the same on every
  /// replica, so they all tombstone the same rows.
  @useResult
  Future<OcptDatabaseOutcome> purgeResolved({
    required OcptProjectDatabase fileDatabase,
    required DateTime now,
  }) => guardOutcome("purgeResolved", () async {
    final thisDevice = await deviceId();
    await fileDatabase.transaction(() async {
      final rows = await (fileDatabase.select(
        fileDatabase.ocptSyncConflictsTable,
      )..where((table) => table.isDeleted.not() & table.resolutionRecord.isNotNull())).get();
      final limit = now.toUtc().subtract(resolvedRetention).millisecondsSinceEpoch;
      final stale = [
        for (final row in rows)
          if (_isStale(row, limit)) row,
      ];
      if (stale.isEmpty) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: fileDatabase, deviceId: thisDevice);
      for (final row in stale) {
        await OcptRowStampService.writeAndStamp(
          database: fileDatabase,
          table: fileDatabase.ocptSyncConflictsTable,
          rowId: row.id,
          current: row,
          next: row.copyWith(isDeleted: true),
          stamps: stamps,
        );
      }
      await stamps.flush(fileDatabase);
    });
  });

  /// Tell whether [row] was decided before [limitMs] (milliseconds since the epoch).
  bool _isStale(OcptSyncConflictRow row, int limitMs) {
    final record = OcptConflictResolutionRecord.tryParse(row.resolutionRecord);

    return record != null && record.isResolved && record.resolvedAtMs < limitMs;
  }

  /// Find the passage that stayed in [text], through the first of [rows] that finds it.
  OcptPassageSpan? _locate(List<OcptSyncConflictRow> rows, String text) {
    for (final row in rows) {
      final span = ocptLocatePassage(
        text: text,
        passage: row.winnerText,
        contextBefore: row.contextBefore,
        contextAfter: row.contextAfter,
        hintLine: row.startLine,
      );
      if (span != null) {
        return span;
      }
    }

    return null;
  }

  /// Record the decision on every one of [rows], each replacing what it held.
  Future<void> _writeDecision({
    required OcptProjectDatabase database,
    required List<OcptSyncConflictRow> rows,
    required OcptConflictGroup group,
    required OcptConflictChoice choice,
    required String? editedText,
    required DateTime now,
  }) async {
    final thisDevice = await deviceId();
    final stamps = await OcptRowStampService.seed(database: database, deviceId: thisDevice);
    final passage = switch (choice) {
      OcptConflictChoice.keep => group.winnerText,
      OcptConflictChoice.takeOther => group.loserText,
      _ => editedText ?? '',
    };

    for (final row in rows) {
      final record = OcptConflictResolutionRecord.decide(
        replaces: OcptConflictResolutionRecord.tryParse(row.resolutionRecord),
        choice: choice,
        outcomeDigest: ocptTextDigest(passage),
        resolvedText: choice == OcptConflictChoice.edit ? passage : '',
        deviceId: thisDevice,
        resolvedAt: now,
      );
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptSyncConflictsTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(
          resolutionRecord: Value(record.encode()),
          status: OcptSyncConflictStatus.resolved,
        ),
        stamps: stamps,
      );
    }
    await stamps.flush(database);
  }
}
