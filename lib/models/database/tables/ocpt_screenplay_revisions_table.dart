// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_screenplays_table.dart';

/// The history of a screenplay's text, as a graph of immutable revisions: what two replicas that
/// edited the same screenplay apart are merged against (`docs/adr/0036-scene-identity-is-
/// synchronised.md`).
///
/// A revision holds the text of the screenplay at one moment, not as a copy but as a [delta]
/// against the text of what it was written over — a line patch that also says what it removed, so
/// it can be applied backwards — except a root, whose [delta] is the whole text. What a revision
/// was written over is its [parentId], and, when its author held several leaves of the history at
/// once (two replicas had edited apart, and this one had received both), the other leaves in
/// [mergedParentIds]: the delta is then against the merge of all of them, which is a function of
/// the history and nothing a replica writes (`OcptScreenplayMergeService`). Rows are **immutable**:
/// nothing ever edits one, which is what lets every replica agree on what the common ancestor of
/// two edits is.
///
/// A replica seals its own edits into a revision when it pushes (`OcptScreenplayMergeService`), so
/// a project nobody shares holds none. `screenplays.fountainText` is the working text of each
/// replica, local to it; the revisions are what the replicas exchange.
///
/// **This table is synchronised but kept out of `OcptProjectVersionPayload`, of
/// `OcptProjectVersionCodec.contentDigest` and of `applyPayload`/`hydratePreview`**, on the model
/// of `screenplay_snapshots` before it: it records history, not what the user edits, and a restore
/// that tombstoned revisions would remove what the other replicas merge against. A text a restore
/// writes differs from its replica's head and is sealed at the next push, like any edit.
@DataClassName('OcptScreenplayRevisionRow')
class OcptScreenplayRevisionsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptScreenplayRevisionsTable}
  @override
  String get tableName => 'screenplay_revisions';

  /// Get the id of this revision: a random UUID for a sealed edit, a deterministic one for a root
  /// (the screenplay and the digest of its text).
  TextColumn get id => text()();

  /// Get the screenplay this revision is a version of.
  TextColumn get screenplayId => text().references(OcptScreenplaysTable, #id)();

  /// Get the revision this one was written from, or null for a root. Not a foreign key: a revision
  /// may arrive before its parent, and waits for it.
  TextColumn get parentId => text().nullable()();

  /// Get the other leaves this revision was written over, as ids joined with commas, or null when
  /// it has one parent or none.
  TextColumn get mergedParentIds => text().nullable()();

  /// Get what this revision changed against the merge of its parents, as `OcptLineDelta.encode`
  /// writes it — or the whole text for a root.
  TextColumn get delta => text()();

  /// Get the SHA-256 digest of the text of this revision, which a reconstruction is checked
  /// against.
  TextColumn get textDigest => text()();

  /// Get the Lamport version the author stamped this revision with: the order of two revisions in
  /// the rule that decides which side of an overlap is kept.
  IntColumn get authorVersion => integer()();

  /// Get the device that wrote this revision.
  TextColumn get authorDeviceId => text()();

  /// Get when this revision was written.
  DateTimeColumn get createdAt => dateTime()();

  /// {@macro open_cine_prod_tools.isDeleted}
  ///
  /// Never set today: a revision is immutable, and what a replica merges against must not vanish.
  /// The column is here because this table is synchronised.
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
