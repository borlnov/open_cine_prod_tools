// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_note.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_fractional_key.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:uuid/uuid.dart';

/// Reads and writes the continuity notes written on set: one row of `on_set_notes` per note.
///
/// A note is about **a sequence or a shot, exactly one of the two**. It is a row of its own with a
/// UUID, edited in place (its topic, its character, its text), and taking it off buries it: nothing
/// is ever deleted. A shot that is deleted buries its notes (`OcptOnSetNoteOps`); a sequence or a
/// character that is gone under a note leaves the note, which the reader shows without the name.
class OcptOnSetNotesService extends AbsOcptService {
  /// Resolves the device id every stamp this service makes carries — see [OcptDeviceIdGetter].
  final OcptDeviceIdGetter deviceId;

  /// Class constructor
  const OcptOnSetNotesService({required super.logger, required this.deviceId});

  /// Get every live note of the project, in the order they were written.
  @useResult
  Future<OcptDatabaseResult<List<OcptOnSetNote>>> loadNotes({
    required OcptProjectDatabase database,
  }) => guardResult("loadNotes", () async {
    final rows =
        await (database.select(database.ocptOnSetNotesTable)
              ..where((table) => table.isDeleted.equals(false))
              ..orderBy([
                (table) => OrderingTerm.asc(table.sortKey),
                (table) => OrderingTerm.asc(table.createdAt),
                (table) => OrderingTerm.asc(table.id),
              ]))
            .get();

    return [for (final row in rows) OcptOnSetNote.fromRow(row)];
  });

  /// Write a new note about the shot [shotId] or about the sequence [sceneId], exactly one of the
  /// two, under [topic] and naming the character [roleId] when it does. The text is trimmed, and
  /// an empty one writes nothing. A note about both or about neither writes nothing either.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> createNote({
    required OcptProjectDatabase database,
    String? shotId,
    String? sceneId,
    required OcptOnSetTopic topic,
    String? roleId,
    required String body,
  }) => guardOutcome("createNote", () async {
    if (database.refusesUserWrite("createNote")) {
      return;
    }

    final text = body.trim();
    if (text.isEmpty || (shotId == null) == (sceneId == null)) {
      return;
    }

    await database.transaction(() async {
      final lastLive =
          await (database.select(database.ocptOnSetNotesTable)
                ..where((table) => table.isDeleted.equals(false))
                ..orderBy([(table) => OrderingTerm.desc(table.sortKey)])
                ..limit(1))
              .getSingleOrNull();
      final id = const Uuid().v4();
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptOnSetNotesTable,
        rowId: id,
        current: null,
        next: OcptOnSetNoteRow(
          id: id,
          sceneId: sceneId,
          shotId: shotId,
          topic: topic,
          roleId: roleId,
          body: text,
          createdAt: DateTime.now().toUtc(),
          sortKey: ocptFractionalKeyBetween(before: lastLive?.sortKey),
          isDeleted: false,
        ),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Change the live note [noteId]: its [topic], its character ([roleId], which [isRoleCleared]
  /// clears since null alone means "keep"), its [body] (trimmed, an empty one is refused and keeps
  /// the old text) and what it is about, a shot ([shotId]) or a sequence ([sceneId]) — giving one
  /// moves the note to it and empties the other. A note that is gone is left alone.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> updateNote({
    required OcptProjectDatabase database,
    required String noteId,
    OcptOnSetTopic? topic,
    String? roleId,
    bool isRoleCleared = false,
    String? body,
    String? shotId,
    String? sceneId,
  }) => guardOutcome("updateNote", () async {
    if (database.refusesUserWrite("updateNote")) {
      return;
    }

    await database.transaction(() async {
      final current =
          await (database.select(database.ocptOnSetNotesTable)
                ..where((table) => table.id.equals(noteId) & table.isDeleted.equals(false)))
              .getSingleOrNull();
      if (current == null) {
        return;
      }

      final text = body?.trim();
      final isMoved = shotId != null || sceneId != null;
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptOnSetNotesTable,
        rowId: noteId,
        current: current,
        next: current.copyWith(
          topic: topic ?? current.topic,
          roleId: isRoleCleared ? const Value(null) : Value(roleId ?? current.roleId),
          body: text == null || text.isEmpty ? current.body : text,
          shotId: isMoved ? Value(shotId) : const Value.absent(),
          sceneId: isMoved ? Value(sceneId) : const Value.absent(),
        ),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Take the note [noteId] off: its row becomes a tombstone. A note that is gone or already off
  /// is left alone.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> removeNote({
    required OcptProjectDatabase database,
    required String noteId,
  }) => guardOutcome("removeNote", () async {
    if (database.refusesUserWrite("removeNote")) {
      return;
    }

    await database.transaction(() async {
      final current =
          await (database.select(database.ocptOnSetNotesTable)
                ..where((table) => table.id.equals(noteId) & table.isDeleted.equals(false)))
              .getSingleOrNull();
      if (current == null) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptOnSetNotesTable,
        rowId: noteId,
        current: current,
        next: current.copyWith(isDeleted: true),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });
}
