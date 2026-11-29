// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_screenplay_lineage.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_screenplay_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_frontier_merge.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_revision_graph.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_screenplay_merge_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';

/// The text half of the changeset engine: it seals a screenplay's edits into revisions before they
/// are pushed, and merges the revisions another replica sent into the text this one holds.
///
/// The text of a screenplay is not a column the replicas overwrite one another's: each holds its
/// own working text (`screenplays.fountainText`, local to it), and what they exchange are the
/// immutable revisions of its history (`screenplay_revisions`). Two replicas that edited apart have
/// two revisions neither descends from — two **leaves** of the history — and the text of a replica
/// is the merge of its leaves ([ocptMergeFrontier]): a three-way merge against their common
/// ancestor, exact however many saves each side made, and still there once every snapshot has been
/// pruned.
///
/// 1. [sealAll] records the edits not yet in the history, at every push; [mergeScreenplay] does so
///    first, so a merge is always between sealed revisions.
/// 2. [mergeScreenplay] takes every leaf of the history. One leaf is the text, whether it is the
///    replica's own head or a revision that descends from it. Several are merged, **and the merge
///    is written nowhere**: it is a function of the leaves, which every replica that holds the
///    same revisions computes the same, so no replica's merge is a new fact the others would have
///    to merge in turn. It is the next edit that records it, as a revision written over all the
///    leaves of the head, which is what takes them off everyone's frontier.
/// 3. On a passage both sides changed differently, the side whose revision was written last (by
///    `(authorVersion, authorDeviceId)`) is kept in the text and the other is written to
///    `sync_conflicts`, one row per passage with an id derived from the step of the merge, so the
///    replicas that detect it write one row. Where the two have no common ancestor to reconstruct
///    (a history not yet whole, an older build), the whole text of the side written last is kept,
///    and the other whole text is the conflict.
///
/// Every text a merge writes goes through `OcptScreenplayService.reconcileScreenplayText`, the very
/// core a user's save runs, so scenes, cast, coverage and breakdown follow.
///
/// Runs with **no [OcptProjectDatabase.refusesUserWrite] guard**: an incoming merge is the engine
/// path, not a user edit, and it must go through even while a version preview is open.
class OcptScreenplayMergeService extends AbsOcptService {
  /// The screenplay service whose reconciliation core writes a merged text.
  ///
  /// Borrowed from the projects manager, which owns and disposes it: this service never initialises
  /// or disposes it.
  final OcptScreenplayService screenplayService;

  /// Resolves the device id this replica's own writes are stamped with.
  final OcptDeviceIdGetter deviceId;

  /// Class constructor
  const OcptScreenplayMergeService({
    required super.logger,
    required this.screenplayService,
    required this.deviceId,
  });

  /// Seal the working text of every live screenplay of [fileDatabase] into its history, when it
  /// differs from what this replica last exchanged: what a push does before it collects what to
  /// send. A screenplay with no text and no history is left alone.
  ///
  /// The very same text on two replicas that start sharing at the same moment gives the same root
  /// revision, so it is also what brings a project shared by an older build up to date.
  @useResult
  Future<OcptDatabaseOutcome> sealAll({required OcptProjectDatabase fileDatabase}) => guardOutcome(
    "sealAll",
    () async {
      await fileDatabase.transaction(() async {
        final screenplays = await (fileDatabase.select(
          fileDatabase.ocptScreenplaysTable,
        )..where((table) => table.isDeleted.not())).get();
        if (screenplays.isEmpty) {
          return;
        }

        final thisDevice = await deviceId();
        final stamps = await OcptRowStampService.seed(database: fileDatabase, deviceId: thisDevice);
        for (final screenplay in screenplays) {
          await OcptScreenplayLineage.seal(
            database: fileDatabase,
            screenplayId: screenplay.id,
            workingText: screenplay.fountainText,
            stamps: stamps,
            deviceId: thisDevice,
          );
        }

        await stamps.flush(fileDatabase);
      });
    },
  );

  /// Bring the text of the screenplay [screenplayId] of [fileDatabase] up to date with every
  /// revision it holds: seal the working text, merge the leaves of the history, record what the
  /// merge set aside, and write the result back when it differs from the working text. Answers
  /// how it ended ([OcptScreenplayMergeOutcome]): a written text has derived everything from it
  /// already, and a merge that cannot rebuild a text it needs writes nothing and says it waits.
  ///
  /// Answers `unchanged` for a screenplay this replica does not hold, or holds only as a
  /// tombstone, and for one whose leaves are the ones it already integrated.
  @useResult
  Future<OcptDatabaseResult<OcptScreenplayMergeOutcome>> mergeScreenplay({
    required OcptProjectDatabase fileDatabase,
    required String screenplayId,
  }) => guardResult("mergeScreenplay", () async {
    final screenplay = await (fileDatabase.select(
      fileDatabase.ocptScreenplaysTable,
    )..where((table) => table.id.equals(screenplayId) & table.isDeleted.not())).getSingleOrNull();
    if (screenplay == null) {
      return OcptScreenplayMergeOutcome.unchanged;
    }

    return fileDatabase.transaction(() async {
      final thisDevice = await deviceId();
      final stamps = await OcptRowStampService.seed(database: fileDatabase, deviceId: thisDevice);

      final head = await OcptScreenplayLineage.seal(
        database: fileDatabase,
        screenplayId: screenplayId,
        workingText: screenplay.fountainText,
        stamps: stamps,
        deviceId: thisDevice,
      );

      final texts = OcptRevisionTexts(
        rows: await OcptScreenplayLineage.loadRevisions(
          database: fileDatabase,
          screenplayId: screenplayId,
        ),
        headIds: OcptScreenplayLineage.splitIds(head?.headRevisionIds),
        headText: head?.headText,
        checkpoints: await OcptScreenplayLineage.loadCheckpoints(
          database: fileDatabase,
          screenplayId: screenplayId,
        ),
      );

      final leaves = texts.graph.leaves();
      if (leaves.isEmpty || OcptScreenplayLineage.joinIds(leaves) == head?.headRevisionIds) {
        await stamps.flush(fileDatabase);

        return OcptScreenplayMergeOutcome.unchanged;
      }

      final merge = ocptMergeFrontier(graph: texts.graph, frontier: leaves, textOf: texts.textOf);
      if (merge == null) {
        logger.w("A revision of a screenplay cannot be reconstructed: the merge waits for it");

        return OcptScreenplayMergeOutcome.waiting;
      }

      final decided = await _decidedConflicts(
        database: fileDatabase,
        screenplayId: screenplayId,
        graph: texts.graph,
      );
      for (final conflict in merge.conflicts) {
        if (decided.isAbout(conflict)) {
          // Both sides decided about this very conflict: the decisions, which stand side by side,
          // reopen it. A second row would only be a conflict about a conflict.
          continue;
        }

        await OcptScreenplayLineage.writeConflict(
          database: fileDatabase,
          stamps: stamps,
          row: OcptScreenplayLineage.conflictRow(
            screenplayId: screenplayId,
            conflict: conflict,
            detectedAt: texts.rowOf(conflict.leafId)!.createdAt,
          ),
        );
      }

      var isTextWritten = false;
      // What the replica holds once its own edits are sealed: the head's text, or nothing.
      if (merge.text != (head?.headText ?? screenplay.fountainText)) {
        // The text of the history differs from what the replica holds: it is the replica's text
        // now.
        await screenplayService.reconcileScreenplayText(
          database: fileDatabase,
          screenplayId: screenplayId,
          fountainText: merge.text,
          snapshotReason: OcptSnapshotReason.merge,
          stamps: stamps,
          isIncomingMerge: true,
          updatedAt: _latestCreatedAt(texts, leaves),
        );
        isTextWritten = true;
      }

      await OcptScreenplayLineage.saveHead(
        database: fileDatabase,
        screenplayId: screenplayId,
        revisionIds: leaves,
        text: merge.text,
      );
      await _keepCheckpoints(
        database: fileDatabase,
        screenplayId: screenplayId,
        texts: texts,
        leaves: leaves,
      );
      await stamps.flush(fileDatabase);

      return isTextWritten
          ? OcptScreenplayMergeOutcome.written
          : OcptScreenplayMergeOutcome.unchanged;
    });
  });

  /// Rerun what is derived from the screenplay [screenplayId]'s current text on [fileDatabase] —
  /// its scene index, its cast, its coverage and its breakdown tags, the way a merge does after
  /// writing a text — without writing any text, for a screenplay whose scenes another replica sent
  /// while its text did not change.
  ///
  /// Answers `ok` with nothing to do for a screenplay this replica does not hold, or holds only as
  /// a tombstone. Like a merge, it is the engine path: no preview guard, and nothing is created or
  /// tombstoned in the scene index.
  @useResult
  Future<OcptDatabaseOutcome> deriveFromCurrentText({
    required OcptProjectDatabase fileDatabase,
    required String screenplayId,
  }) => guardOutcome("deriveFromCurrentText", () async {
    final screenplay = await (fileDatabase.select(
      fileDatabase.ocptScreenplaysTable,
    )..where((table) => table.id.equals(screenplayId) & table.isDeleted.not())).getSingleOrNull();
    if (screenplay == null) {
      return;
    }

    await fileDatabase.transaction(() async {
      final stamps = await OcptRowStampService.seed(
        database: fileDatabase,
        deviceId: await deviceId(),
      );

      await screenplayService.reconcileDerivedData(
        database: fileDatabase,
        screenplayId: screenplayId,
        fountainText: screenplay.fountainText,
        stamps: stamps,
        isIncomingMerge: true,
      );

      await stamps.flush(fileDatabase);
    });
  });

  /// Get what the decisions of the screenplay [screenplayId] sealed, to tell on which side of a
  /// later merge each of them is.
  Future<_Decided> _decidedConflicts({
    required OcptProjectDatabase database,
    required String screenplayId,
    required OcptRevisionGraph graph,
  }) async {
    final conflictIds = {
      for (final conflict in await (database.select(
        database.ocptSyncConflictsTable,
      )..where((table) => table.screenplayId.equals(screenplayId))).get())
        conflict.id,
    };
    final decisions = await database.select(database.ocptSyncConflictDecisionsTable).get();

    return _Decided(
      graph: graph,
      decisions: [
        for (final decision in decisions)
          if (conflictIds.contains(decision.conflictId) && decision.revisionId.isNotEmpty)
            (revisionId: decision.revisionId, outcomeText: decision.outcomeText),
      ],
    );
  }

  /// Keep the texts the merge rebuilt on the way to the leaves, the leaves' own, and the head's
  /// when it is one revision at an aligned depth, so the next rebuild starts from them.
  Future<void> _keepCheckpoints({
    required OcptProjectDatabase database,
    required String screenplayId,
    required OcptRevisionTexts texts,
    required List<String> leaves,
  }) {
    final checkpoints = texts.takeNewCheckpoints();
    for (final leafId in leaves) {
      final text = texts.textOf(leafId);
      if (text != null) {
        checkpoints[leafId] = (depth: texts.depthOf(leafId), text: text);
      }
    }

    return OcptScreenplayLineage.saveCheckpoints(
      database: database,
      screenplayId: screenplayId,
      checkpoints: checkpoints,
      keepIds: leaves,
    );
  }

  /// Get the creation time of the latest of the revisions [ids]: the same on every replica that
  /// holds them, so a merge does not make each of them stamp a different one and send it back.
  DateTime _latestCreatedAt(OcptRevisionTexts texts, Iterable<String> ids) => ids
      .map((id) => texts.rowOf(id)!.createdAt)
      .reduce((latest, next) => next.isAfter(latest) ? next : latest);
}

/// The decisions already taken about the conflicts of a screenplay, with the revision each sealed:
/// what says which side of a merge carries one.
class _Decided {
  /// The history the revisions belong to.
  final OcptRevisionGraph graph;

  /// Each decision: the revision it sealed and the passage it left in the text.
  final List<({String revisionId, String outcomeText})> decisions;

  /// Class constructor
  const _Decided({required this.graph, required this.decisions});

  /// Tell whether [conflict] is a conflict about decisions: the two sides of the merge **each**
  /// carry a decision (one sealed in its own history) and what they disagree on is what those two
  /// decisions left in the text. Recording it would only be a conflict about a conflict: the
  /// decisions, which stand side by side, reopen the one they were about.
  bool isAbout(OcptFrontierConflict conflict) {
    if (conflict.isFullText) {
      return false;
    }

    Set<String> outcomesOn(String sideId) {
      final side = {sideId, ...graph.ancestorsOf(sideId)};

      return {
        for (final decision in decisions)
          if (side.contains(decision.revisionId)) decision.outcomeText,
      };
    }

    return outcomesOn(conflict.winner.id).contains(conflict.winnerText) &&
        outcomesOn(conflict.loser.id).contains(conflict.loserText);
  }
}
