// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_parked_changeset_reason_converter.dart';

/// The changesets a relay delivered that this replica could not apply, kept aside to be tried again
/// (schema version 6's addition): a changeset naming a row whose parent has not arrived, a table or
/// a column this build does not know, or a payload it cannot read.
///
/// A changeset that cannot be applied must never stop the others: the pull cursor moves past it,
/// and `OcptChangesetService.pullAndApply` replays this table at the start of every pull and after
/// every changeset it applies. Parking is safe because the resolution of a column is commutative —
/// the order in which changesets are applied does not change the result. One thing is ordered all
/// the same: once a changeset of a device is parked, the later ones of that device are parked too,
/// so a device's edits still apply in the order it made them.
///
/// **This table is local and is never synchronised**, on the exact model of
/// `OcptSyncRelayCursorsTable` — read its own doc comment first: it describes what this replica
/// has received from one relay, so it carries no `isDeleted`, no `row_field_versions` stamp, and is
/// part of neither `OcptProjectVersionPayload` nor `OcptProjectVersionCodec.contentDigest`.
@DataClassName('OcptSyncParkedChangesetRow')
class OcptSyncParkedChangesetsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptSyncParkedChangesetsTable}
  @override
  String get tableName => 'sync_parked_changesets';

  /// Get the relay the changeset came from, as `sync_relay_cursors.relayId` names it.
  TextColumn get relayId => text()();

  /// Get the sequence number the relay assigned the changeset in its own log.
  IntColumn get sequence => integer()();

  /// Get the id of the changeset's envelope.
  TextColumn get changesetId => text()();

  /// Get the device that wrote the changeset.
  TextColumn get originDeviceId => text()();

  /// Get the changeset's payload, as the relay carried it.
  BlobColumn get payload => blob()();

  /// Get why it was parked.
  TextColumn get reason => text().map(const OcptParkedChangesetReasonConverter())();

  /// Get when it was parked.
  DateTimeColumn get parkedAt => dateTime()();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {relayId, sequence};
}
