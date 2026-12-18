// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_tag.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_fractional_key.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';

/// Reads and writes the notes of the takes: one row of `take_tags` per tag.
///
/// A take's note **is** the sequence of its tags, and a tag is never edited: it is put on, or
/// taken off. The id of a tag is deterministic over the take, what the tag says and what it names
/// ([ocptTakeTagId]), so two devices that put the same tag on the same take write the same row,
/// and putting back a tag that was taken off revives its row. Taking a tag off buries it. A take
/// that is deleted buries its tags (`OcptTakeTagOps`).
class OcptOnSetTagsService extends AbsOcptService {
  /// Resolves the device id every stamp this service makes carries — see [OcptDeviceIdGetter].
  final OcptDeviceIdGetter deviceId;

  /// Class constructor
  const OcptOnSetTagsService({required super.logger, required this.deviceId});

  /// Get every live tag of the project, in the order they sit on their take.
  @useResult
  Future<OcptDatabaseResult<List<OcptTakeTag>>> loadTags({required OcptProjectDatabase database}) =>
      guardResult("loadTags", () async {
        final rows =
            await (database.select(database.ocptTakeTagsTable)
                  ..where((table) => table.isDeleted.equals(false))
                  ..orderBy([
                    (table) => OrderingTerm.asc(table.sortKey),
                    (table) => OrderingTerm.asc(table.createdAt),
                    (table) => OrderingTerm.asc(table.id),
                  ]))
                .get();

        return [for (final row in rows) OcptTakeTag.fromRow(row)];
      });

  /// Put the tag [choice] on the live take [takeId], naming [roleId], [cameraId] and
  /// [inputId] (a microphone) when it does.
  ///
  /// A typed text is trimmed, and an empty one writes nothing. The tag already live on the take is
  /// left as it is; one that was taken off is brought back to life, and counts as placed now. A
  /// take that is gone is left alone.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> addTag({
    required OcptProjectDatabase database,
    required String takeId,
    required OcptTakeTagChoice choice,
    String? roleId,
    String? cameraId,
    String? inputId,
  }) => guardOutcome("addTag", () async {
    if (database.refusesUserWrite("addTag")) {
      return;
    }

    final label = choice.label.trim();
    if (!choice.isPhrase && label.isEmpty) {
      return;
    }

    await database.transaction(() async {
      final take =
          await (database.select(database.ocptTakesTable)
                ..where((table) => table.id.equals(takeId) & table.isDeleted.equals(false)))
              .getSingleOrNull();
      if (take == null) {
        return;
      }

      final id = ocptTakeTagId(
        takeId: takeId,
        key: ocptTakeTagKey(phraseKey: choice.phraseKey, label: label),
        roleId: roleId,
        deviceId: cameraId,
        inputId: inputId,
      );
      final current = await (database.select(
        database.ocptTakeTagsTable,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      if (current != null && !current.isDeleted) {
        return;
      }

      final lastLive =
          await (database.select(database.ocptTakeTagsTable)
                ..where((table) => table.takeId.equals(takeId) & table.isDeleted.equals(false))
                ..orderBy([(table) => OrderingTerm.desc(table.sortKey)])
                ..limit(1))
              .getSingleOrNull();
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakeTagsTable,
        rowId: id,
        current: current,
        next: OcptTakeTagRow(
          id: id,
          takeId: takeId,
          phraseKey: choice.phraseKey,
          label: choice.isPhrase ? '' : label,
          family: choice.family,
          roleId: roleId,
          deviceId: cameraId,
          inputId: inputId,
          createdAt: DateTime.now().toUtc(),
          sortKey: ocptFractionalKeyBetween(before: lastLive?.sortKey),
          isDeleted: false,
        ),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Take the tag [tagId] off its take: its row becomes a tombstone, which putting the same tag
  /// back brings to life. A tag that is gone or already off is left alone.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> removeTag({
    required OcptProjectDatabase database,
    required String tagId,
  }) => guardOutcome("removeTag", () async {
    if (database.refusesUserWrite("removeTag")) {
      return;
    }

    await database.transaction(() async {
      final current =
          await (database.select(database.ocptTakeTagsTable)
                ..where((table) => table.id.equals(tagId) & table.isDeleted.equals(false)))
              .getSingleOrNull();
      if (current == null) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptTakeTagsTable,
        rowId: tagId,
        current: current,
        next: current.copyWith(isDeleted: true),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });
}
