// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';

/// What the people concerned decided about the conflicts of `sync_conflicts`: schema version 6's
/// addition.
///
/// A row is an **immutable fact**, inserted once and never updated nor merged, so the table is a
/// grow-only set that every replica ends up holding whole. Where a conflict stands is *derived*
/// from it (`ocptConflictVerdict`): a decision replaces the ones it lists in `replacedIds`, the
/// decisions nothing replaces stand, and standing decisions that disagree reopen the conflict. No
/// column is ever compared against another replica's, so nothing depends on the order the rows
/// arrive in.
///
/// **This table is synchronised but kept out of `OcptProjectVersionPayload`, of
/// `OcptProjectVersionCodec.contentDigest` and of `applyPayload`/`hydratePreview`**: it records
/// who decided what, which is history and not what the user edits, and a restore must not
/// tombstone what the other replicas decided. Nothing deletes a row either: a conflict decided more
/// than thirty days ago is simply not shown.
@DataClassName('OcptSyncConflictDecisionRow')
class OcptSyncConflictDecisionsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptSyncConflictDecisionsTable}
  @override
  String get tableName => 'sync_conflict_decisions';

  /// Get the id of the decision.
  TextColumn get id => text()();

  /// Get the id of the conflict the decision is about.
  TextColumn get conflictId => text()();

  /// Get what was decided, by the name of an `OcptConflictChoice`: a name this build does not know
  /// (a newer one) is kept and ignored.
  TextColumn get choice => text()();

  /// Get the passage the decision leaves in the text.
  TextColumn get outcomeText => text().withDefault(const Constant(''))();

  /// Get the digest of the outcome.
  TextColumn get outcomeDigest => text()();

  /// Get the passage the decision took out of the text.
  TextColumn get discardedText => text().withDefault(const Constant(''))();

  /// Get the device that decided.
  TextColumn get deviceId => text()();

  /// Get when it was decided.
  DateTimeColumn get decidedAt => dateTime()();

  /// Get the revision of the text the decision sealed, or the empty string.
  TextColumn get revisionId => text().withDefault(const Constant(''))();

  /// Get the ids of the decisions this one replaces, joined with commas.
  TextColumn get replacedIds => text().withDefault(const Constant(''))();

  /// Get the device that stamped the write this decision made to a column or a tombstone, or the
  /// empty string when it wrote nothing but itself. With [writeVersion], it is what tells two
  /// writes that come from decisions about the same conflict from two edits that collided.
  TextColumn get writeDeviceId => text().withDefault(const Constant(''))();

  /// Get the version the write this decision made was stamped with, or 0 when it made none.
  IntColumn get writeVersion => integer().withDefault(const Constant(0))();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
