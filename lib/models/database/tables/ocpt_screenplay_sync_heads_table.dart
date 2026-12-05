// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_screenplays_table.dart';

/// Where each screenplay's text stood when this replica last exchanged it: the leaves of the
/// history it had integrated, and the whole text they merge into (schema version 6's addition).
///
/// The head is what the working text (`screenplays.fountainText`) is compared with to know it holds
/// an edit nobody has sealed yet, and the text a revision is reconstructed from. A replica with no
/// row for a screenplay has not started sharing its text.
///
/// **This table is local and is never synchronised**, on the model of `OcptSyncRelayCursorsTable`
/// — read its doc comment first: it describes this replica's own integration, so it carries no
/// `isDeleted` and no `row_field_versions` stamp, and is part of neither
/// `OcptProjectVersionPayload` nor `OcptProjectVersionCodec.contentDigest`.
@DataClassName('OcptScreenplaySyncHeadRow')
class OcptScreenplaySyncHeadsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptScreenplaySyncHeadsTable}
  @override
  String get tableName => 'screenplay_sync_heads';

  /// Get the screenplay this head belongs to.
  TextColumn get screenplayId => text().references(OcptScreenplaysTable, #id)();

  /// Get the leaves of the history this replica has integrated, as ids joined with commas.
  TextColumn get headRevisionIds => text()();

  /// Get the whole text of [headRevisionIds]: the merge of those leaves.
  TextColumn get headText => text()();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {screenplayId};
}
