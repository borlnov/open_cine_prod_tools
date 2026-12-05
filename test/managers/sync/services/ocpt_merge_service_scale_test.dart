// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_merge_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_raw_row_ops.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_version_coverage.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_changeset.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_stamp.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the test of what applying a large changeset costs.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  /// Build the changeset of [rows] shots written by `device-b`, each of every column of a shot.
  Future<OcptChangeset> shotsChangeset(
    OcptSyncReplica replica, {
    required int rows,
    required bool isKnowledgeGiven,
    required String idPrefix,
  }) async {
    final template = (await OcptRawRowOps.read(
      database: replica.database,
      table: replica.database.ocptShotsTable,
      rowId: 'template',
    ))!;
    final stamps = <OcptFieldStamp>[];
    for (var i = 0; i < rows; i++) {
      for (final entry in template.entries) {
        stamps.add(
          OcptFieldStamp(
            tableName: 'shots',
            rowId: '$idPrefix$i',
            columnName: ocptDartFieldName(entry.key),
            value: entry.key == 'id'
                ? '$idPrefix$i'
                : (entry.key == 'framing' || entry.key == 'notes' ? 'from b $i' : entry.value),
            version: 100 + i,
            deviceId: 'device-b',
          ),
        );
      }
    }

    return OcptChangeset(
      fieldStamps: stamps,
      knowledge: isKnowledgeGiven ? const <String, OcptVersionCoverage>{} : null,
      sinceVersion: 0,
    );
  }

  test('applying about two thousand stamps costs about the same with detection', () async {
    // 77 shots of 26 columns: 2002 stamps.
    const rows = 77;
    final timings = <String, Duration>{};

    for (final scenario in [
      for (var run = 0; run < 3; run++) ...[
        'new rows, off',
        'new rows, on',
        'overwriting own rows, on',
      ],
    ]) {
      final replica = await OcptSyncReplica.first('device-a');
      addTearDown(replica.close);
      await replica.insertShot('template');
      var prefix = 'p';
      if (scenario.startsWith('overwriting')) {
        for (var i = 0; i < rows; i++) {
          await replica.insertShot('q$i');
        }
        prefix = 'q';
      }
      final changeset = await shotsChangeset(
        replica,
        rows: rows,
        isKnowledgeGiven: scenario != 'new rows, off',
        idPrefix: prefix,
      );
      // The same service without a device id applies exactly what it applied before.
      final target = scenario == 'new rows, off'
          ? const OcptMergeService(logger: SilentLogger())
          : replica.changesetService.mergeService;
      final watch = Stopwatch()..start();
      final applied = await target.applyChangeset(
        fileDatabase: replica.database,
        changeset: changeset,
      );
      watch.stop();
      expect(applied.status.isSuccess, isTrue, reason: scenario);
      final best = timings[scenario];
      if (best == null || watch.elapsed < best) {
        timings[scenario] = watch.elapsed;
      }
    }

    // The measured times are what this test reports, and a test has no logger.
    // ignore: avoid_print
    print(
      'scale: ${timings.entries.map((e) => '${e.key} ${e.value.inMilliseconds} ms').join(', ')}',
    );
    expect(
      timings['new rows, on']!.inMilliseconds,
      lessThan(timings['new rows, off']!.inMilliseconds * 3 + 500),
    );
  });
}
