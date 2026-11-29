// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';

/// The fact that a person was erased: schema version 6's addition, the **synchronised** counterpart
/// of the local `local_erasures`.
///
/// A person row tombstoned is not an erasure: a project version restore tombstones people too, when
/// the version predates them, and undoing the restore brings them back. Only the erasure of
/// `OcptPeopleService.deletePerson` writes a row here, in the same transaction that blanks the
/// person, and nothing ever clears it: the table is **grow-only**, `isDeleted` is carried only
/// because a synchronised table is the one that has it, and is never set. It is what drives the
/// scrub of every conflict, decision and parked changeset about the person, and what makes every
/// replica record the person in its own `local_erasures` so that a restore of an older version on
/// any replica never resurrects them.
///
/// **This table is synchronised but kept out of `OcptProjectVersionPayload`, of
/// `OcptProjectVersionCodec.contentDigest` and of `applyPayload`/`hydratePreview`**: restoring a
/// version taken before an erasure must not forget it, which is the whole point of the fact.
@DataClassName('OcptPersonErasureRow')
class OcptPersonErasuresTable extends Table {
  /// {@macro open_cine_prod_tools.OcptPersonErasuresTable}
  @override
  String get tableName => 'person_erasures';

  /// Get the id of the erased person.
  TextColumn get personId => text()();

  /// Get when the person was erased.
  DateTimeColumn get erasedAt => dateTime()();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {personId};
}
