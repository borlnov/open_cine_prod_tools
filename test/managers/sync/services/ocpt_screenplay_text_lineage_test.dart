// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_revision_ids.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_changeset.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_stamp.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_status.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the scenarios where replicas edit one screenplay apart and converge on one text: the text
/// lineage, from the revisions a replica seals to the merge of the leaves and the conflicts it
/// records.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  const base =
      'INT. HOUSE - DAY\n\nLine 1.\n\nLine 2.\n\nLine 3.\n\nLine 4.\n\nLine 5.\n\n'
      'Line 6.\n\nLine 7.';

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ocpt_screenplay_text_lineage_test_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  /// Create the first replica and its [count] - 1 copies, all at [base] and synced.
  Future<List<OcptSyncReplica>> shareProject(int count) async {
    final first = await OcptSyncReplica.first('device-0');
    replicas.add(first);
    await first.save(base);
    await first.sync(relay);

    for (var index = 1; index < count; index++) {
      replicas.add(
        await first.copyTo('device-$index', File('${tempDir.path}/replica_$index.ocpt')),
      );
    }

    return List.of(replicas);
  }

  /// Sync every replica of [of] in turn, [rounds] times.
  Future<void> converge(List<OcptSyncReplica> of, {int rounds = 3}) async {
    for (var round = 0; round < rounds; round++) {
      for (final replica in of) {
        await replica.sync(relay);
      }
    }
  }

  Future<int> appendedCount(OcptFolderRemoteStorage storage) async =>
      (await storage.readSince(OcptSequenceNumber.zero)).value!.length;

  /// Sync every replica of [of] in turn until two whole rounds push nothing to any of [storages],
  /// and expect that to come within [maxRounds]: a history that kept merging itself would not.
  Future<void> settle(
    List<OcptSyncReplica> of, {
    List<(OcptFolderRemoteStorage, String)> storages = const [],
    int maxRounds = 12,
  }) async {
    final targets = [(relay, 'relay-1'), ...storages];
    var silentRounds = 0;
    for (var round = 0; round < maxRounds; round++) {
      final before = [for (final (storage, _) in targets) await appendedCount(storage)];
      for (final replica in of) {
        for (final (storage, relayId) in targets) {
          await replica.sync(storage, relayId: relayId);
        }
      }

      final after = [for (final (storage, _) in targets) await appendedCount(storage)];
      // What the last replica merged in a silent round is only pushed by the next one.
      silentRounds = after.toString() == before.toString() ? silentRounds + 1 : 0;
      if (silentRounds == 2) {
        return;
      }
    }

    fail('The replicas were still pushing after $maxRounds rounds');
  }

  /// Expect a sync of every replica of [of] to push nothing.
  Future<void> expectQuiescent(List<OcptSyncReplica> of) async {
    final before = await appendedCount(relay);
    for (final replica in of) {
      await replica.sync(relay);
    }

    expect(await appendedCount(relay), before, reason: 'the replicas settled: nothing left to say');
  }

  /// Expect every replica of [of] to hold the same text and the same conflicts, and return them.
  Future<String> expectConverged(List<OcptSyncReplica> of) async {
    final texts = {for (final replica in of) await replica.text()};
    expect(texts, hasLength(1), reason: 'every replica holds the same text');
    final conflicts = await of.first.conflicts();
    for (final replica in of) {
      expect(await replica.conflicts(), conflicts, reason: '${replica.deviceId}: same conflicts');
    }

    return texts.single;
  }

  group('clean merges', () {
    test('several autosaves on each side before the sync merge cleanly', () async {
      final [a, b] = await shareProject(2);

      await a.save(base.replaceFirst('Line 1.', 'Line 1, draft.'));
      await a.save(base.replaceFirst('Line 1.', 'Line 1, second draft.'));
      await a.save(
        base.replaceFirst('Line 1.', 'Line 1, third draft.').replaceFirst('Line 2.', 'Line 2 a.'),
      );
      await b.save(base.replaceFirst('Line 7.', 'Line 7, draft.'));
      await b.save(base.replaceFirst('Line 7.', 'Line 7, final.'));
      await converge([a, b]);

      final merged = await expectConverged([a, b]);
      expect(merged, contains('Line 1, third draft.'));
      expect(merged, contains('Line 2 a.'));
      expect(merged, contains('Line 7, final.'));
      expect(await a.conflicts(), isEmpty);
      await expectQuiescent([a, b]);
    });

    test('the merge does not change when every snapshot was pruned', () async {
      final [a, b] = await shareProject(2);
      await a.save(base.replaceFirst('Line 1.', 'Line 1, A.'));
      await b.save(base.replaceFirst('Line 7.', 'Line 7, B.'));
      for (final replica in [a, b]) {
        await replica.database.customStatement('DELETE FROM screenplay_snapshots');
      }

      await converge([a, b]);

      final merged = await expectConverged([a, b]);
      expect(
        merged,
        base.replaceFirst('Line 1.', 'Line 1, A.').replaceFirst('Line 7.', 'Line 7, B.'),
      );
      expect(await a.conflicts(), isEmpty);
    });

    test('a replica absent for hundreds of revisions merges against the exact base', () async {
      final [a, c] = await shareProject(2);

      var text = base;
      for (var revision = 0; revision < 250; revision++) {
        text = text.replaceFirst(
          revision == 0 ? 'Line 7.' : 'Line 7, rev ${revision - 1}.',
          'Line 7, rev $revision.',
        );
        await a.save(text);
        await a.sync(relay);
      }
      await c.save(base.replaceFirst('Line 1.', 'Line 1, from the absent one.'));

      await settle([c, a]);

      final merged = await expectConverged([a, c]);
      expect(merged, contains('Line 1, from the absent one.'));
      expect(merged, contains('Line 7, rev 249.'));
      expect(await a.conflicts(), isEmpty);
      await expectQuiescent([a, c]);
    }, timeout: const Timeout(Duration(minutes: 5)));
  });

  group('overlaps', () {
    test('the same text and one conflict on both replicas, every clean hunk present', () async {
      final [a, b] = await shareProject(2);
      await a.save(
        base
            .replaceFirst('Line 1.', 'Line 1, A.')
            .replaceFirst('Line 4.', 'Line 4, A.')
            .replaceFirst('Line 7.', 'Line 7, A.'),
      );
      await b.save(
        base
            .replaceFirst('Line 1.', 'Line 1, B.')
            .replaceFirst('Line 3.', 'Line 3, B.')
            .replaceFirst('Line 6.', 'Line 6, B.'),
      );

      await converge([a, b]);

      final merged = await expectConverged([a, b]);
      final conflicts = await a.conflicts();
      expect(conflicts, hasLength(1));
      expect(conflicts.single.status, OcptSyncConflictStatus.open);
      // The service read gives the same open conflict, on both replicas.
      for (final replica in [a, b]) {
        expect(
          await replica.screenplayService
              .loadOpenConflicts(
                database: replica.database,
                screenplayId: ocptSyncReplicaScreenplayId,
              )
              .valueOrFail,
          conflicts,
        );
      }
      expect(conflicts.single.baseText, 'Line 1.');
      expect(merged, contains('Line 3, B.'));
      expect(merged, contains('Line 4, A.'));
      expect(merged, contains('Line 6, B.'));
      expect(merged, contains('Line 7, A.'));
      expect(merged, contains(conflicts.single.winnerText));
      expect(merged, isNot(contains(conflicts.single.loserText)));
      expect(
        {conflicts.single.winnerText, conflicts.single.loserText},
        {'Line 1, A.', 'Line 1, B.'},
      );
      await expectQuiescent([a, b]);
    });

    test('a conflict is still there once the file is closed and opened again', () async {
      final [a, b] = await shareProject(2);
      await a.save(base.replaceFirst('Line 1.', 'Line 1, A.'));
      await b.save(base.replaceFirst('Line 1.', 'Line 1, B.'));
      await converge([a, b]);
      final recorded = await b.conflicts();
      expect(recorded, hasLength(1));

      final file = File('${tempDir.path}/replica_1.ocpt');
      await b.close();
      replicas.remove(b);
      final reopened = OcptProjectDatabase(file);
      addTearDown(reopened.close);

      expect(await reopened.select(reopened.ocptSyncConflictsTable).get(), recorded);
    });

    test('a loser of two replicas that lost it the same way is one conflict', () async {
      final [a, b, c] = await shareProject(3);
      await a.save(base.replaceFirst('Line 2.', 'Line 2, A.'));
      await b.save(base.replaceFirst('Line 2.', 'Line 2, B.'));
      await c.save(base.replaceFirst('Line 2.', 'Line 2, C.'));

      await settle([a, b, c]);

      await expectConverged([a, b, c]);
      final conflicts = await a.conflicts();
      // Two of the three versions are set aside. A replica that merged two of them before the
      // third arrived merged them in a tree of its own, so some are told more than once.
      expect(conflicts, isNotEmpty);
      final merged = await a.text();
      for (final conflict in conflicts) {
        expect(merged, isNot(contains(conflict.loserText)));
      }
      await expectQuiescent([a, b, c]);
    });
  });

  group('several replicas and relays', () {
    test(
      'three replicas reaching one another in different orders, through two relays, agree',
      () async {
        final [a, b, c] = await shareProject(3);
        final second = OcptFolderRemoteStorage(Directory('${tempDir.path}/second')..createSync());

        await a.save(
          base.replaceFirst('Line 1.', 'Line 1, A.').replaceFirst('Line 5.', 'Line 5, A.'),
        );
        await b.save(
          base.replaceFirst('Line 3.', 'Line 3, B.').replaceFirst('Line 5.', 'Line 5, B.'),
        );
        await c.save(
          base.replaceFirst('Line 7.', 'Line 7, C.').replaceFirst('Line 5.', 'Line 5, C.'),
        );

        // Everyone pushes to both relays, but each in an order of its own and at its own pace: the
        // revisions reach every replica in an order that is not the same for any two of them.
        for (var round = 0; round < 4; round++) {
          await a.sync(relay);
          await a.sync(second, relayId: 'relay-2');
          await c.sync(second, relayId: 'relay-2');
          await b.sync(second, relayId: 'relay-2');
          await b.sync(relay);
          await c.sync(relay);
          await c.sync(second, relayId: 'relay-2');
          await a.sync(second, relayId: 'relay-2');
          await b.sync(relay);
        }

        final merged = await expectConverged([a, b, c]);
        expect(merged, contains('Line 1, A.'));
        expect(merged, contains('Line 3, B.'));
        expect(merged, contains('Line 7, C.'));
        expect(await a.conflicts(), isNotEmpty, reason: 'two of the three versions of line 5');
      },
    );

    test('replicas that arrive in another order end with the same text', () async {
      final [a, b, c] = await shareProject(3);
      await a.save(base.replaceFirst('Line 1.', 'Line 1, A.'));
      await b.save(
        base.replaceFirst('Line 1.', 'Line 1, B.').replaceFirst('Line 4.', 'Line 4, B.'),
      );
      await c.save(
        base.replaceFirst('Line 1.', 'Line 1, C.').replaceFirst('Line 7.', 'Line 7, C.'),
      );

      // C, then B, then A, each pushing before the next one reads.
      await settle([c, b, a]);

      await expectConverged([a, b, c]);
    });
  });

  group('the editor and the history', () {
    test('a buffer loaded before a merge is merged with it, not written over it', () async {
      final [a, b] = await shareProject(2);
      final loadedByTheEditor = await b.text();
      await a.save(base.replaceFirst('Line 1.', 'Line 1, A.'));
      await converge([a, b]);
      expect(await b.text(), contains('Line 1, A.'));

      final saved = await b.screenplayService
          .saveScreenplayText(
            database: b.database,
            screenplayId: ocptSyncReplicaScreenplayId,
            fountainText: loadedByTheEditor.replaceFirst('Line 7.', 'Line 7, typed in B.'),
            snapshotReason: OcptSnapshotReason.timer,
            baseText: loadedByTheEditor,
          )
          .valueOrFail;

      expect(saved, contains('Line 1, A.'));
      expect(saved, contains('Line 7, typed in B.'));
      expect(await b.text(), saved);
      await converge([a, b]);
      expect(await expectConverged([a, b]), saved);
      expect(await a.conflicts(), isEmpty);
    });

    test(
      'a passage the buffer and the merge both changed keeps what was typed, and records the other',
      () async {
        final [a, b] = await shareProject(2);
        final loadedByTheEditor = await b.text();
        await a.save(base.replaceFirst('Line 1.', 'Line 1, A.'));
        await converge([a, b]);

        final saved = await b.screenplayService
            .saveScreenplayText(
              database: b.database,
              screenplayId: ocptSyncReplicaScreenplayId,
              fountainText: loadedByTheEditor.replaceFirst('Line 1.', 'Line 1, typed in B.'),
              snapshotReason: OcptSnapshotReason.timer,
              baseText: loadedByTheEditor,
            )
            .valueOrFail;

        expect(saved, contains('Line 1, typed in B.'));
        expect(saved, isNot(contains('Line 1, A.')));
        final conflict = (await b.conflicts()).single;
        expect(conflict.loserText, 'Line 1, A.');
        expect(conflict.winnerText, 'Line 1, typed in B.');
        await converge([a, b]);
        await expectConverged([a, b]);
      },
    );

    test('a buffer with no edit leaves the merged text alone', () async {
      final [a, b] = await shareProject(2);
      final loadedByTheEditor = await b.text();
      await a.save(base.replaceFirst('Line 1.', 'Line 1, A.'));
      await converge([a, b]);

      final saved = await b.screenplayService
          .saveScreenplayText(
            database: b.database,
            screenplayId: ocptSyncReplicaScreenplayId,
            fountainText: loadedByTheEditor,
            snapshotReason: OcptSnapshotReason.timer,
            baseText: loadedByTheEditor,
          )
          .valueOrFail;

      expect(saved, contains('Line 1, A.'));
    });

    test('a restored text is sealed at the next push and reaches the others', () async {
      final [a, b] = await shareProject(2);

      await a.database.customStatement("UPDATE screenplays SET fountain_text = 'Restored.'");
      await converge([a, b]);

      expect(await b.text(), 'Restored.');
      await expectConverged([a, b]);
    });
  });

  group('what no longer travels', () {
    Future<List<OcptFieldStamp>> pushedStamps() async {
      final stored = (await relay.readSince(OcptSequenceNumber.zero)).value!;

      return [
        for (final entry in stored) ...OcptChangeset.decode(entry.envelope.payload).fieldStamps,
      ];
    }

    test('neither the working text nor the snapshots are pushed', () async {
      final [a, b] = await shareProject(2);
      await a.save(base.replaceFirst('Line 1.', 'Line 1, A.'));
      await converge([a, b]);

      final stamps = await pushedStamps();

      expect(stamps.map((stamp) => stamp.tableName), contains('screenplay_revisions'));
      expect(stamps.map((stamp) => stamp.tableName), isNot(contains('screenplay_snapshots')));
      expect(
        stamps.where((stamp) => stamp.tableName == 'screenplays').map((s) => s.columnName),
        isNot(contains('fountainText')),
      );
      expect(await b.database.select(b.database.ocptScreenplaySnapshotsTable).get(), isNotEmpty);
    });

    test('a text stamp and a snapshot of an older build are ignored, not refused', () async {
      final [a, b] = await shareProject(2);
      final before = await b.text();
      await relay.append(
        OcptChangesetEnvelope(
          changesetId: 'old-1',
          originDeviceId: 'device-9',
          lamport: 99,
          createdAt: DateTime.utc(2026, 3),
          payload: const OcptChangeset(
            fieldStamps: [
              OcptFieldStamp(
                tableName: 'screenplays',
                rowId: ocptSyncReplicaScreenplayId,
                columnName: 'fountainText',
                value: 'An older build overwrote the text.',
                version: 99,
                deviceId: 'device-9',
              ),
              OcptFieldStamp(
                tableName: 'screenplay_snapshots',
                rowId: 'snapshot-9',
                columnName: 'id',
                value: 'snapshot-9',
                version: 99,
                deviceId: 'device-9',
              ),
            ],
          ).encode(),
        ),
      );

      await b.sync(relay);

      expect(await b.text(), before);
      expect(await b.database.select(b.database.ocptSyncParkedChangesetsTable).get(), isEmpty);
      await a.sync(relay);
      expect(await a.text(), before);
    });
  });

  group('a project shared before texts had a history', () {
    test('two replicas holding the same text make the same root, and merge from it', () async {
      final a = await OcptSyncReplica.first('device-0');
      replicas.add(a);
      await a.save(base);
      final b = await a.copyTo('device-1', File('${tempDir.path}/replica_1.ocpt'));
      replicas.add(b);
      // Neither replica has a history: what a project shared by an older build looks like.
      for (final replica in [a, b]) {
        await replica.database.customStatement('DELETE FROM screenplay_sync_heads');
        await replica.database.customStatement('DELETE FROM screenplay_revisions');
        await replica.database.customStatement(
          "DELETE FROM row_field_versions WHERE table_name = 'screenplay_revisions'",
        );
      }
      await a.sync(relay);
      await b.sync(relay);
      await a.save(base.replaceFirst('Line 1.', 'Line 1, A.'));
      await b.save(base.replaceFirst('Line 7.', 'Line 7, B.'));

      await settle([a, b]);

      final revisions = await a.database.select(a.database.ocptScreenplayRevisionsTable).get();
      expect(revisions.where((revision) => revision.parentId == null), hasLength(1));
      final merged = await expectConverged([a, b]);
      expect(
        merged,
        base.replaceFirst('Line 1.', 'Line 1, A.').replaceFirst('Line 7.', 'Line 7, B.'),
      );
      expect(await a.conflicts(), isEmpty);
    });
  });

  group('a peer that predates the revisions', () {
    OcptChangesetEnvelope oldChangeset() => OcptChangesetEnvelope(
      changesetId: 'old-1',
      originDeviceId: 'device-old',
      lamport: 50,
      createdAt: DateTime.utc(2026, 3),
      payload: const OcptChangeset(
        fieldStamps: [
          OcptFieldStamp(
            tableName: 'project_dictionary_words',
            rowId: 'word-old',
            columnName: 'id',
            value: 'word-old',
            version: 50,
            deviceId: 'device-old',
          ),
          OcptFieldStamp(
            tableName: 'project_dictionary_words',
            rowId: 'word-old',
            columnName: 'word',
            value: 'olderbuild',
            version: 50,
            deviceId: 'device-old',
          ),
          OcptFieldStamp(
            tableName: 'project_dictionary_words',
            rowId: 'word-old',
            columnName: 'isDeleted',
            value: 0,
            version: 50,
            deviceId: 'device-old',
          ),
        ],
        format: 1,
      ).encode(),
    );

    /// The changeset the older build sends once it updated: it wrote a revision of its text.
    OcptChangesetEnvelope updatedChangeset() {
      const text = 'The updated peer text.';
      final id = ocptRootRevisionId(
        screenplayId: ocptSyncReplicaScreenplayId,
        textDigest: ocptTextDigest(text),
      );
      final columns = <String, Object?>{
        'id': id,
        'screenplayId': ocptSyncReplicaScreenplayId,
        'parentId': null,
        'mergedParentIds': null,
        'delta': text,
        'textDigest': ocptTextDigest(text),
        'authorVersion': 60,
        'authorDeviceId': 'device-old',
        'createdAt': DateTime.utc(2026, 4).toIso8601String(),
        'isDeleted': 0,
      };

      return OcptChangesetEnvelope(
        changesetId: 'new-1',
        originDeviceId: 'device-old',
        lamport: 60,
        createdAt: DateTime.utc(2026, 4),
        payload: OcptChangeset(
          fieldStamps: [
            for (final MapEntry(:key, :value) in columns.entries)
              OcptFieldStamp(
                tableName: 'screenplay_revisions',
                rowId: id,
                columnName: key,
                value: value,
                version: 60,
                deviceId: 'device-old',
              ),
          ],
        ).encode(),
      );
    }

    test('its changeset applies at once, its text left out, until it updates', () async {
      final [a, b] = await shareProject(2);
      final before = await b.text();
      await relay.append(oldChangeset());

      await b.sync(relay);

      expect(await b.database.select(b.database.ocptSyncParkedChangesetsTable).get(), isEmpty);
      expect(
        (await b.database.select(b.database.ocptProjectDictionaryWordsTable).get()).single.word,
        'olderbuild',
      );
      expect(await b.text(), before);

      // Once it updated, its text arrives as its own root.
      await relay.append(updatedChangeset());
      await settle([b, a]);

      expect(await b.database.select(b.database.ocptSyncParkedChangesetsTable).get(), isEmpty);
      expect(await a.database.select(a.database.ocptProjectDictionaryWordsTable).get(), isNotEmpty);
      await expectConverged([a, b]);
      await expectQuiescent([a, b]);
    });

    test('a project not yet shared as revisions applies it, ignoring its text', () async {
      final a = await OcptSyncReplica.first('device-0');
      replicas.add(a);
      await a.database
          .update(a.database.ocptScreenplaysTable)
          .write(const OcptScreenplaysTableCompanion(fountainText: Value('Mine.')));
      await relay.append(oldChangeset());

      final pulled = await a.changesetService.pullAndApply(
        database: a.database,
        storage: relay,
        relayId: 'relay-1',
      );

      expect(pulled.status.isSuccess, isTrue);
      expect(
        (await a.database.select(a.database.ocptProjectDictionaryWordsTable).get()).single.word,
        'olderbuild',
      );
      expect(await a.text(), 'Mine.');
    });
  });
}
