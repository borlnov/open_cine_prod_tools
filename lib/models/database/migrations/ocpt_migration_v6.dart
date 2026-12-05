// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';

/// Run schema version 6's own `onUpgrade` step, called from [OcptProjectDatabase.migration] for a
/// file opened below it:
///
/// - creates the local `sync_parked_changesets`, where a changeset this replica cannot apply yet
///   waits to be tried again;
/// - creates the local `screenplay_text_checkpoints`, the whole texts that spare a walk through the
///   history, and the local `screenplay_sync_heads`, where each replica remembers which revision it
///   integrated;
/// - creates the synchronised `screenplay_revisions`, the history of a screenplay's text,
///   `sync_conflicts`, what a merge set aside, `sync_conflict_decisions`, what was decided about
///   them, and `sync_devices`, the name of each device: all four out of the version payload
///   (`docs/adr/0036-scene-identity-is-synchronised.md`);
/// - creates the local `sync_device_knowledge`, which writes of each device this replica has
///   applied, and `sync_quiet_ticks`, the versions of its own stamps that were no person's edit.
///   The first is seeded from the stamps the file already holds, one device at a time up to the
///   highest version of each: those writes were applied by the rules before it;
/// - creates the synchronised `person_erasures`, the fact that a person was erased (out of the
///   version payload, so that restoring an older version never forgets an erasure);
/// - creates the synchronised, grow-only `scene_folds` (which scene was folded into which, so a
///   row written late under a folded scene follows the survivor) and `dismissed_alerts` (the
///   consistency alerts somebody said are no problem), both out of the version payload, and the two
///   indexes on `row_field_versions` the engine's queries read through;
/// - drops the `row_field_versions` stamps of `screenplays.fountainText` and of every
///   `screenplay_snapshots` row: the working text and the safety copies are now local to each
///   replica, and a stamp left behind would push them again.
///
/// Additive for the data (`docs/adr/0007-schema-migration-policy.md`): no row of any other table is
/// touched. `scenes` becoming a synchronised table needs no step of its own: a synchronised table
/// is whichever table carries `is_deleted`, which `scenes` always did, and its stamps are written
/// by the first session that runs on this build, since a stamp needs this replica's device id,
/// which a migration does not have (`OcptChangesetService.stampUnstampedScenes`). The first
/// revision of each screenplay is made by the first push, for the same reason.
Future<void> ocptMigrateToSchemaV6({
  required Migrator migrator,
  required OcptProjectDatabase database,
}) async {
  await migrator.createTable(database.ocptSyncParkedChangesetsTable);
  await migrator.createTable(database.ocptScreenplayRevisionsTable);
  await migrator.createTable(database.ocptScreenplaySyncHeadsTable);
  await migrator.createTable(database.ocptScreenplayTextCheckpointsTable);
  await migrator.createTable(database.ocptSyncConflictsTable);
  await migrator.createTable(database.ocptSyncConflictDecisionsTable);
  await migrator.createTable(database.ocptSyncDevicesTable);
  await migrator.createTable(database.ocptSyncDeviceKnowledgeTable);
  await migrator.createTable(database.ocptSyncQuietTicksTable);
  await migrator.createTable(database.ocptPersonErasuresTable);
  await migrator.createTable(database.ocptSceneFoldsTable);
  await migrator.createTable(database.ocptDismissedAlertsTable);
  await migrator.createTable(database.ocptFoldTypistsTable);
  // The queries of the engine read the stamps of one device above a version, and the highest one.
  await database.customStatement(
    'CREATE INDEX IF NOT EXISTS row_field_versions_device_version '
    'ON row_field_versions (device_id, version)',
  );
  await database.customStatement(
    'CREATE INDEX IF NOT EXISTS row_field_versions_version ON row_field_versions (version)',
  );

  // The replica's own entry is of no use (it knows its own writes) and is dropped by the first
  // session, which knows the device id a migration does not.
  await database.customStatement(
    'INSERT OR IGNORE INTO sync_device_knowledge (device_id, prefix, ranges) '
    "SELECT device_id, MAX(version), '' FROM row_field_versions GROUP BY device_id",
  );

  await database.customStatement(
    "DELETE FROM row_field_versions WHERE table_name = 'screenplay_snapshots' "
    "OR (table_name = 'screenplays' AND column_name = 'fountainText')",
  );
}
