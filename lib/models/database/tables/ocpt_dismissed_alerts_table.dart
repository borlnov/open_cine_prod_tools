// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';

/// The consistency alerts somebody said are no problem: schema version 6's addition.
///
/// An alert is computed, never stored; what is stored is the answer "this is not a duplicate". The
/// key is made of the alert's rule, the ids of the rows it compares and a digest of the values it
/// compared, **hashed together**, so that nothing of a person's data sits in it in clear (an erased
/// person's name included) and so that an alert comes back when one of its rows changes. The table
/// is **grow-only**, synchronised so that the answer reaches every replica: nothing ever updates or
/// tombstones a row (`isDeleted` is carried only because a synchronised table is the one that has
/// it).
///
/// **This table is synchronised but kept out of `OcptProjectVersionPayload`, of
/// `OcptProjectVersionCodec.contentDigest` and of `applyPayload`/`hydratePreview`**: it records an
/// answer about the project, not what the user edits, and a restore must not make an alert
/// somebody dismissed come back on the other replicas.
@DataClassName('OcptDismissedAlertRow')
class OcptDismissedAlertsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptDismissedAlertsTable}
  @override
  String get tableName => 'dismissed_alerts';

  /// Get the key of the alert: a digest of its rule, its rows and the values it compared.
  TextColumn get alertKey => text()();

  /// Get the tags of the people the alert compared, space separated: a digest of each person's
  /// row key (`ocptPersonTag`), which names nobody in clear, so that the erasure of a person finds
  /// and tombstones the dismissals about them.
  TextColumn get personTags => text().withDefault(const Constant(''))();

  /// Get when the alert was dismissed.
  DateTimeColumn get dismissedAt => dateTime()();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {alertKey};
}
