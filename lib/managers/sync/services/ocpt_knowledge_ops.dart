// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_version_coverage.dart';
import 'package:open_cine_prod_tools/types/ocpt_quiet_tick_kind.dart';

/// Read and write what this replica knows of the writes of the other devices
/// (`sync_device_knowledge`) and which versions of its own stamps were no person's edit
/// (`sync_quiet_ticks`): the local state concurrency detection reads.
class OcptKnowledgeOps {
  /// Class constructor
  const OcptKnowledgeOps._();

  /// Get the writes of every device [database] has applied, by device id.
  static Future<Map<String, OcptVersionCoverage>> load(OcptProjectDatabase database) async {
    final rows = await database.select(database.ocptSyncDeviceKnowledgeTable).get();

    return {
      for (final row in rows)
        row.deviceId: OcptVersionCoverage.parse(prefix: row.prefix, ranges: row.ranges),
    };
  }

  /// Record that the versions of [deviceId] above [from] up to [to] have been applied.
  static Future<void> record({
    required OcptProjectDatabase database,
    required String deviceId,
    required int from,
    required int to,
    required OcptVersionCoverage? current,
  }) async {
    final next = (current ?? OcptVersionCoverage.empty).add(from: from, to: to);
    await database
        .into(database.ocptSyncDeviceKnowledgeTable)
        .insertOnConflictUpdate(
          OcptSyncDeviceKnowledgeTableCompanion.insert(
            deviceId: deviceId,
            prefix: Value(next.prefix),
            ranges: Value(next.encodedRanges),
          ),
        );
  }

  /// Seed the knowledge of the devices [database] holds stamps of and has no row for: a project
  /// brought up to date, or a copy of another replica's file, already holds what it applied, which
  /// the stamps say up to the highest version of each device. The replica's own row is of no use
  /// and is dropped. Does nothing once every device has a row.
  static Future<void> seed({
    required OcptProjectDatabase database,
    required String ownDeviceId,
  }) async {
    await database.customStatement(
      'INSERT OR IGNORE INTO sync_device_knowledge (device_id, prefix, ranges) '
      "SELECT device_id, MAX(version), '' FROM row_field_versions WHERE device_id <> ? "
      'GROUP BY device_id',
      [ownDeviceId],
    );
    await database.customStatement('DELETE FROM sync_device_knowledge WHERE device_id = ?', [
      ownDeviceId,
    ]);
  }

  /// Load the versions of this replica's own stamps that were no person's edit, by version.
  static Future<Map<int, OcptQuietTickKind>> loadQuietTicks(OcptProjectDatabase database) async {
    final rows = await database.select(database.ocptSyncQuietTicksTable).get();

    return {
      for (final row in rows)
        if (OcptQuietTickKind.values.asNameMap()[row.kind] case final kind?) row.version: kind,
    };
  }

  /// Load the quiet ticks above [from] up to [to], by version, as a changeset carries them.
  static Future<Map<int, String>> loadQuietTicksBetween({
    required OcptProjectDatabase database,
    required int from,
    required int to,
  }) async {
    final rows =
        await (database.select(database.ocptSyncQuietTicksTable)..where(
              (table) =>
                  table.version.isBiggerThanValue(from) & table.version.isSmallerOrEqualValue(to),
            ))
            .get();

    return {for (final row in rows) row.version: row.kind};
  }

  /// Record that the writes of [version] were [kind].
  static Future<void> recordQuietTick({
    required OcptProjectDatabase database,
    required int version,
    required OcptQuietTickKind kind,
  }) => database
      .into(database.ocptSyncQuietTicksTable)
      .insertOnConflictUpdate(
        OcptSyncQuietTicksTableCompanion.insert(version: Value(version), kind: kind.name),
      );
}
