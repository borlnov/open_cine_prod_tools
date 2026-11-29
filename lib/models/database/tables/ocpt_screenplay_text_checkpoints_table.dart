// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_screenplays_table.dart';

/// Whole texts of some revisions of a screenplay, kept so that rebuilding the text of a revision
/// never walks the whole history (schema version 6's addition): the
/// `OcptScreenplayLineage.maxCheckpoints` deepest revisions at a multiple of
/// `OcptScreenplayLineage.checkpointInterval` in their chain, and the leaves this replica last
/// integrated.
///
/// Rebuilding a revision applies deltas from the nearest text known — the head, a checkpoint, a
/// root — so its cost follows the distance to that text, not the length of the history.
///
/// **This table is local and is never synchronised**, on the model of
/// `OcptScreenplaySyncHeadsTable`: a cache of what the revisions already say, rebuilt from them at
/// need, so it carries no `isDeleted` and no `row_field_versions` stamp, and is part of neither
/// `OcptProjectVersionPayload` nor `OcptProjectVersionCodec.contentDigest`.
@DataClassName('OcptScreenplayTextCheckpointRow')
class OcptScreenplayTextCheckpointsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptScreenplayTextCheckpointsTable}
  @override
  String get tableName => 'screenplay_text_checkpoints';

  /// Get the revision whose text this holds.
  TextColumn get revisionId => text()();

  /// Get the screenplay the revision belongs to.
  TextColumn get screenplayId => text().references(OcptScreenplaysTable, #id)();

  /// Get the length of the chain of first parents from the revision down to its root.
  IntColumn get depth => integer()();

  /// Get the whole text of the revision.
  TextColumn get checkpointText => text()();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {revisionId};
}
