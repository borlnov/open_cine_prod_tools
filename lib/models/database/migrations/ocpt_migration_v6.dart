// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';

/// Run schema version 6's own `onUpgrade` step, called from [OcptProjectDatabase.migration] for a
/// file opened below it: creates the local `sync_parked_changesets` table, where a changeset this
/// replica cannot apply yet waits to be tried again.
///
/// Additive only (`docs/adr/0007-schema-migration-policy.md`): nothing existing is touched.
/// `scenes`
/// becoming a synchronised table needs no step of its own: a synchronised table is whichever table
/// carries `is_deleted`, which `scenes` always did, and its stamps are written by the first session
/// that runs on this build, since a stamp needs this replica's device id, which a migration does
/// not
/// have (`OcptChangesetService.stampUnstampedScenes`).
Future<void> ocptMigrateToSchemaV6({
  required Migrator migrator,
  required OcptProjectDatabase database,
}) async {
  await migrator.createTable(database.ocptSyncParkedChangesetsTable);
}
