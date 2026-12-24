// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_element_category_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_element_source_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_element_status_converter.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_assets_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_people_table.dart';

/// Anything that must be present on a given shooting day and is not a person: props, set dressing,
/// costumes, vehicles, animals, special equipment, generators, even a block of extras.
///
/// One table rather than one per department, deliberately: both reference spreadsheets already keep
/// every kind of item in one sheet with a category column, because the tracking columns below —
/// owner, who brings it, ready, returned — are identical whatever the item is.
@DataClassName('OcptElementRow')
class OcptElementsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptElementsTable}
  @override
  String get tableName => 'elements';

  /// Get the stable, unique id of this element (a UUID).
  TextColumn get id => text()();

  /// {@macro open_cine_prod_tools.sortKey}
  TextColumn get sortKey => text().withDefault(const Constant(''))();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// Get the top-level category this element belongs to, aligned with standard breakdown practice.
  TextColumn get category => text().map(const OcptElementCategoryConverter())();

  /// Get a production's own finer grouping within [category], free text.
  TextColumn get subCategory => text().withDefault(const Constant(''))();

  /// Get the element's display name.
  TextColumn get name => text()();

  /// Get the short label a breakdown margin has room for, free text — the element's equivalent of a
  /// shot's `abbreviation`.
  TextColumn get code => text().withDefault(const Constant(''))();

  /// Count how many of this element are needed: a decimal number, or empty while nobody has
  /// counted.
  ///
  /// **Stored as text although the field only accepts a number** (`OcptDecimalTextInputFormatter`):
  /// the column predates the restriction and holds whatever earlier builds wrote into it, and
  /// turning it into a `real` is not the additive migration ADR 0007 allows. Read it with
  /// `double.tryParse` and treat what does not parse as no quantity — never as zero.
  TextColumn get quantity => text().withDefault(const Constant(''))();

  /// Tell where this element comes from, or is going to.
  TextColumn get sourceKind => text().map(const OcptElementSourceKindConverter())();

  /// Tell who owns this element, when they are in the address book (e.g. "M. et Mme Schmit"). Null
  /// when
  /// the owner is an organisation rather than a person — see [ownerNotes].
  TextColumn get ownerPersonId => text().nullable().references(OcptPeopleTable, #id)();

  /// Tell who owns this element, free text — used when the owner is an organisation ("Asso",
  /// "Rétro-Loc") rather than someone in the address book, or to add detail beside
  /// [ownerPersonId].
  TextColumn get ownerNotes => text().withDefault(const Constant(''))();

  /// Tell who brings this element to set: the reference sheets' "Qui l'apporte ?" — a different
  /// question
  /// from who owns it, and the one that actually fails on the day.
  TextColumn get broughtByPersonId => text().nullable().references(OcptPeopleTable, #id)();

  /// Tell where this element is stored until the shoot (e.g. "sous l'abri, déjà sur place"), free
  /// text.
  TextColumn get storageNotes => text().withDefault(const Constant(''))();

  /// Tell how far this element is towards being ready for the shoot: to find, reserved, being made
  /// or
  /// confirmed — the breakdown pass's own tracking, which the three booleans below cannot express
  /// (neither *reserved* nor *being made* is any of "on the truck", "ready" or "returned").
  // The stored literal below must match `OcptElementStatus.toFind.name` exactly, for the same
  // reason `shots.status`'s default does: an enum's `.name` getter isn't a compile-time constant
  // expression, so it can't be written as `Constant(OcptElementStatus.toFind)`.
  TextColumn get status =>
      text().map(const OcptElementStatusConverter()).withDefault(const Constant('toFind'))();

  /// Tell whether this element is secured (owned, borrowed, rented or bought — the first of the
  /// three
  /// checkboxes both reference spreadsheets share, in the order they use: got it, ready, returned).
  BoolColumn get isSecured => boolean().withDefault(const Constant(false))();

  /// Tell whether this element is ready for the shoot (e.g. loaded on the truck).
  BoolColumn get isReadyForShoot => boolean().withDefault(const Constant(false))();

  /// Tell whether this element has been returned (to its owner, its rental house) after the shoot.
  BoolColumn get isReturned => boolean().withDefault(const Constant(false))();

  /// Get the day a rented or borrowed element has to go back, or null while none is said. Stored,
  /// like every other date of the project, as the instant of the local midnight, so a device in
  /// another time zone can read the neighbouring day.
  DateTimeColumn get returnDate => dateTime().nullable()();

  /// Get the time it has to go back, in minutes since midnight on the lender's own clock, or null
  /// for no particular time.
  IntColumn get returnMinute => integer().nullable()();

  /// Get the cost of this element, in cents, or null while unknown. Read by the budget mode later;
  /// written here because this is where the information exists.
  IntColumn get cost => integer().nullable()();

  /// Tell why this element is needed, free text — the reference sheets' "Pourquoi ?".
  TextColumn get purposeNotes => text().withDefault(const Constant(''))();

  /// Get free-form notes about this element.
  TextColumn get notes => text().withDefault(const Constant(''))();

  /// Get this element's photo, or null while there is none. → [OcptAssetsTable]
  TextColumn get photoAssetId => text().nullable().references(OcptAssetsTable, #id)();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
