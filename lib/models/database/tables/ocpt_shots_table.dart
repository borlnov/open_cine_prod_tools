// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_shot_check_reason_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_shot_status_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_sound_only_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_scenes_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_screenplays_table.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_check_reason.dart';

/// A single shot of a screenplay's shot list (découpage technique).
///
/// A shot belongs to a scene ([sceneId]), which the shot list treats as its "sequence": a
/// sequence is strictly a screenplay scene, never a free-standing row of its own. The shot
/// **code** shown to the user (e.g. `4/2`) is never stored here: it is derived at read time from
/// the scene's number and this shot's rank among its group as [sortKey] orders it, so it is always
/// in step with the scene index and with every insertion, deletion and reorder.
@DataClassName('OcptShotRow')
class OcptShotsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptShotsTable}
  @override
  String get tableName => 'shots';

  /// Get the stable, unique id of this shot (a UUID).
  TextColumn get id => text()();

  /// Get the screenplay this shot belongs to: the shot list is per screenplay, like the scene
  /// index.
  TextColumn get screenplayId => text().references(OcptScreenplaysTable, #id)();

  /// Get the scene this shot belongs to, or null if the scene was deleted from the screenplay: the
  /// shot is then orphaned rather than destroyed (see [orphanedHeading]).
  TextColumn get sceneId => text().nullable().references(OcptScenesTable, #id)();

  /// Get the heading the scene had at the moment it was deleted, so an orphaned shot still shows
  /// which scene it used to belong to. Null while [sceneId] is still set.
  TextColumn get orphanedHeading => text().nullable()();

  /// {@template open_cine_prod_tools.position}
  /// Get the rank this row had within its group when it was inserted. **No longer what orders the
  /// group** — [sortKey] is.
  ///
  /// It is kept, stamped once at insertion and never renumbered afterwards, only because
  /// `docs/adr/0007-schema-migration-policy.md` forbids dropping a column in place and
  /// `docs/adr/0010-sync-ready-data-model-prerequisites.md` leaves its retirement to a deliberate
  /// breaking version. Code touching order reads [sortKey]; nothing should read this.
  /// {@endtemplate}
  IntColumn get position => integer()();

  /// {@template open_cine_prod_tools.sortKey}
  /// Get the fractional index this row is ordered by within its group: a string sorting strictly
  /// between its two neighbours' own keys.
  ///
  /// This is what makes an insertion or a move write **exactly one row**
  /// (`docs/adr/0010-sync-ready-data-model-prerequisites.md`): the dense `position` renumbering it
  /// replaced turned one user action into as many candidate conflicts as the group had rows, and
  /// made two concurrent insertions at the same index collide instead of coexisting. See
  /// `lib/models/rules/ocpt_fractional_key.dart` for how a key is allocated.
  /// {@endtemplate}
  TextColumn get sortKey => text().withDefault(const Constant(''))();

  /// Get the shot size ("valeur de plan"), free text.
  TextColumn get shotSize => text().withDefault(const Constant(''))();

  /// Get the short abbreviation of [shotSize] (`PM` for a "Plan moyen", `GP` for a "Gros plan"),
  /// free
  /// text, empty until deduced or typed.
  ///
  /// It exists because [shotSize] is deliberately free text and the shot **code** is only
  /// `<scene number>/<rank>`: neither of them gives the two or three characters a document
  /// annotating the screenplay in its margins has room for. The scenario coverage export labels
  /// each of its bars `<abbreviation><code>` (`PM1/1`) when a shot has one, and `<code>` alone
  /// when it hasn't.
  TextColumn get abbreviation => text().withDefault(const Constant(''))();

  /// Get the framing and composition ("angle et composition du cadre"), free text.
  TextColumn get framing => text().withDefault(const Constant(''))();

  /// Get the camera move ("mouvement d'appareil"), free text.
  TextColumn get cameraMove => text().withDefault(const Constant(''))();

  /// Get the lens/focal length ("focale / objectif"), free text.
  TextColumn get lens => text().withDefault(const Constant(''))();

  /// Get the recording format/frame rate (e.g. `4K · 25 fps`), free text.
  TextColumn get recordingFormat => text().withDefault(const Constant(''))();

  /// Get the estimated duration of the shot, in milliseconds, rendered `m:ss`; null until
  /// estimated.
  IntColumn get estimatedDurationMs => integer().nullable()();

  /// Get the legacy shooting day, **blank and unwritten from schema version 11 on**, kept only
  /// because
  /// `docs/adr/0010-sync-ready-data-model-prerequisites.md` does not allow dropping a synchronised
  /// column — exactly the way `position` is kept past the version that stopped ordering by it. A
  /// shot's shooting day is read out of `shooting_day_blocks` now: the schedule's placement is the
  /// only truth, and the v11 migration erases whatever free text this column held, since dates are
  /// mandatory there and a `J3` typed by hand carries none to migrate from.
  TextColumn get shootingDay => text().nullable()();

  /// Get the number of takes planned for this shot; null until planned.
  IntColumn get plannedTakes => integer().nullable()();

  /// Get the sound notes for this shot, free text.
  TextColumn get sound => text().withDefault(const Constant(''))();

  /// Get the shooting status of this shot.
  // The stored literal below must match `OcptShotStatus.toShoot.name` exactly: `withDefault`
  // requires a `Constant` of the column's raw SQL type, and an enum's `.name` getter is not a
  // compile-time constant expression, so it cannot be used inside `const Constant(...)` directly.
  TextColumn get status =>
      text().map(const OcptShotStatusConverter()).withDefault(const Constant('toShoot'))();

  /// Get the difficulty of the set/location, on a 0-5 scale.
  IntColumn get difficultySet => integer().withDefault(const Constant(1))();

  /// Get the difficulty of the camera move, on a 0-5 scale.
  IntColumn get difficultyCamera => integer().withDefault(const Constant(1))();

  /// Get the difficulty of the acting, on a 0-5 scale.
  IntColumn get difficultyActing => integer().withDefault(const Constant(1))();

  /// Get the difficulty of the sound recording, on a 0-5 scale.
  IntColumn get difficultySound => integer().withDefault(const Constant(1))();

  /// Tell whether this shot is planned to be shot without sound (a "MOS" shot, *plan muet*): no
  /// sound is recorded for it, whatever its [sound] note says.
  ///
  /// Added by schema version 7 (`ocptMigrateToSchemaV7`); an older row reads `false`.
  BoolColumn get isMos => boolean().withDefault(const Constant(false))();

  /// Get what this row records when it is a planned **sound-only take**, or null for an ordinary
  /// image shot.
  ///
  /// A sound-only take is a row of the shot list with no camera: it is placed in the schedule like
  /// a shot, and numbered by its own series within its scene (`2 · Sound only 1`), counted off
  /// [sortKey] at read time just as a shot's code is. For such a row [shotSize] holds its title
  /// (what the inspector labels *Title*), the camera columns stay empty, and no storyboard panel,
  /// floor plan symbol or coverage range is ever attached.
  ///
  /// Added by schema version 7 (`ocptMigrateToSchemaV7`).
  TextColumn get soundOnlyKind => text().nullable().map(const OcptSoundOnlyKindConverter())();

  /// Get the director's notes for this shot, free multi-line text.
  TextColumn get notes => text().withDefault(const Constant(''))();

  /// Get the location scouting notes for this shot, free multi-line text: a deliberate placeholder
  /// for a
  /// future locations module rather than a modelled relation.
  TextColumn get locationNotes => text().withDefault(const Constant(''))();

  /// Tell whether this shot needs checking by a human before it can be trusted (see [checkReason]).
  BoolColumn get needsCheck => boolean().withDefault(const Constant(false))();

  /// Tell why [needsCheck] is set, or null while it is false. See [OcptShotCheckReason] for why
  /// this
  /// is a stable reason code rather than a localised string.
  TextColumn get checkReason => text().nullable().map(const OcptShotCheckReasonConverter())();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
