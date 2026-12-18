// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_shooting_days_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_shots_table.dart';

/// The shot being shot on a shooting day, the live state of the on-set mode: schema version 7's
/// addition.
///
/// One row per shooting day, and [id] **is `shooting_days.id`**, not a fresh id of its own, for the
/// reason `floor_plan_sets.id` is the set's own: two replicas that each designate the first shot of
/// the very same day while offline would otherwise mint two rows for one day, whereas a
/// deterministic id makes the sync merge converge them onto **one**. The last designation wins, per
/// column, like any other write. [shotId] is null while nobody designated a shot, or after it was
/// cleared; a pointer naming a shot that is gone (deleted, or in a tombstoned episode) reads as "no
/// current shot".
///
/// **This table is synchronised but kept out of `OcptProjectVersionPayload`, of
/// `OcptProjectVersionCodec.contentDigest` and of `applyPayload`/`hydratePreview`**: it is the
/// living state of the shoot, not what the user edits. In the payload, restoring a version would
/// move the screen of the whole crew to the shot that was current when it was saved, and in the
/// digest every change of shot would mark the project as modified.
@DataClassName('OcptActiveShotRow')
class OcptActiveShotsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptActiveShotsTable}
  @override
  String get tableName => 'active_shots';

  /// Get the shooting day this is the current shot of — see this class's own doc comment for why
  /// this, and not a fresh id, is the primary key.
  TextColumn get id => text().references(OcptShootingDaysTable, #id)();

  /// Get the shot being shot, or null while there is none.
  TextColumn get shotId => text().nullable().references(OcptShotsTable, #id)();

  /// Get when the shot was designated.
  DateTimeColumn get setAt => dateTime()();

  /// Get the id of the device that designated it.
  TextColumn get setByDeviceId => text().withDefault(const Constant(''))();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
