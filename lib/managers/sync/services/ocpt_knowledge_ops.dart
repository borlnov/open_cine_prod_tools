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
  /// and is dropped. Does nothing once every device has a row; run once per session, in a
  /// transaction.
  static Future<void> seed({required OcptProjectDatabase database, required String ownDeviceId}) =>
      database.transaction(() async {
        await database.customStatement(
          'INSERT OR IGNORE INTO sync_device_knowledge (device_id, prefix, ranges) '
          "SELECT device_id, MAX(version), '' FROM row_field_versions WHERE device_id <> ? "
          'GROUP BY device_id',
          [ownDeviceId],
        );
        await database.customStatement('DELETE FROM sync_device_knowledge WHERE device_id = ?', [
          ownDeviceId,
        ]);
      });

  /// Seed the knowledge of the one device [deviceId] when [database] holds stamps of it and has no
  /// row for it: what a changeset of a device this replica never heard of finds when the file came
  /// from a replica that had applied it. Answers the coverage seeded, or null when there was none.
  static Future<OcptVersionCoverage?> seedDevice({
    required OcptProjectDatabase database,
    required String deviceId,
  }) async {
    final row = await database
        .customSelect(
          'SELECT MAX(version) AS highest FROM row_field_versions WHERE device_id = ?',
          variables: [Variable<String>(deviceId)],
        )
        .getSingle();
    final highest = row.read<int?>('highest');
    OcptVersionCoverage? seeded;
    if (highest != null) {
      seeded = OcptVersionCoverage.empty.add(from: 0, to: highest);
      await record(database: database, deviceId: deviceId, from: 0, to: highest, current: null);
    }

    return seeded;
  }

  /// Get the kind of the quiet tick of [version] of [deviceId], or null when its writes were a
  /// person's edit.
  static Future<OcptQuietTickKind?> quietKind({
    required OcptProjectDatabase database,
    required String deviceId,
    required int version,
  }) async {
    final row =
        await (database.select(database.ocptSyncQuietTicksTable)
              ..where((table) => table.deviceId.equals(deviceId) & table.version.equals(version)))
            .getSingleOrNull();

    return row == null ? null : OcptQuietTickKind.values.asNameMap()[row.kind];
  }

  /// Load the quiet ticks of [deviceId] above [from] up to [to], by version, as a changeset
  /// carries them.
  static Future<Map<int, String>> loadQuietTicksBetween({
    required OcptProjectDatabase database,
    required String deviceId,
    required int from,
    required int to,
  }) async {
    final rows =
        await (database.select(database.ocptSyncQuietTicksTable)..where(
              (table) =>
                  table.deviceId.equals(deviceId) &
                  table.version.isBiggerThanValue(from) &
                  table.version.isSmallerOrEqualValue(to),
            ))
            .get();

    return {for (final row in rows) row.version: row.kind};
  }

  /// Record that the writes of [version] of [deviceId] were [kind].
  static Future<void> recordQuietTick({
    required OcptProjectDatabase database,
    required String deviceId,
    required int version,
    required OcptQuietTickKind kind,
  }) => database
      .into(database.ocptSyncQuietTicksTable)
      .insertOnConflictUpdate(
        OcptSyncQuietTicksTableCompanion.insert(
          deviceId: deviceId,
          version: version,
          kind: kind.name,
        ),
      );

  /// Forget the quiet ticks that no stamp of the device carries any more: a tick matters while a
  /// stamp of that version is current, and a changeset of the stamps carries it. Does nothing below
  /// [threshold] rows.
  static Future<void> pruneQuietTicks({
    required OcptProjectDatabase database,
    required String ownDeviceId,
    int threshold = 500,
  }) async {
    final count = await database
        .customSelect('SELECT COUNT(*) AS n FROM sync_quiet_ticks')
        .getSingle();
    if (count.read<int>('n') >= threshold) {
      await database.customStatement(
        'DELETE FROM sync_quiet_ticks WHERE device_id <> ? OR version NOT IN '
        '(SELECT version FROM row_field_versions WHERE device_id = ?)',
        [ownDeviceId, ownDeviceId],
      );
    }
  }
}
