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
///   when it is set;
/// - creates the synchronised `active_shots`, the shot being shot on each shooting day (out of the
///   version payload: it is the living state of the shoot, which a restore must not move);
/// - creates the synchronised `takes`, the takes of each shot and the sound-only takes improvised
///   on set, with their nature, their label and what they are attached to (in the version
///   payload);
/// - creates the synchronised `recording_devices`, `recording_inputs`, `media_cards`,
///   `media_loads` and `take_media`, the cameras and recorders of the crew, the microphones of a
///   recorder, the physical cards, their reels and what each recorded of a take (in the version
///   payload);
/// - adds `elements.return_date` and `elements.return_minute`, when a rented or borrowed element
///   has to go back, each only when the file lacks it;
/// - creates the synchronised `on_set_settings`, the one row of the crew's choices about the
///   on-set mode (in the version payload);
/// - creates the synchronised `take_scenes`, the sequences a sound-only take is attached to (in
///   the version payload);
/// - creates the synchronised `take_tags`, the notes of a take, one row per tag (in the version
///   payload);
/// - creates the synchronised `on_set_notes`, the continuity notes of a sequence or of a shot (in
///   the version payload);
/// - adds the eight columns an on-set photo gives `assets` (its subject, its character, its topic,
///   the digests of its two files and the size of its image), each only when the file lacks it;
/// - creates the synchronised `project_names`, the name a person gave the project after creating
///   it, none until the first rename (out of the version payload and of the digest: the name says
///   which project this is, not what it holds, and a restore must not rename the project for the
///   whole team);
/// - creates the local `asset_blob_transfers`, where the transfer of the files of owned assets
///   stands on this replica (out of the version payload and of the digest: it is no part of the
///   project).
///
/// Additive for the data (`docs/adr/0007-schema-migration-policy.md`): the columns have a
/// default and the table starts empty, so every existing row reads it at that default, and no row
/// of any table is touched. A column of a synchronised table needs no stamp of its own: a stamp is
/// written by the first edit.
Future<void> ocptMigrateToSchemaV7({
  required Migrator migrator,
  required OcptProjectDatabase database,
}) async {
  await migrator.addColumn(database.ocptShotsTable, database.ocptShotsTable.isMos);
  await migrator.addColumn(database.ocptShotsTable, database.ocptShotsTable.soundOnlyKind);
  await migrator.createTable(database.ocptActiveShotsTable);
  await migrator.createTable(database.ocptTakesTable);
  await migrator.createTable(database.ocptRecordingDevicesTable);
  await migrator.createTable(database.ocptRecordingInputsTable);
  await migrator.createTable(database.ocptMediaCardsTable);
  await migrator.createTable(database.ocptOnSetSettingsTable);
  await migrator.createTable(database.ocptMediaLoadsTable);
  await migrator.createTable(database.ocptTakeMediaTable);
  await migrator.createTable(database.ocptTakeScenesTable);
  await migrator.createTable(database.ocptTakeTagsTable);
  await migrator.createTable(database.ocptOnSetNotesTable);
  await migrator.createTable(database.ocptProjectNamesTable);
  await migrator.createTable(database.ocptAssetBlobTransfersTable);
  final elements = database.ocptElementsTable;
  for (final column in <GeneratedColumn<Object>>[elements.returnDate, elements.returnMinute]) {
    await _addColumnIfMissing(migrator, database, elements, column);
  }
  final assets = database.ocptAssetsTable;
  for (final column in [
    assets.sceneId,
    assets.shotId,
    assets.takeId,
    assets.roleId,
    assets.topic,
    assets.contentDigest,
    assets.thumbnailDigest,
    assets.byteLength,
  ]) {
    await _addColumnIfMissing(migrator, database, assets, column);
  }
}

/// Add [column] to [table] unless the file already holds it: an older file built from the current
/// table definitions and trimmed back to its own version, as the migration tests build theirs, may
/// keep it.
Future<void> _addColumnIfMissing(
  Migrator migrator,
  OcptProjectDatabase database,
  TableInfo<Table, dynamic> table,
  GeneratedColumn<Object> column,
) async {
  final existing = await database
      .customSelect('PRAGMA table_info("${table.actualTableName}")')
      .get();
  final hasColumn = existing.any((row) => row.read<String>('name') == column.name);
  if (!hasColumn) {
    await migrator.addColumn(table, column);
  }
}
