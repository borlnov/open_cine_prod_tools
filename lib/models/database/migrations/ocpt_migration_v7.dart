// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';

/// Run schema version 7's own `onUpgrade` step, called from [OcptProjectDatabase.migration] for a
/// file opened below it:
///
/// - adds `shots.is_mos`, whether a shot is planned to be shot without sound;
/// - adds `shots.sound_only_kind`, which makes a row of the shot list a planned sound-only take
///   when it is set.
///
/// Additive for the data (`docs/adr/0007-schema-migration-policy.md`): the column has a default,
/// so every existing row reads it at that default, and no row of any table is touched. A column of
/// a synchronised table needs no stamp of its own: a stamp is written by the first edit.
Future<void> ocptMigrateToSchemaV7({
  required Migrator migrator,
  required OcptProjectDatabase database,
}) async {
  await migrator.addColumn(database.ocptShotsTable, database.ocptShotsTable.isMos);
  await migrator.addColumn(database.ocptShotsTable, database.ocptShotsTable.soundOnlyKind);
}
