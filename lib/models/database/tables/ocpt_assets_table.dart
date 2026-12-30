// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_asset_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_day_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_on_set_topic_converter.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_budget_entries_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_elements_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_locations_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_people_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_scenes_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_shots_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_takes_table.dart';

/// A binary file a project refers to — a headshot, a scouting photo, a signed release, a
/// storyboard image — **by path, never by embedding it**: see
/// `docs/adr/0013-binary-assets-referenced-by-path.md` for the full argument. No byte of an image
/// or a document ever enters the `.ocpt`.
///
/// A file added through the app is a copy it owns beside the project
/// (`docs/adr/0046-every-file-of-a-project-is-its-own.md`). A row written before that may still be
/// a **reference**: [path] is then an absolute path on the machine that recorded it, to a file of
/// the user's that the app never moves or writes. Either way a path may resolve to nothing on a
/// given machine — that is a normal state, not an error, and the UI says so rather than treating
/// the absence as a failure to report.
///
/// Exactly one of [personId], [locationId], [elementId] or [budgetEntryId] is set, naming this
/// asset's subject; which one tells a reader what kind of thumbnail to attempt alongside [kind].
/// [budgetEntryId] is the odd one of the four in one respect: the row it names is not a subject
/// with a photo of its own, but the journal movement this document evidences — a receipt asset's
/// "subject" is the entry it is the voucher *for*.
///
/// **Two kinds set none of the four**: `OcptAssetKind.storyboardPanelImage` and
/// `OcptAssetKind.floorPlanUnderlay`. Their owner points at the
/// asset instead of the asset pointing back — `storyboard_panels.imageAssetId`,
/// `floor_plan_sets.underlayAssetId` — so a row of either kind has nothing to list from the asset's
/// side, and sets none of the four rather than gaining a fifth.
///
/// **Three kinds are files the app owns** (`docs/adr/0039-owned-photos-next-to-the-project.md`):
/// `OcptAssetKind.onSetPhoto`, `OcptAssetKind.storyboardPanelImage` and
/// `OcptAssetKind.floorPlanUnderlay`. Their [path] is **relative to the `.ocpt`**
/// (`assets/<assetId>/<digest>.jpg`, its thumbnail the sibling `….thumb.jpg`), the app wrote the
/// file once and never modifies or deletes it, and removing its owner tombstones the row and leaves
/// the file. A storyboard image or an underlay added before the app kept its own copy still holds
/// an absolute path, read as any reference is. The [label] of an owned storyboard image or underlay
/// is the name of the file it was imported from. An on-set photo sets none of the four owners
/// above: it is about exactly one of [sceneId], [shotId] and [takeId], carries the topic and the
/// character that tell the continuity view where to list it, and [label] is its caption.
///
/// **Expect noise from `build_runner`.** The first three of those columns point back at tables that
/// themselves point here (`people.photoAssetId`, `locations.permitAssetId`,
/// `elements.photoAssetId`), so the schema holds a genuine foreign-key cycle. `drift_dev` logs an
/// `Internal error while deserializing … This is a bug in drift_dev!` for each one, then recovers
/// and emits correct code: a generation from a cold cache produces a database every test and every
/// migration path passes against. SQLite has no objection either — it only checks a foreign key at
/// the write that would violate it, never at `CREATE TABLE`, which is also what lets the migration
/// create these tables in any order. Do not try to break the cycle by dropping one side: an asset
/// has to know its subject for a location's fourteen scouting photos to be listable, and a person
/// has to name *which* of their assets is the headshot. [budgetEntryId] closes no cycle of its
/// own — `budget_entries` never references `assets` back — but the same `CREATE TABLE`-time
/// leniency is what lets it exist regardless of which of the two tables the migration or `onCreate`
/// happens to create first.
@DataClassName('OcptAssetRow')
class OcptAssetsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptAssetsTable}
  @override
  String get tableName => 'assets';

  /// Get the stable, unique id of this asset (a UUID).
  TextColumn get id => text()();

  /// Get what subject this asset illustrates or documents.
  TextColumn get kind => text().map(const OcptAssetKindConverter())();

  /// Get the path of the file: absolute for a referenced file, relative to the project file for a
  /// file the app owns. See the class doc comment: nothing outside the service that resolves an
  /// asset may read this column directly, or the day the app stops storing bytes this way, every
  /// call site would have to change instead of just that service.
  TextColumn get path => text()();

  /// Get a user-facing label for this asset, free text.
  TextColumn get label => text().withDefault(const Constant(''))();

  /// Get the date and time at which this asset reference was added.
  DateTimeColumn get addedAt => dateTime()();

  /// {@macro open_cine_prod_tools.sortKey}
  TextColumn get sortKey => text().withDefault(const Constant(''))();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// Get the person this asset belongs to, or null.
  TextColumn get personId => text().nullable().references(OcptPeopleTable, #id)();

  /// Get the location this asset belongs to, or null.
  TextColumn get locationId => text().nullable().references(OcptLocationsTable, #id)();

  /// Get the element this asset belongs to, or null.
  TextColumn get elementId => text().nullable().references(OcptElementsTable, #id)();

  /// Get the journal entry this asset is the voucher for, or null. → [OcptBudgetEntriesTable]
  ///
  /// Set on an `OcptAssetKind.receipt` asset, and left null on every other kind — see the class doc
  /// comment for why this is different in nature from [personId]/[locationId]/[elementId] even
  /// though it fills the same "exactly one of four" slot.
  TextColumn get budgetEntryId => text().nullable().references(OcptBudgetEntriesTable, #id)();

  /// Get the date this asset's document becomes valid, or null. Meaningful for a document with a
  /// validity window — a filming permit runs from a date to a date — and meaningless for a photo,
  /// which carries it as null forever.
  ///
  /// **Nullable, and deliberately so: null means "nobody has recorded one", never "valid from the
  /// start of time".** This is about the *document* the asset stands for, never about the
  /// referenced file on disk — the app never opens it (`docs/adr/0013-binary-assets-referenced-by-
  /// path.md`) and has no way to read a date off it. The permit alert that reads this pair
  /// (`OcptSchedulePermitNotValidAlert`) fires only when both a window is recorded and the day
  /// being checked falls outside it, and stays silent otherwise: the same reading
  /// `people.maxDailyPresenceMinutes` and a location declaring no availability window already have
  /// — absence of data is not a claim that nothing is required.
  TextColumn get validFrom => text().nullable().map(const OcptDayConverter())();

  /// Get the date this asset's document stops being valid, or null. See [validFrom].
  TextColumn get validUntil => text().nullable().map(const OcptDayConverter())();

  /// Get the sequence this on-set photo is about, or null. Exactly one of [sceneId], [shotId] and
  /// [takeId] is set on an `OcptAssetKind.onSetPhoto`, and none on any other kind.
  ///
  /// Added by schema version 7 (`ocptMigrateToSchemaV7`).
  TextColumn get sceneId => text().nullable().references(OcptScenesTable, #id)();

  /// Get the shot this on-set photo is about, or null. See [sceneId].
  TextColumn get shotId => text().nullable().references(OcptShotsTable, #id)();

  /// Get the take this on-set photo is about, or null. See [sceneId].
  TextColumn get takeId => text().nullable().references(OcptTakesTable, #id)();

  /// Get the character this on-set photo shows, or null when it names none.
  ///
  /// A plain column rather than a foreign key: the roles table already reaches this one through
  /// its own photo, and drift leaves a reference that closes such a loop out of the schema.
  TextColumn get roleId => text().nullable()();

  /// Get the topic this on-set photo is listed under, or null on any other kind.
  TextColumn get topic => text().nullable().map(const OcptOnSetTopicConverter())();

  /// Get the SHA-256 of the image file of a file the app owns, as lowercase hex, or null on a
  /// referenced file. It names the file's bytes, whichever device holds them.
  TextColumn get contentDigest => text().nullable()();

  /// Get the SHA-256 of the thumbnail file of a file the app owns, as lowercase hex, or null.
  TextColumn get thumbnailDigest => text().nullable()();

  /// Get the size in bytes of the image file of a file the app owns, or null.
  IntColumn get byteLength => integer().nullable()();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
