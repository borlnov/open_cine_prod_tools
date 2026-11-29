// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_screenplay_lineage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_line_delta.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_revision_ids.dart';
import 'package:open_cine_prod_tools/types/ocpt_screenplay_merge_outcome.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the tests of what a received revision costs on a history as long as a production one.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  const revisionCount = 2000;
  const lineCount = 5000;
  const bound = Duration(seconds: 3);

  late OcptSyncReplica replica;
  late List<String> ids;
  late List<String> texts;

  /// Get a revision row written over [parentId], whose text [previous] became [text].
  OcptScreenplayRevisionRow revisionOf(
    String id,
    String parentId,
    String previous,
    String text,
    int version,
  ) => OcptScreenplayRevisionRow(
    id: id,
    screenplayId: ocptSyncReplicaScreenplayId,
    parentId: parentId,
    delta: ocptComputeLineDelta(previous, text).encode(),
    textDigest: ocptTextDigest(text),
    authorVersion: version,
    authorDeviceId: 'device-1',
    createdAt: DateTime.utc(2026, 1, 1, 0, 0, version),
    isDeleted: false,
  );

  /// Replace the line [index] of [text] with [replacement].
  String edited(String text, int index, String replacement) {
    final lines = text.split('\n');
    lines[index] = replacement;

    return lines.join('\n');
  }

  setUpAll(() async {
    replica = await OcptSyncReplica.first('device-0');
    var text = [for (var i = 0; i < lineCount; i++) 'Line $i, a sentence of screenplay text.']
        .join('\n');
    texts = [text];
    ids = [
      ocptRootRevisionId(
        screenplayId: ocptSyncReplicaScreenplayId,
        textDigest: ocptTextDigest(text),
      ),
    ];
    final rows = <OcptScreenplayRevisionRow>[
      OcptScreenplayRevisionRow(
        id: ids.first,
        screenplayId: ocptSyncReplicaScreenplayId,
        delta: text,
        textDigest: ocptTextDigest(text),
        authorVersion: 0,
        authorDeviceId: '',
        createdAt: DateTime.utc(2000),
        isDeleted: false,
      ),
    ];
    for (var i = 1; i <= revisionCount; i++) {
      final next = edited(text, (i * 7) % lineCount, 'Edit $i.');
      ids.add('revision-$i');
      rows.add(revisionOf(ids[i], ids[i - 1], text, next, i));
      texts.add(next);
      text = next;
    }

    final database = replica.database;
    await database.batch((batch) => batch.insertAll(database.ocptScreenplayRevisionsTable, rows));
    await OcptScreenplayLineage.saveHead(
      database: database,
      screenplayId: ocptSyncReplicaScreenplayId,
      revisionIds: [ids.last],
      text: text,
    );
    await (database.update(database.ocptScreenplaysTable))
        .write(OcptScreenplaysTableCompanion(fountainText: Value(text)));
  });

  tearDownAll(() => replica.close());

  /// Merge the screenplay's leaves, and answer how long it took and how it ended.
  Future<(Duration, OcptScreenplayMergeOutcome)> merge() async {
    final service = replica.changesetService.mergeService.screenplayMergeService!;
    final watch = Stopwatch()..start();
    final outcome = await service
        .mergeScreenplay(fileDatabase: replica.database, screenplayId: ocptSyncReplicaScreenplayId)
        .valueOrFail;

    return (watch.elapsed, outcome);
  }

  test('a received revision that fast-forwards the head costs little', () async {
    final head = texts.last;
    final next = edited(head, 3, 'Received.');
    await replica.database
        .into(replica.database.ocptScreenplayRevisionsTable)
        .insert(revisionOf('received', ids.last, head, next, revisionCount + 1));

    final (elapsed, outcome) = await merge();

    debugPrint('fast-forward on $revisionCount revisions: ${elapsed.inMilliseconds} ms');
    expect(outcome, OcptScreenplayMergeOutcome.written);
    expect(await replica.text(), next);
    expect(elapsed, lessThan(bound));
  });

  test('a two-leaf merge forking deep in the history costs little, cold then warm', () async {
    final forkIndex = revisionCount - 10;
    final head = await replica.text();
    final forkText = texts[forkIndex];
    final sideText = edited(forkText, 4000, 'Side edit.');
    await replica.database
        .into(replica.database.ocptScreenplayRevisionsTable)
        .insert(revisionOf('side', ids[forkIndex], forkText, sideText, revisionCount + 2));

    final (cold, outcome) = await merge();

    debugPrint('two-leaf merge, cold: ${cold.inMilliseconds} ms');
    expect(outcome, OcptScreenplayMergeOutcome.written);
    expect(await replica.text(), contains('Side edit.'));
    expect(await replica.text(), contains('Received.'));
    expect(head, isNot(await replica.text()));
    expect(cold, lessThan(bound));

    final checkpoints = await replica.database
        .select(replica.database.ocptScreenplayTextCheckpointsTable)
        .get();
    final unaligned = checkpoints.where(
      (row) => row.depth % OcptScreenplayLineage.checkpointInterval != 0,
    );
    expect(unaligned, hasLength(lessThanOrEqualTo(2)), reason: 'only the leaves are not aligned');
    expect(checkpoints, isNotEmpty);
    expect(
      checkpoints.length - unaligned.length,
      lessThanOrEqualTo(OcptScreenplayLineage.maxCheckpoints),
      reason: 'the whole texts kept do not grow with the history',
    );

    // Another leaf forking close to the head: the checkpoints made spare the walk to the root.
    final lateText = texts[revisionCount - 3];
    await replica.database
        .into(replica.database.ocptScreenplayRevisionsTable)
        .insert(
          revisionOf(
            'late',
            ids[revisionCount - 3],
            lateText,
            edited(lateText, 1000, 'Late edit.'),
            revisionCount + 3,
          ),
        );

    final (warm, warmOutcome) = await merge();

    debugPrint('two-leaf merge, warm: ${warm.inMilliseconds} ms');
    expect(warmOutcome, OcptScreenplayMergeOutcome.written);
    expect(await replica.text(), contains('Late edit.'));
    expect(warm, lessThan(bound));
  });
}
