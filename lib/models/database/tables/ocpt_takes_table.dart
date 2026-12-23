// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_sound_only_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_take_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_take_verdict_converter.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_locations_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_sets_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_shooting_days_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_shots_table.dart';

/// One take of a shot, as the on-set mode records it: schema version 7's addition.
///
/// A take's [id] is **deterministic** (`ocptDeterministicLinkId` over the table, the shot and the
/// take number): two devices that each create take 4 of the same shot without seeing one another
/// write the same row, and the per-column merge settles what each typed. For the same reason a take
/// whose number was given back (the last one was deleted) and then taken again **rewrites the row
/// of that id** with fresh values rather than adding a second one.
///
/// [takeNumber] is the number announced on the slate: it is never edited. The number of the next
/// take is the highest number among the shot's live takes, plus one; it is computed, never stored.
///
/// A take belongs to the shooting day it was made on ([shootingDayId]), so a shot shot again on
/// another day keeps the takes of the first one.
///
/// **A take may record sound alone** ([kind]). The take of a *planned* sound-only shot is keyed
/// like a picture take, over its shot and its number, with the nature and the label of the shot
/// copied onto it. A sound-only take **improvised** on set has an id over the shooting day, the
/// word `sound` and its number, which counts per day whatever the nature; its [shotId],
/// [relatedTakeId], [locationId] and [setId] are optional attachments the script supervisor can
/// change, and its sequences are the live rows of `take_scenes`.
@DataClassName('OcptTakeRow')
class OcptTakesTable extends Table {
  /// {@macro open_cine_prod_tools.OcptTakesTable}
  @override
  String get tableName => 'takes';

  /// Get the deterministic, unique id of this take — see this class's own doc comment.
  TextColumn get id => text()();

  /// Get what this take records: a picture, or sound alone.
  // The stored literal below must match `OcptTakeKind.picture.name` exactly, for the reason
  // `shots.status` spells out.
  TextColumn get kind =>
      text().map(const OcptTakeKindConverter()).withDefault(const Constant('picture'))();

  /// Get the nature of a sound-only take, or null for a picture take.
  TextColumn get soundOnlyKind => text().nullable().map(const OcptSoundOnlyKindConverter())();

  /// Get the shot this take is a take of. A sound-only take improvised on set holds the shot it
  /// is attached to, if any, which is not the shot it is a take of.
  TextColumn get shotId => text().nullable().references(OcptShotsTable, #id)();

  /// Get the take an improvised sound-only take completes, or null.
  TextColumn get relatedTakeId => text().nullable().references(OcptTakesTable, #id)();

  /// Get the location an improvised sound-only take is attached to, or null.
  TextColumn get locationId => text().nullable().references(OcptLocationsTable, #id)();

  /// Get the set an improvised sound-only take is attached to, or null.
  TextColumn get setId => text().nullable().references(OcptSetsTable, #id)();

  /// Get the free label of a sound-only take ("Village, place du marché"), or an empty text.
  TextColumn get label => text().withDefault(const Constant(''))();

  /// Get the number announced for this take, never edited.
  IntColumn get takeNumber => integer()();

  /// Get the shooting day this take was made on.
  TextColumn get shootingDayId => text().references(OcptShootingDaysTable, #id)();

  /// Get what the script supervisor decided about this take.
  // The stored literal below must match `OcptTakeVerdict.undecided.name` exactly, for the reason
  // `shots.status` spells out.
  TextColumn get result =>
      text().map(const OcptTakeVerdictConverter()).withDefault(const Constant('undecided'))();

  /// Get whether the director keeps this take for the edit: a shot may have several circled takes.
  BoolColumn get isCircled => boolean().withDefault(const Constant(false))();

  /// Get whether this take was shot without sound, as its shot was planned when it was created.
  BoolColumn get isMos => boolean().withDefault(const Constant(false))();

  /// Get how long the take ran in milliseconds, or null while it was not timed.
  IntColumn get durationMs => integer().nullable()();

  /// Get the wall-clock time this take was created at.
  DateTimeColumn get recordedAt => dateTime()();

  /// {@macro open_cine_prod_tools.sortKey}
  TextColumn get sortKey => text().withDefault(const Constant(''))();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
