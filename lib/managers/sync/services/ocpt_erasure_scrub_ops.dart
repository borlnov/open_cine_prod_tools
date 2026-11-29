// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_people_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_person_links.dart';

/// Keep an erased person out of what this replica holds, however it came to hold it.
///
/// Deleting a person erases their data, and an erasure travels as ordinary stamped writes: the
/// person's row blanked and tombstoned, their own rows tombstoned. Another replica that edited the
/// person concurrently, or that detected a conflict about them, can bring something back with
/// per-column writes of a higher version, or with a conflict or a decision that holds the value it
/// set aside. After every changeset, this blanks again, as stamped writes (deterministic, and
/// idempotent: a row already blank is left alone, so replicas that all do it converge and then
/// stay quiet):
///
/// - the person's row, and the rows only they own (positions, skills, unavailabilities,
///   candidacies, assets), with the same columns the erasure empties; the roles cast with them are
///   uncast;
/// - every conflict about the person, their rows, or holding their id in a value, and every
///   decision about such a conflict: emptied of every value and tombstoned.
class OcptErasureScrubOps {
  /// Class constructor
  const OcptErasureScrubOps._();

  /// The tables a changeset touching one of them can bring an erased person's data back through.
  static final touchingTables = {
    'people',
    'sync_conflicts',
    'sync_conflict_decisions',
    'roles',
    ...ocptPersonOwnedColumns.keys,
  };

  /// Scrub every erased person of [database] out of it, writing as [ownDeviceId]. Answers how many
  /// rows it wrote.
  static Future<int> scrub({
    required OcptProjectDatabase database,
    required String ownDeviceId,
  }) async {
    final erased = [
      for (final row
          in await database.customSelect('SELECT id FROM people WHERE is_deleted = 1').get())
        row.read<String>('id'),
    ];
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
      final next = row.copyWithCompanion(OcptPeopleService.erasureCompanion);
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
    }

    written += await _scrubOwnedRows(database, stamps, erased);
    written += await _scrubCastRoles(database, stamps, erased);
    written += await _scrubConflicts(database, stamps, erased);
    await stamps.flush(database);

    return written;
  }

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

  /// Blank and tombstone the conflicts about an erased person, then the decisions about them.
  static Future<int> _scrubConflicts(
    OcptProjectDatabase database,
    OcptRowStampService stamps,
    List<String> erased,
  ) async {
    final erasedSet = erased.toSet();
    var written = 0;

    final live = await (database.select(
      database.ocptSyncConflictsTable,
    )..where((table) => table.isDeleted.not())).get();
    for (final conflict in live) {
      if (!await _concerns(database, conflict, erasedSet)) {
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

    final decisions = await database
        .customSelect(
          'SELECT d.id AS id FROM sync_conflict_decisions d '
          'JOIN sync_conflicts c ON c.id = d.conflict_id '
          'WHERE c.is_deleted = 1 AND d.is_deleted = 0',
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

  /// Tell whether [conflict] is about a person of [erased]: its row is theirs or about them, or a
  /// value it kept holds their id.
  static Future<bool> _concerns(
    OcptProjectDatabase database,
    OcptSyncConflictRow conflict,
    Set<String> erased,
  ) async {
    if (conflict.targetTableName == 'people' && erased.contains(conflict.rowId)) {
      return true;
    }
    final values = '${conflict.winnerText}\n${conflict.loserText}\n${conflict.baseText}';
    if (erased.any(values.contains)) {
      return true;
    }
    final columns = ocptPersonLinkColumns[conflict.targetTableName];
    if (columns == null) {
      return false;
    }

    final row = await database
        .customSelect(
          'SELECT ${columns.join(', ')} FROM "${conflict.targetTableName}" WHERE id = ?',
          variables: [Variable<String>(conflict.rowId)],
        )
        .getSingleOrNull();

    return row != null && columns.any((column) => erased.contains(row.data[column]));
  }
}
