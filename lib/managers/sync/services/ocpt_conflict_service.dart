// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/ocpt_database_result_abort.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_screenplay_lineage.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_screenplay_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_conflict_group_refused.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_field_conflict_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_object_place_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_project_info_table.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_decisions.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_groups.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_passage.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_conflict_keys.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_revision_ids.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict_card.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:uuid/uuid.dart';

/// Thrown inside [OcptConflictService.resolveFieldCard]'s transaction by a row that could not be
/// decided, to roll back the rows decided before it.
class _OcptCardNotResolved implements Exception {
  /// What the row answered.
  final OcptConflictResolveOutcome outcome;

  /// Class constructor
  const _OcptCardNotResolved(this.outcome);
}

/// Reads the conflicts the merges set aside (`sync_conflicts`) and the decisions about them
/// (`sync_conflict_decisions`), and writes new decisions.
///
/// A decision is an immutable row; where a conflict stands is derived from the rows
/// (`ocptConflictVerdict`), never stored, so there is nothing to merge when two replicas decide
/// apart. The text a decision changes goes through the ordinary save of the screenplay
/// ([OcptScreenplayService.saveScreenplayText]), and a revision is **always** sealed over the
/// leaves of the history (with an empty delta for a decision that leaves the text alone), so that
/// a later stale save merges against it instead of recomputing the passage under a new id.
class OcptConflictService extends AbsOcptService {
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

  /// Load every conflict of [fileDatabase] that is not tombstoned, grouped into cards in the order
  /// of the script (see `ocptGroupConflicts`); [now] defaults to the present.
  @useResult
  Future<OcptDatabaseResult<List<OcptConflictGroup>>> loadGroups({
    required OcptProjectDatabase fileDatabase,
    DateTime? now,
  }) => guardResult("loadGroups", () async {
    final rows = await (fileDatabase.select(
      fileDatabase.ocptSyncConflictsTable,
    )..where((table) => table.isDeleted.not())).get();
    if (rows.isEmpty) {
      return const <OcptConflictGroup>[];
    }

    final decisionRows = await (fileDatabase.select(
      fileDatabase.ocptSyncConflictDecisionsTable,
    )..where((table) => table.isDeleted.not())).get();
    final screenplays =
        await (fileDatabase.select(fileDatabase.ocptScreenplaysTable)
              ..where((table) => table.isDeleted.not())
              ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
            .get();
    final screenplayIds = {for (final screenplay in screenplays) screenplay.id};
    final scenes = await (fileDatabase.select(
      fileDatabase.ocptScenesTable,
    )..where((table) => table.isDeleted.not())).get();

    return ocptGroupConflicts(
      rows: [
        for (final row in rows)
          if (screenplayIds.contains(row.screenplayId)) row,
      ],
      decisions: [for (final row in decisionRows) ?decisionOf(row)],
      screenplayTexts: {
        for (final screenplay in screenplays) screenplay.id: screenplay.fountainText,
      },
      now: now ?? DateTime.now(),
      scenes: {
        for (final id in screenplayIds)
          id: [
            for (final scene in scenes)
              if (scene.screenplayId == id) scene,
          ],
      },
      screenplayOrder: {for (var i = 0; i < screenplays.length; i++) screenplays[i].id: i},
      episodeNames: screenplays.length > 1
          ? {for (final screenplay in screenplays) screenplay.id: screenplay.title}
          : const {},
    );
  });

  /// Load, for each screenplay of [fileDatabase], the device that wrote its latest revision not
  /// written by [ownDeviceId]: who a text another replica changed is credited to. A screenplay
  /// nobody else wrote is left out.
  @useResult
  Future<OcptDatabaseResult<Map<String, String>>> loadLatestForeignAuthors({
    required OcptProjectDatabase fileDatabase,
    required String ownDeviceId,
  }) => guardResult("loadLatestForeignAuthors", () async {
    final rows = await fileDatabase
        .customSelect(
          'SELECT r.screenplay_id AS screenplay_id, r.author_device_id AS author '
          'FROM screenplay_revisions r WHERE r.is_deleted = 0 AND r.author_device_id <> ? '
          "AND r.author_device_id <> '' AND r.author_version = ( "
          'SELECT MAX(o.author_version) FROM screenplay_revisions o WHERE '
          'o.screenplay_id = r.screenplay_id AND o.is_deleted = 0 AND o.author_device_id <> ? '
          "AND o.author_device_id <> '')",
          variables: [Variable<String>(ownDeviceId), Variable<String>(ownDeviceId)],
          readsFrom: {fileDatabase.ocptScreenplayRevisionsTable},
        )
        .get();

    return {for (final row in rows) row.read<String>('screenplay_id'): row.read<String>('author')};
  });

  /// Write the decision [choice] about [group] in [database], in one transaction: change the text
  /// of its screenplay as the decision requires, seal a revision over the leaves of its history
  /// (always, when the project shares its text), and insert the decision, one row per conflict of
  /// the card.
  ///
  /// - [OcptConflictChoice.keep] leaves the text, the version in it staying.
  /// - [OcptConflictChoice.takeOther] puts the other version where the one in the text is (found by
  ///   its text, see `ocptLocatePassage`), or, for a whole text, replaces the text after a safety
  ///   snapshot. Answers [OcptConflictResolveOutcome.passageNotFound] and writes nothing when the
  ///   passage cannot be found.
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
    String? takenDecisionId,
    List<String>? expectedStandingIds,
    DateTime? now,
  }) => guardResult("resolve", () async {
    if (database.refusesUserWrite("resolveConflict")) {
      return OcptConflictResolveOutcome.readOnly;
    }
    if (choice == OcptConflictChoice.edit && (editedText == null || group.isFullText)) {
      return OcptConflictResolveOutcome.nothingToResolve;
    }

    return database.transaction(() async {
      final rows = await (database.select(
        database.ocptSyncConflictsTable,
      )..where((table) => table.id.isIn(group.rowIds) & table.isDeleted.not())).get();
      final screenplay =
          await (database.select(database.ocptScreenplaysTable)
                ..where((table) => table.id.equals(group.screenplayId) & table.isDeleted.not()))
              .getSingleOrNull();
      if (rows.isEmpty || screenplay == null) {
        return OcptConflictResolveOutcome.nothingToResolve;
      }

      final known = [
        for (final row in await (database.select(
          database.ocptSyncConflictDecisionsTable,
        )..where((table) => table.conflictId.isIn(group.rowIds))).get())
          ?decisionOf(row),
      ];
      final text = screenplay.fountainText;
      final verdict = ocptConflictVerdict(
        known,
        isInText: (outcome) => group.isFullText
            ? outcome.outcomeText.isNotEmpty && outcome.outcomeText == text
            : _locate(rows, text, outcome.outcomeText) != null,
      );
      if (expectedStandingIds != null &&
          !_sameIds(expectedStandingIds, [for (final d in verdict.standing) d.id])) {
        return OcptConflictResolveOutcome.changed;
      }

      // The passage in the text, when the card knows which one it is.
      final isOpen = verdict.phase == OcptConflictPhase.open;
      final present = group.isFullText
          ? (isOpen ? text : verdict.located?.outcomeText)
          : (isOpen ? group.winnerText : verdict.located?.outcomeText);
      final others = [
        for (final candidate in verdict.candidates)
          if (candidate != verdict.located) candidate,
      ];
      final other = isOpen
          ? group.loserText
          : (others.where((d) => d.id == takenDecisionId).firstOrNull ?? others.firstOrNull)
                ?.outcomeText;
      final outcomeText = switch (choice) {
        OcptConflictChoice.keep => present,
        OcptConflictChoice.takeOther => other,
        OcptConflictChoice.edit => editedText,
        // The choices about a deleted row belong to `resolveField`.
        OcptConflictChoice.restore || OcptConflictChoice.leaveDeleted => null,
      };
      // Nothing to keep, or nothing to put: and a whole text is never written empty.
      if (outcomeText == null || (group.isFullText && outcomeText.isEmpty)) {
        return choice == OcptConflictChoice.takeOther && !group.isFullText
            ? OcptConflictResolveOutcome.passageNotFound
            : OcptConflictResolveOutcome.nothingToResolve;
      }

      var outcome = OcptConflictResolveOutcome.resolved;
      String? newText;
      String? gapText;
      if (choice != OcptConflictChoice.keep) {
        if (group.isFullText) {
          newText = outcomeText;
        } else {
          final span = present == null ? null : _locate(rows, text, present);
          if (span == null) {
            if (choice == OcptConflictChoice.takeOther) {
              return OcptConflictResolveOutcome.passageNotFound;
            }

            // No version is in the text any more: the lines around the passage may still say
            // where it was, and what stands there is what the result replaces.
            final gap = _locateGap(rows, text);
            if (gap == null) {
              outcome = OcptConflictResolveOutcome.resolvedWithoutPlacing;
            } else {
              gapText = text.split('\n').skip(gap.start).take(gap.length).join('\n');
              newText = ocptReplacePassage(text: text, span: gap, replacement: outcomeText);
            }
          } else {
            newText = ocptReplacePassage(text: text, span: span, replacement: outcomeText);
          }
        }
      }

      if (newText != null && newText != screenplay.fountainText) {
        await screenplayService
            .saveScreenplayText(
              database: database,
              screenplayId: group.screenplayId,
              fountainText: newText,
              snapshotReason: OcptSnapshotReason.merge,
            )
            .valueOrAbort();
      }

      final thisDevice = await deviceId();
      final stamps = await OcptRowStampService.seed(database: database, deviceId: thisDevice);
      final head = await OcptScreenplayLineage.loadHead(
        database: database,
        screenplayId: group.screenplayId,
      );
      final working = newText ?? screenplay.fountainText;
      final sealed = head == null
          ? null
          : await OcptScreenplayLineage.seal(
              database: database,
              screenplayId: group.screenplayId,
              workingText: working,
              stamps: stamps,
              deviceId: thisDevice,
              isForced: true,
            );

      final replaced = OcptScreenplayLineage.joinIds(ocptReplacedIdsFor(known));
      final discarded = group.isFullText
          ? screenplay.fountainText
          : choice == OcptConflictChoice.keep
          ? (other ?? '')
          : (gapText ?? present ?? '');
      for (final row in rows) {
        final decisionId = const Uuid().v4();
        await OcptRowStampService.writeAndStamp(
          database: database,
          table: database.ocptSyncConflictDecisionsTable,
          rowId: decisionId,
          current: null,
          next: OcptSyncConflictDecisionRow(
            id: decisionId,
            conflictId: row.id,
            choice: choice.name,
            outcomeText: outcomeText,
            outcomeDigest: ocptTextDigest(outcomeText),
            discardedText: discarded,
            deviceId: thisDevice,
            decidedAt: (now ?? DateTime.now()).toUtc(),
            revisionId: sealed?.headRevisionIds ?? '',
            replacedIds: replaced,
            writeDeviceId: '',
            writeVersion: 0,
            isDeleted: false,
          ),
          stamps: stamps,
        );
      }
      await stamps.flush(database);

      return outcome;
    });
  });

  /// Load the conflicts about columns and rows of [fileDatabase] (a long text two replicas wrote
  /// apart, an edit that met a delete) and the journal of the short values overwritten
  /// automatically, with the thirty-day display rules; [now] defaults to the present.
  @useResult
  Future<OcptDatabaseResult<OcptFieldConflicts>> loadFieldConflicts({
    required OcptProjectDatabase fileDatabase,
    DateTime? now,
  }) => guardResult(
    "loadFieldConflicts",
    () => OcptFieldConflictOps.load(database: fileDatabase, now: now),
  );

  /// Load a short text that changes whenever what the conflicts show may have changed: the rows of
  /// `sync_conflicts` and of `sync_conflict_decisions` (their number, the latest detection, how
  /// many are tombstones) and the stamps of the rows the conflicts are about, which move whenever
  /// somebody saves a value of one of them. Two reads of the project that answer the same text show
  /// the same cards, so the second is not worth making.
  ///
  /// It is three aggregate queries, whatever the number of conflicts.
  @useResult
  Future<OcptDatabaseResult<String>> loadFingerprint({required OcptProjectDatabase fileDatabase}) =>
      guardResult("loadFingerprint", () async {
        final row = await fileDatabase
            .customSelect(
              'SELECT '
              "(SELECT COUNT(*) || ':' || COALESCE(MAX(detected_at), 0) || ':' || "
              'COALESCE(SUM(is_deleted), 0) FROM sync_conflicts) AS conflicts, '
              "(SELECT COUNT(*) || ':' || COALESCE(SUM(is_deleted), 0) "
              'FROM sync_conflict_decisions) AS decisions, '
              "(SELECT COUNT(*) || ':' || COALESCE(SUM(version), 0) FROM row_field_versions "
              'WHERE row_id IN (SELECT row_id FROM sync_conflicts WHERE is_deleted = 0)) AS stamps',
            )
            .getSingle();

        return '${row.read<String>('conflicts')}/${row.read<String>('decisions')}/'
            '${row.read<String>('stamps')}';
      });

  /// Load what [conflicts] need to be read: where the objects they are about stand, and the
  /// currency of the project.
  @useResult
  Future<OcptDatabaseResult<OcptFieldConflictContext>> loadFieldContext({
    required OcptProjectDatabase fileDatabase,
    required OcptFieldConflicts conflicts,
  }) => guardResult("loadFieldContext", () async {
    final places = await OcptObjectPlaceOps.load(
      database: fileDatabase,
      keys: ocptFieldConflictPlaceKeys(conflicts),
    );
    final info = await fileDatabase.select(fileDatabase.ocptProjectInfoTable).getSingleOrNull();

    return OcptFieldConflictContext(
      places: places,
      currencyCode: info?.currencyCode ?? ocptDefaultCurrencyCode,
    );
  });

  /// Write the decision [choice] about the conflict [conflictId] about a column or a row, in one
  /// transaction (see `OcptFieldConflictOps.resolve`): [OcptConflictChoice.keep] writes only the
  /// decision, [OcptConflictChoice.takeOther] and [OcptConflictChoice.edit] (with [editedValue], a
  /// raw SQL value) write the column first, [OcptConflictChoice.restore] lifts the tombstones of
  /// the deletion and [OcptConflictChoice.leaveDeleted] keeps them. Taking back a value of the
  /// journal is [OcptConflictChoice.takeOther].
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<OcptConflictResolveOutcome>> resolveField({
    required OcptProjectDatabase database,
    required String conflictId,
    required OcptConflictChoice choice,
    Object? editedValue,
    String? takenDecisionId,
    List<String>? expectedStandingIds,
    String? expectedInPlace,
    Set<String> supersededColumns = const {},
    DateTime? now,
  }) => guardResult("resolveField", () async {
    if (database.refusesUserWrite("resolveFieldConflict")) {
      return OcptConflictResolveOutcome.readOnly;
    }

    final thisDevice = await deviceId();

    var outcome = OcptConflictResolveOutcome.nothingToResolve;
    try {
      outcome = await database.transaction(
        () => OcptFieldConflictOps.resolve(
          database: database,
          conflictId: conflictId,
          choice: choice,
          deviceId: thisDevice,
          editedValue: editedValue,
          takenDecisionId: takenDecisionId,
          expectedStandingIds: expectedStandingIds,
          expectedInPlace: expectedInPlace,
          supersededColumns: supersededColumns,
          now: now,
        ),
      );
    } on OcptConflictGroupRefused catch (refusal) {
      outcome = refusal.outcome;
    }

    return outcome;
  });

  /// Write the decision [choice] about the card [card] of a value or an object: one decision for
  /// every row of the card that is open (a chain of merges can leave several), answering the first
  /// outcome that is not [OcptConflictResolveOutcome.resolved].
  ///
  /// [OcptConflictChoice.takeOther] puts the value of the row [takenConflictId] (the newest open
  /// one by default), and, once decisions disagreed, of the decision [takenDecisionId]; the other
  /// open rows are then kept as they stand. [OcptConflictChoice.edit] writes [editedValue] through
  /// the newest open row, keeping the others.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<OcptConflictResolveOutcome>> resolveFieldCard({
    required OcptProjectDatabase database,
    required OcptFieldConflictCard card,
    required OcptConflictChoice choice,
    Object? editedValue,
    String? takenConflictId,
    String? takenDecisionId,
  }) => guardResult("resolveFieldCard", () async {
    final rows = card.openRows;
    if (rows.isEmpty) {
      return OcptConflictResolveOutcome.nothingToResolve;
    }
    if (database.refusesUserWrite("resolveFieldConflict")) {
      return OcptConflictResolveOutcome.readOnly;
    }

    final isWriting = choice == OcptConflictChoice.takeOther || choice == OcptConflictChoice.edit;
    final first = isWriting
        ? (rows.where((row) => row.id == takenConflictId).firstOrNull ?? rows.firstOrNull)
        : null;
    // The rows of a restore go from the oldest to the newest, so that the newest edit is the one
    // that stays in place; the row that writes a value goes first: the others then keep it.
    final ordered = choice == OcptConflictChoice.restore
        ? rows.reversed.toList()
        : [?first, ...rows.where((row) => row != first)];
    // A restore brings back every edit of the card, the newest by version last; a column that a
    // newer edit writes is left to it, so that no value is written only to be replaced.
    final superseded = <String, Set<String>>{
      for (var i = 0; i < ordered.length; i++)
        ordered[i].id: choice == OcptConflictChoice.restore
            ? {for (final newer in ordered.skip(i + 1)) ...newer.editedValues.keys}
            : const <String>{},
    };

    var outcome = OcptConflictResolveOutcome.resolved;
    try {
      // One transaction for the whole card: a row that cannot be decided leaves none written.
      await database.transaction(() async {
        for (final row in ordered) {
          final result = await resolveField(
            database: database,
            conflictId: row.id,
            choice: row == first ? choice : _followingChoice(choice),
            editedValue: editedValue,
            takenDecisionId: row == first ? takenDecisionId : null,
            expectedStandingIds: [for (final decision in row.verdict.standing) decision.id],
            supersededColumns: superseded[row.id] ?? const {},
            // Only the first row is compared with what the person was shown: the ones after it
            // meet the value the first just wrote.
            expectedInPlace:
                row != ordered.first || card.kind == OcptSyncConflictKind.editVersusDelete
                ? null
                : ocptEncodeFieldValue(row.currentValue),
          );
          if (result.isError) {
            // A failure is told as one, and rolls the card back.
            throw StateError('A row of the card could not be decided: ${result.status}');
          }

          final answered = result.value ?? OcptConflictResolveOutcome.nothingToResolve;
          if (answered != OcptConflictResolveOutcome.resolved) {
            throw _OcptCardNotResolved(answered);
          }
        }
      });
    } on _OcptCardNotResolved catch (refusal) {
      outcome = refusal.outcome;
    }

    return outcome;
  });

  /// Get the choice the rows that do not write a value make, once [choice] was made on the row
  /// that does: the rows of an edit or a take keep what is in place, a row choice is made alike.
  OcptConflictChoice _followingChoice(OcptConflictChoice choice) =>
      choice == OcptConflictChoice.takeOther || choice == OcptConflictChoice.edit
      ? OcptConflictChoice.keep
      : choice;

  /// Tell whether the ids [a] and [b] are the same set.
  bool _sameIds(List<String> a, List<String> b) => a.length == b.length && a.toSet().containsAll(b);

  /// Find the passage [present] in [text], through the first of [rows] that finds it.
  OcptPassageSpan? _locate(List<OcptSyncConflictRow> rows, String text, String present) {
    for (final row in rows) {
      final span = ocptLocatePassage(
        text: text,
        passage: present,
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

  /// Find the gap the context of the first of [rows] that has one surrounds in [text].
  OcptPassageSpan? _locateGap(List<OcptSyncConflictRow> rows, String text) {
    for (final row in rows) {
      final span = ocptLocateGap(
        text: text,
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

  /// Read the decision [row] as a model, or null when its choice is one this build does not know
  /// (a newer build's): such a decision is kept in the file and ignored.
  static OcptConflictDecision? decisionOf(OcptSyncConflictDecisionRow row) {
    final choice = OcptConflictChoice.values.asNameMap()[row.choice];
    if (choice == null) {
      return null;
    }

    return OcptConflictDecision(
      id: row.id,
      conflictId: row.conflictId,
      choice: choice,
      outcomeText: row.outcomeText,
      outcomeDigest: row.outcomeDigest,
      discardedText: row.discardedText,
      deviceId: row.deviceId,
      decidedAtMs: row.decidedAt.toUtc().millisecondsSinceEpoch,
      revisionId: row.revisionId,
      replacedIds: OcptScreenplayLineage.splitIds(row.replacedIds),
      writeDeviceId: row.writeDeviceId,
      writeVersion: row.writeVersion,
    );
  }
}
