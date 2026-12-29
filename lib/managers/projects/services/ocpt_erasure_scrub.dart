// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alerts.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_erased_changeset_strip.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_erased_conflict_values.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_person_links.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';
import 'package:open_cine_prod_tools/types/ocpt_image_rights_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

/// What a scrub looks at again: everything, or only what changed since the last one.
///
/// A scrub that runs after every changeset touching what an erasure concerns must not read every
/// parked payload and every conflict each time: the payloads are stripped when they are parked and
/// when a person is erased, so only a **new fact** says they must be read again, and a conflict or
/// a decision is only a candidate when the changeset brought it.
class OcptScrubScope {
  /// The scope of a scrub that reads everything.
  static const everything = OcptScrubScope();

  /// The people whose data the parked payloads are stripped of, or null for every erased person.
  final Set<String>? parkedErasedIds;

  /// The conflicts looked at, or null for every conflict.
  final Set<String>? conflictIds;

  /// The decisions looked at besides those of the conflicts above, or null for every decision.
  final Set<String>? decisionIds;

  /// Class constructor
  const OcptScrubScope({this.parkedErasedIds, this.conflictIds, this.decisionIds});
}

/// What keeps an erased person out of what this replica holds, however it came to hold it.
///
/// Deleting a person erases their data, and an erasure travels as ordinary stamped writes: the
/// person's row blanked and tombstoned, their own rows tombstoned, and the **fact** of the erasure
/// (`person_erasures`, grow-only) written with them. Only that fact drives this: a person row
/// tombstoned by a version restore is not erased, and undoing the restore brings them back.
/// Another replica that edited the person concurrently, or that detected a conflict about them, can
/// bring something back with per-column writes of a higher version, or with a conflict or a
/// decision that holds the value it set aside. After a changeset that can have done so, and in the
/// erasure itself, this blanks again, as stamped writes (deterministic, and idempotent: a row
/// already blank is left alone, so replicas that all do it converge and then stay quiet):
///
/// - the person's row, and the rows only they own (positions, skills, unavailabilities,
///   candidacies, assets), with the same columns the erasure empties; the roles cast with them are
///   uncast;
/// - every conflict about the person, their rows, or holding their id in a value, and every
///   decision about such a conflict: emptied of every value and tombstoned;
/// - the payloads of the parked changesets that can be read as JSON: what concerns the person's
///   own rows is blanked (never dropped: a row's insert that goes missing never applies), when the
///   changeset is parked and when the person is erased. A payload
///   that is not JSON cannot be read and is left as it is, as are the parts of a conflict row
///   that say nothing of the person on their own;
/// - the person is recorded in `local_erasures`, so that restoring a version on this replica
///   never brings them back.
class OcptErasureScrub {
  /// The write `OcptPeopleService.deletePerson` uses to blank a person's personal columns.
  ///
  /// **Every column of `people` is blanked, except the four that are not personal data**: `id`
  /// (an opaque identifier, needed for the tombstone to mean anything), `sortKey` (list ordering,
  /// carries no information about the person), `isDeleted` (the tombstone itself, set to true
  /// rather than blanked) and `colorIndex` (an arbitrary palette index, not personal data). Every
  /// other column — name, contact details, address, birth date, transport/accommodation/travel
  /// notes, diet, allergies, measurements, sizes, HMC notes, image rights status/date/asset, free
  /// notes — held
  /// something about the person and is reset to its table default (empty string, `null`, or
  /// [OcptImageRightsStatus.notApplicable] for the one enum column) in this single write.
  /// `maxDailyPresenceMinutes` is blanked with them: it is personal data of the same nature as
  /// `minorNotes`, the two constraints being thought about together on the sheet.
  /// `commuteKmMilli`/`mileageRateId` are blanked for the same reason: a one-way commute distance
  /// says roughly where somebody lives, which is exactly the kind of fact this erasure exists to
  /// take out of the file.
  static const personErasureCompanion = OcptPeopleTableCompanion(
    isDeleted: Value(true),
    firstName: Value(''),
    lastName: Value(''),
    email: Value(''),
    phone: Value(''),
    addressLine1: Value(''),
    addressLine2: Value(''),
    postalCode: Value(''),
    city: Value(''),
    region: Value(''),
    country: Value(''),
    birthDate: Value(null),
    minorNotes: Value(''),
    maxDailyPresenceMinutes: Value(null),
    isTransportAutonomous: Value(null),
    accommodationNotes: Value(''),
    travelNotes: Value(''),
    dietaryNotes: Value(''),
    allergies: Value(''),
    measurementHeight: Value(''),
    measurementChest: Value(''),
    measurementWaist: Value(''),
    measurementHips: Value(''),
    sizeTop: Value(''),
    sizeBottom: Value(''),
    sizeShoes: Value(''),
    hmcNotes: Value(''),
    imageRightsStatus: Value(OcptImageRightsStatus.notApplicable),
    imageRightsDate: Value(null),
    imageRightsAssetId: Value(null),
    photoAssetId: Value(null),
    notes: Value(''),
    commuteKmMilli: Value(null),
    mileageRateId: Value(null),
  );

  /// The tables a changeset touching one of them can bring an erased person's data back through.
  static final touchingTables = {
    'people',
    'sync_conflicts',
    'sync_conflict_decisions',
    'person_erasures',
    'dismissed_alerts',
    'roles',
    ...ocptPersonOwnedColumns.keys,
  };

  /// Class constructor
  const OcptErasureScrub._();

  /// Get the ids of the people erased: what `person_erasures` holds.
  static Future<List<String>> erasedIdsOf(OcptProjectDatabase database) async => [
    for (final row in await database.customSelect('SELECT person_id FROM person_erasures').get())
      row.read<String>('person_id'),
  ];

  /// Scrub every erased person of [database] out of it, writing as [ownDeviceId]. Answers how many
  /// rows it wrote.
  static Future<int> scrub({
    required OcptProjectDatabase database,
    required String ownDeviceId,
    OcptScrubScope scope = OcptScrubScope.everything,
  }) async {
    final erased = await erasedIdsOf(database);
    if (erased.isEmpty) {
      return 0;
    }

    final stamps = await OcptRowStampService.seed(database: database, deviceId: ownDeviceId);
    var written = 0;

    for (final id in erased) {
      final row = await (database.select(
        database.ocptPeopleTable,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      if (row == null) {
        continue;
      }
      final next = row.copyWithCompanion(personErasureCompanion);
      if (next != row) {
        written++;
      }
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptPeopleTable,
        rowId: id,
        current: row,
        next: next,
        stamps: stamps,
      );
      await database
          .into(database.ocptLocalErasuresTable)
          .insert(
            OcptLocalErasuresTableCompanion.insert(personId: id, erasedAt: DateTime.now()),
            mode: InsertMode.insertOrIgnore,
          );
    }

    written += await _scrubOwnedRows(database, stamps, erased);
    written += await _scrubCastRoles(database, stamps, erased);
    written += await _scrubDismissedAlerts(database, stamps, erased);
    written += await scrubConflicts(
      database: database,
      stamps: stamps,
      erasedIds: erased,
      scope: scope,
    );
    await stripParked(database: database, erasedIds: scope.parkedErasedIds ?? erased.toSet());
    await stamps.flush(database);

    return written;
  }

  /// Blank what concerns [erasedIds] in the payloads of the parked changesets that can be read
  /// as JSON, whatever the reason they were parked for.
  static Future<void> stripParked({
    required OcptProjectDatabase database,
    required Set<String> erasedIds,
  }) async {
    if (erasedIds.isEmpty) {
      return;
    }

    for (final row in await database.select(database.ocptSyncParkedChangesetsTable).get()) {
      final stripped = await stripPayload(
        database: database,
        payload: row.payload,
        erasedIds: erasedIds,
      );
      if (stripped != null) {
        await (database.update(database.ocptSyncParkedChangesetsTable)..where(
              (table) => table.relayId.equals(row.relayId) & table.sequence.equals(row.sequence),
            ))
            .write(OcptSyncParkedChangesetsTableCompanion(payload: Value(stripped)));
      }
    }
  }

  /// Get [payload], a changeset's bytes, with what concerns [erasedIds] blanked, or null when
  /// there is nothing to take out or the bytes are not JSON. With no [erasedIds] given, the people
  /// of `person_erasures` are the ones.
  static Future<Uint8List?> stripPayload({
    required OcptProjectDatabase database,
    required Uint8List payload,
    Set<String>? erasedIds,
  }) async {
    final erased = erasedIds ?? (await erasedIdsOf(database)).toSet();
    if (erased.isEmpty) {
      return null;
    }

    final json = ocptDecodeChangesetJson(payload);
    final stamps = json?['fieldStamps'];
    Uint8List? stripped;
    if (json != null && stamps is List) {
      final owners = <(String, String), String>{};
      for (final MapEntry(key: tableName, value: personColumn) in ocptPersonOwnedColumns.entries) {
        final ids = {
          for (final stamp in stamps)
            if (stamp is Map<String, dynamic> &&
                stamp['tableName'] == tableName &&
                stamp['rowId'] is String)
              stamp['rowId'] as String,
        };
        if (ids.isEmpty) {
          continue;
        }
        final rows = await database
            .customSelect(
              'SELECT id, $personColumn AS owner FROM $tableName '
              'WHERE id IN (${ids.map((_) => '?').join(', ')})',
              variables: [for (final id in ids) Variable<String>(id)],
            )
            .get();
        // A row may name no person: the document of a location, say, is nobody's.
        for (final row in rows) {
          final owner = row.readNullable<String>('owner');
          if (owner != null) {
            owners[(tableName, row.read<String>('id'))] = owner;
          }
        }
      }

      final conflictIds = {
        for (final stamp in stamps)
          if (stamp is Map<String, dynamic> &&
              stamp['tableName'] == 'sync_conflicts' &&
              stamp['rowId'] is String)
            stamp['rowId'] as String,
      };
      final decisionIds = {
        for (final stamp in stamps)
          if (stamp is Map<String, dynamic> &&
              stamp['tableName'] == 'sync_conflict_decisions' &&
              stamp['rowId'] is String)
            stamp['rowId'] as String,
      };
      final localConflicts = <String, OcptStripConflictRef>{};
      final localDecisionConflicts = <String, String>{};
      if (decisionIds.isNotEmpty) {
        final rows = await database
            .customSelect(
              'SELECT id, conflict_id FROM sync_conflict_decisions '
              'WHERE id IN (${decisionIds.map((_) => '?').join(', ')})',
              variables: [for (final id in decisionIds) Variable<String>(id)],
            )
            .get();
        for (final row in rows) {
          localDecisionConflicts[row.read<String>('id')] = row.read<String>('conflict_id');
        }
      }
      final wanted = {...conflictIds, ...localDecisionConflicts.values};
      if (wanted.isNotEmpty) {
        final rows = await database
            .customSelect(
              'SELECT id, target_table_name, row_id, is_deleted FROM sync_conflicts '
              'WHERE id IN (${wanted.map((_) => '?').join(', ')})',
              variables: [for (final id in wanted) Variable<String>(id)],
            )
            .get();
        for (final row in rows) {
          localConflicts[row.read<String>('id')] = (
            tableName: row.read<String>('target_table_name'),
            rowId: row.read<String>('row_id'),
            isDeleted: row.read<bool>('is_deleted'),
          );
        }
      }

      final result = ocptStripErasedFromChangeset(
        json: json,
        erasedPersonIds: erased,
        localOwners: owners,
        erasedPersonValues: _erasedPersonValues(),
        localConflicts: localConflicts,
        localDecisionConflicts: localDecisionConflicts,
      );
      if (result.changed) {
        stripped = Uint8List.fromList(utf8.encode(jsonEncode(result.json)));
      }
    }

    return stripped;
  }

  /// Blank and tombstone the conflicts about [erasedIds], then the decisions about them, through
  /// [stamps]. Answers how many rows it wrote.
  static Future<int> scrubConflicts({
    required OcptProjectDatabase database,
    required OcptRowStampService stamps,
    required List<String> erasedIds,
    OcptScrubScope scope = OcptScrubScope.everything,
  }) async {
    final erased = erasedIds;
    final erasedSet = erased.toSet();
    var written = 0;

    final conflictIds = scope.conflictIds;
    final live =
        await (database.select(database.ocptSyncConflictsTable)..where(
              (table) =>
                  table.isDeleted.not() &
                  (conflictIds == null ? const Constant(true) : table.id.isIn(conflictIds)),
            ))
            .get();
    for (final conflict in live) {
      if (!await _concerns(database, conflict, erasedSet)) {
        final kept = conflict.kind == OcptSyncConflictKind.editVersusDelete
            ? ocptWithoutErasedEntries(conflict.loserText, erasedSet)
            : null;
        if (kept != null) {
          // A card about another row: only the edited value that names the person goes.
          await OcptRowStampService.writeAndStamp(
            database: database,
            table: database.ocptSyncConflictsTable,
            rowId: conflict.id,
            current: conflict,
            next: conflict.copyWith(loserText: kept),
            stamps: stamps,
          );
          written++;
        }
        continue;
      }
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptSyncConflictsTable,
        rowId: conflict.id,
        current: conflict,
        next: conflict.copyWith(
          baseText: '',
          winnerText: '',
          loserText: '',
          contextBefore: '',
          contextAfter: '',
          isDeleted: true,
        ),
        stamps: stamps,
      );
      written++;
    }

    final decisionIds = scope.decisionIds;
    final restriction = conflictIds == null || decisionIds == null
        ? ''
        : 'AND (d.conflict_id IN (${[for (final _ in conflictIds) '?'].join(', ')}) '
              'OR d.id IN (${[for (final _ in decisionIds) '?'].join(', ')}))';
    final decisions = await database
        .customSelect(
          'SELECT d.id AS id FROM sync_conflict_decisions d '
          'JOIN sync_conflicts c ON c.id = d.conflict_id '
          'WHERE c.is_deleted = 1 AND d.is_deleted = 0 $restriction',
          variables: restriction.isEmpty
              ? const []
              : [
                  for (final id in conflictIds!) Variable<String>(id),
                  for (final id in decisionIds!) Variable<String>(id),
                ],
        )
        .get();
    for (final row in decisions) {
      final decision = await (database.select(
        database.ocptSyncConflictDecisionsTable,
      )..where((table) => table.id.equals(row.read<String>('id')))).getSingle();
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptSyncConflictDecisionsTable,
        rowId: decision.id,
        current: decision,
        next: decision.copyWith(
          outcomeText: '',
          outcomeDigest: '',
          discardedText: '',
          isDeleted: true,
        ),
        stamps: stamps,
      );
      written++;
    }

    return written;
  }

  /// Get the raw value the erasure gives each column of a person, by Dart column name: what a
  /// stamp of the person's row is blanked to.
  static Map<String, Object?> _erasedPersonValues() => {
    for (final entry in personErasureCompanion.toColumns(false).entries)
      ocptDartFieldName(entry.key): entry.value is Variable
          ? (entry.value as Variable).value
          : null,
  };

  /// Tombstone and blank the rows only an erased person owns.
  static Future<int> _scrubOwnedRows(
    OcptProjectDatabase database,
    OcptRowStampService stamps,
    List<String> erased,
  ) async {
    var written = 0;
    final marks = erased.map((_) => '?').join(', ');
    for (final MapEntry(key: tableName, value: personColumn) in ocptPersonOwnedColumns.entries) {
      final blanked = ocptPersonOwnedBlankedColumns[tableName]!;
      final dirty = [
        'is_deleted = 0',
        for (final column in blanked.keys) "$column <> ''",
      ].join(' OR ');
      final rows = await database
          .customSelect(
            'SELECT id FROM $tableName WHERE $personColumn IN ($marks) AND ($dirty)',
            variables: [for (final id in erased) Variable<String>(id)],
          )
          .get();
      for (final row in rows) {
        final id = row.read<String>('id');
        final sets = ['is_deleted = 1', for (final column in blanked.keys) "$column = ''"];
        await database.customUpdate(
          'UPDATE $tableName SET ${sets.join(', ')} WHERE id = ?',
          variables: [Variable<String>(id)],
        );
        stamps.stampColumns(
          tableName: tableName,
          rowId: id,
          columnNames: ['isDeleted', ...blanked.keys],
        );
        written++;
      }
    }

    return written;
  }

  /// Uncast the roles an erased person is cast in.
  static Future<int> _scrubCastRoles(
    OcptProjectDatabase database,
    OcptRowStampService stamps,
    List<String> erased,
  ) async {
    final rows = await database
        .customSelect(
          'SELECT id FROM roles WHERE person_id IN (${erased.map((_) => '?').join(', ')})',
          variables: [for (final id in erased) Variable<String>(id)],
        )
        .get();
    for (final row in rows) {
      final id = row.read<String>('id');
      await database.customUpdate(
        'UPDATE roles SET person_id = NULL WHERE id = ?',
        variables: [Variable<String>(id)],
      );
      stamps.stampColumns(tableName: 'roles', rowId: id, columnNames: ['personId']);
    }

    return rows.length;
  }

  /// Tombstone the dismissed alerts that compared a person of [erased]: a key made of what the
  /// alert compared must not outlive the person it was made of.
  static Future<int> _scrubDismissedAlerts(
    OcptProjectDatabase database,
    OcptRowStampService stamps,
    List<String> erased,
  ) async {
    final tags = {for (final id in erased) ocptPersonTag(id)};
    final rows = await (database.select(
      database.ocptDismissedAlertsTable,
    )..where((table) => table.isDeleted.not() & table.personTags.equals('').not())).get();
    var written = 0;
    for (final row in rows) {
      if (!row.personTags.split(' ').any(tags.contains)) {
        continue;
      }

      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptDismissedAlertsTable,
        rowId: row.alertKey,
        current: row,
        next: row.copyWith(isDeleted: true),
        stamps: stamps,
      );
      written++;
    }

    return written;
  }

  /// Tell whether [conflict] is about a person of [erased]: its row is theirs or one only they
  /// own, or a value it kept holds their id. A row that merely links them is not.
  static Future<bool> _concerns(
    OcptProjectDatabase database,
    OcptSyncConflictRow conflict,
    Set<String> erased,
  ) async {
    // A single column's value that is the person's id; a card's edited values are handled apart,
    // entry by entry.
    var concerns =
        (conflict.targetTableName == 'people' && erased.contains(conflict.rowId)) ||
        (conflict.kind != OcptSyncConflictKind.editVersusDelete &&
            [
              conflict.winnerText,
              conflict.loserText,
              conflict.baseText,
            ].any((value) => ocptValueIsErasedPerson(value, erased)));
    final column = ocptPersonOwnedColumns[conflict.targetTableName];
    if (!concerns && column != null) {
      final row = await database
          .customSelect(
            'SELECT $column AS owner FROM "${conflict.targetTableName}" WHERE id = ?',
            variables: [Variable<String>(conflict.rowId)],
          )
          .getSingleOrNull();
      concerns = row != null && erased.contains(row.data['owner']);
    }

    return concerns;
  }
}
