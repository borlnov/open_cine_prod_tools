// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_version_coverage.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_changeset.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_stamp.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the test of what applying a backlog costs on a file that holds a lot of stamps.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  const stampCount = 200000;
  const changesetCount = 300;

  /// Apply [changesetCount] small changesets of `device-b` to a replica holding [stampCount]
  /// stamps, and answer the time it took.
  Future<Duration> applyBacklog({required bool hasIndexes}) async {
    final replica = await OcptSyncReplica.first('device-a');
    addTearDown(replica.close);
    await replica.insertShot('shot-1');
    await replica.database.customStatement(
      'INSERT INTO row_field_versions (table_name, row_id, column_name, version, device_id) '
      "WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM c WHERE x < $stampCount) "
      "SELECT 'shots', 'bulk-' || x, 'framing', x, "
      "CASE WHEN x % 10 = 0 THEN 'device-a' ELSE 'device-x' END FROM c",
    );
    if (!hasIndexes) {
      await replica.database.customStatement('DROP INDEX row_field_versions_device_version');
      await replica.database.customStatement('DROP INDEX row_field_versions_version');
    }

    final watch = Stopwatch()..start();
    for (var i = 0; i < changesetCount; i++) {
      final base = stampCount + 10 * i;
      final applied = await replica.changesetService.mergeService.applyChangeset(
        fileDatabase: replica.database,
        changeset: OcptChangeset(
          fieldStamps: [
            for (var j = 1; j <= 3; j++)
              OcptFieldStamp(
                tableName: 'shots',
                rowId: 'shot-1',
                columnName: const ['framing', 'notes', 'shotSize'][j - 1],
                value: 'b $i $j',
                version: base + j,
                deviceId: 'device-b',
              ),
          ],
          knowledge: const <String, OcptVersionCoverage>{},
          sinceVersion: base,
        ),
      );
      expect(applied.status.isSuccess, isTrue);
    }
    watch.stop();

    return watch.elapsed;
  }

  test('three hundred changesets on a file of two hundred thousand stamps stay cheap', () async {
    final without = await applyBacklog(hasIndexes: false);
    final withIndexes = await applyBacklog(hasIndexes: true);

    // The figures are what this test reports, and a test has no logger.
    // ignore: avoid_print
    print(
      'backlog: without the indexes ${without.inMilliseconds} ms, '
      'with ${withIndexes.inMilliseconds} ms',
    );
    expect(withIndexes.inSeconds, lessThan(60));
  });
}
