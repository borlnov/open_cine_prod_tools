// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_scenes_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_takes_table.dart';

/// Which sequences a sound-only take is attached to, many-to-many: schema version 7's addition.
///
/// A link's [id] is **deterministic** (`ocptDeterministicLinkId` over the table, the take and the
/// scene): two devices that attach the same sound to the same sequence write the same row, and
/// two different sequences are two rows with nothing to conflict. A take owns its links: deleting
/// it buries them. No `sortKey`: the sequences of a sound are an unordered set, read back in the
/// screenplay's order.
@DataClassName('OcptTakeSceneRow')
class OcptTakeScenesTable extends Table {
  /// {@macro open_cine_prod_tools.OcptTakeScenesTable}
  @override
  String get tableName => 'take_scenes';

  /// Get the deterministic, unique id of this link — see this class's own doc comment.
  TextColumn get id => text()();

  /// Get the take this link is for.
  TextColumn get takeId => text().references(OcptTakesTable, #id)();

  /// Get the sequence the take is attached to.
  TextColumn get sceneId => text().references(OcptScenesTable, #id)();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
