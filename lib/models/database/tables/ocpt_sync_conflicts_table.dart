// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_sync_conflict_kind_converter.dart';

/// What a merge set aside because two replicas changed the same thing differently: schema version
/// 6's addition, written by the merge and read by the screen that lets the people concerned decide.
///
/// A merge always has an outcome, the same on every replica (the side whose revision was written
/// last keeps the passage); what it dropped lands here, with enough of the base and of the context
/// to be understood. A row is **synchronised** and its id deterministic (a hunk of a merge, a
/// column of a row and the stamp that lost): a conflict two replicas detect is one row. A conflict
/// is never updated to say it was decided: the decisions are rows of their own
/// (`sync_conflict_decisions`), and what they say is derived.
///
/// **This table is synchronised but kept out of `OcptProjectVersionPayload`, of
/// `OcptProjectVersionCodec.contentDigest` and of `applyPayload`/`hydratePreview`**, as
/// `screenplay_revisions` is, for the same reason: it records the history of the merges, not what
/// the user edits, and a restore must not tombstone what the other replicas still show.
@DataClassName('OcptSyncConflictRow')
class OcptSyncConflictsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptSyncConflictsTable}
  @override
  String get tableName => 'sync_conflicts';

  /// Get the id of this conflict: derived from what was merged, so every replica writes the same.
  TextColumn get id => text()();

  /// Get what kind of disagreement this records.
  TextColumn get kind => text().map(const OcptSyncConflictKindConverter())();

  /// Get the table of the row the conflict is about: `screenplays` for a passage of a text.
  TextColumn get targetTableName => text()();

  /// Get the id of the row the conflict is about.
  TextColumn get rowId => text()();

  /// Get the column the conflict is about, or the empty string when it is a passage of a text.
  TextColumn get columnName => text().withDefault(const Constant(''))();

  /// Get the screenplay the conflict is about, or the empty string for another table's.
  TextColumn get screenplayId => text().withDefault(const Constant(''))();

  /// Get the revision of the merge that raised the conflict, or the empty string for another
  /// table's.
  TextColumn get revisionId => text().withDefault(const Constant(''))();

  /// Get the step of the merge that raised the conflict: derived from the revisions the step
  /// merged, so the rows one step wrote are told from a later step repeating the same passage.
  /// The empty string for another table's.
  TextColumn get stepId => text().withDefault(const Constant(''))();

  /// Get the index of the first line of the passage that was kept, in the merged text.
  IntColumn get startLine => integer().withDefault(const Constant(0))();

  /// Get the passage as the common ancestor held it.
  TextColumn get baseText => text().withDefault(const Constant(''))();

  /// Get the passage that was kept in the text.
  TextColumn get winnerText => text().withDefault(const Constant(''))();

  /// Get the passage that was set aside.
  TextColumn get loserText => text().withDefault(const Constant(''))();

  /// Get the lines before the passage, in the merged text.
  TextColumn get contextBefore => text().withDefault(const Constant(''))();

  /// Get the lines after the passage, in the merged text.
  TextColumn get contextAfter => text().withDefault(const Constant(''))();

  /// Get the device whose edit was kept.
  TextColumn get winnerDeviceId => text().withDefault(const Constant(''))();

  /// Get the version the kept edit was stamped with.
  IntColumn get winnerVersion => integer().withDefault(const Constant(0))();

  /// Get the device whose edit was set aside.
  TextColumn get loserDeviceId => text().withDefault(const Constant(''))();

  /// Get the version the edit set aside was stamped with.
  IntColumn get loserVersion => integer().withDefault(const Constant(0))();

  /// Tell whether the deletion this conflict is about (an edit meeting a delete) came from the
  /// restore of a project version, which tombstones every row the version does not hold in one
  /// tick: bringing the row back then lifts only the row and the rows it is bound to, not every
  /// row that restore tombstoned. Always false for another kind of conflict.
  BoolColumn get isFromRestore => boolean().withDefault(const Constant(false))();

  /// Get when the conflict arose: the creation time of the revision that merged it, so every
  /// replica agrees.
  DateTimeColumn get detectedAt => dateTime()();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
