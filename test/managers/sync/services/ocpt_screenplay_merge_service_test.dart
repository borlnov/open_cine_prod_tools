// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter_test/flutter_test.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_line_delta.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_revision_ids.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_changeset.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_stamp.dart';
import 'package:open_cine_prod_tools/types/ocpt_parked_changeset_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_status.dart';

import 'ocpt_sync_replica_test_doubles.dart';

/// Run the tests of the sealing and merging of a screenplay's text from its revisions.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  const base = 'INT. HOUSE - DAY\n\nAction one.\n\nEXT. STREET - NIGHT\n\nAction two.';

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ocpt_screenplay_merge_service_test_');
    relay = OcptFolderRemoteStorage(tempDir);
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  Future<OcptSyncReplica> first() async {
    final replica = await OcptSyncReplica.first('device-0');
    replicas.add(replica);

    return replica;
  }

  Future<List<OcptScreenplayRevisionRow>> revisionsOf(OcptSyncReplica replica) =>
      (replica.database.select(
        replica.database.ocptScreenplayRevisionsTable,
      )..orderBy([(table) => OrderingTerm.asc(table.authorVersion)])).get();

  Future<OcptScreenplaySyncHeadRow?> headOf(OcptSyncReplica replica) =>
      replica.database.select(replica.database.ocptScreenplaySyncHeadsTable).getSingleOrNull();

  group('sealing', () {
    test('a project nobody shares holds no revision', () async {
      final replica = await first();

      await replica.save(base);
      await replica.save('$base\n\nMore.');

      expect(await revisionsOf(replica), isEmpty);
      expect(await headOf(replica), isNull);
    });

    test('a replica with no text and no history records nothing', () async {
      final replica = await first();

      await replica.seal();

      expect(await revisionsOf(replica), isEmpty);
    });

    test('the first seal records the text as a root whose id comes from its digest', () async {
      final replica = await first();
      await replica.save(base);

      await replica.seal();

      final root = (await revisionsOf(replica)).single;
      expect(root.parentId, isNull);
      // A root is the same row on every replica: its authorship is fixed.
      expect(root.authorVersion, 0);
      expect(root.authorDeviceId, isEmpty);
      expect(root.createdAt, DateTime.utc(2000));
      expect(root.delta, base);
      expect(root.textDigest, ocptTextDigest(base));
      expect(
        root.id,
        ocptRootRevisionId(screenplayId: ocptSyncReplicaScreenplayId, textDigest: root.textDigest),
      );
      expect((await headOf(replica))!.headRevisionIds, root.id);
      expect((await headOf(replica))!.headText, base);
    });

    test(
      'a later edit is recorded as a child of the head, by a delta that gives it back',
      () async {
        final replica = await first();
        await replica.save(base);
        await replica.seal();
        await replica.save(base.replaceFirst('Action one.', 'Action 1.'));

        await replica.seal();
        await replica.seal();

        final revisions = await revisionsOf(replica);
        expect(revisions, hasLength(2), reason: 'a text sealed twice is recorded once');
        final child = revisions.last;
        expect(child.parentId, revisions.first.id);
        expect(child.authorDeviceId, 'device-0');
        expect(OcptLineDelta.decode(child.delta).applyTo(base), await replica.text());
        expect(child.textDigest, ocptTextDigest(await replica.text()));
      },
    );

    test('the revisions are stamped, and so leave with the next push', () async {
      final replica = await first();
      await replica.save(base);

      await replica.sync(relay);

      final stamped =
          (await replica.database.select(replica.database.ocptRowFieldVersionsTable).get()).where(
            (stamp) => stamp.targetTableName == 'screenplay_revisions',
          );
      expect(stamped, isNotEmpty);
    });

    test('a text the replica restores is sealed like any edit', () async {
      final replica = await first();
      await replica.save(base);
      await replica.seal();

      // A restore overwrites the working text without going through the history.
      await replica.database.customStatement("UPDATE screenplays SET fountain_text = 'Restored.'");
      await replica.seal();

      expect((await headOf(replica))!.headText, 'Restored.');
      expect(await revisionsOf(replica), hasLength(2));
    });
  });

  group('merging', () {
    test('a replica with no text adopts the text of the revision another replica sent', () async {
      final a = await first();
      await a.save(base);
      await a.sync(relay);

      final b = await OcptSyncReplica.first('device-1');
      replicas.add(b);
      await b.sync(relay);

      expect(await b.text(), base);
      expect((await headOf(b))!.headRevisionIds, (await headOf(a))!.headRevisionIds);
      expect(await b.conflicts(), isEmpty);
    });

    test('a revision that descends from the head moves the head without a merge', () async {
      final a = await first();
      await a.save(base);
      await a.sync(relay);
      final b = await a.copyTo('device-1', File('${tempDir.path}/b.ocpt'));
      replicas.add(b);

      await a.save(base.replaceFirst('Action one.', 'Action 1.'));
      await a.sync(relay);
      await b.sync(relay);

      expect(await b.text(), await a.text());
      expect(
        (await revisionsOf(b)).where((revision) => revision.mergedParentIds != null),
        isEmpty,
        reason: 'no merge revision was needed',
      );
    });

    test(
      'two histories with no common ancestor keep the later whole text and set the other aside',
      () async {
        final a = await first();
        final b = await OcptSyncReplica.first('device-1');
        replicas.add(b);
        await a.save(base);
        await b.save('Something else entirely.');

        for (var round = 0; round < 3; round++) {
          await a.sync(relay);
          await b.sync(relay);
        }

        expect(await a.text(), await b.text());
        final conflict = (await a.conflicts()).single;
        expect(await b.conflicts(), [conflict]);
        expect(conflict.kind, OcptSyncConflictKind.screenplayFullText);
        expect({await a.text(), conflict.loserText}, {base, 'Something else entirely.'});
      },
    );
  });

  group('what the merge keeps and what it waits for', () {
    test('a conflict once recorded is never written over by a later merge', () async {
      final a = await first();
      await a.save(base);
      await a.sync(relay);
      final b = await a.copyTo('device-1', File('${tempDir.path}/b.ocpt'));
      replicas.add(b);
      await a.save(base.replaceFirst('Action one.', 'Action one, A.'));
      await b.save(base.replaceFirst('Action one.', 'Action one, B.'));
      for (var round = 0; round < 3; round++) {
        await a.sync(relay);
        await b.sync(relay);
      }
      final conflict = (await a.conflicts()).single;

      await a.database.customStatement(
        "UPDATE sync_conflicts SET status = 'resolved', resolution_record = 'kept'",
      );
      await a.database.customStatement('DELETE FROM screenplay_sync_heads');
      await a.save(base.replaceFirst('Action one.', 'Action one, A.').replaceFirst('two', 'TWO'));
      for (var round = 0; round < 3; round++) {
        await a.sync(relay);
        await b.sync(relay);
      }

      final after = (await a.conflicts()).firstWhere((row) => row.id == conflict.id);
      expect(after.status, OcptSyncConflictStatus.resolved);
      expect(after.resolutionRecord, 'kept');
    });

    test(
      'a revision whose text cannot be rebuilt parks its changeset, which is not applied',
      () async {
        final a = await first();
        await a.save(base);
        await a.sync(relay);
        final b = await a.copyTo('device-1', File('${tempDir.path}/b.ocpt'));
        replicas.add(b);
        final parent = (await revisionsOf(b)).single;
        const text = 'Rewritten.';
        const id = 'broken-revision';
        final columns = <String, Object?>{
          'id': id,
          'screenplayId': ocptSyncReplicaScreenplayId,
          'parentId': parent.id,
          'mergedParentIds': null,
          'delta': ocptComputeLineDelta(base, text).encode(),
          // A digest that is not the text's: the revision cannot be verified.
          'textDigest': ocptTextDigest('something else'),
          'authorVersion': 90,
          'authorDeviceId': 'device-x',
          'createdAt': DateTime.utc(2026, 5).toIso8601String(),
          'isDeleted': 0,
        };
        await relay.append(
          OcptChangesetEnvelope(
            changesetId: 'broken-1',
            originDeviceId: 'device-x',
            lamport: 90,
            createdAt: DateTime.utc(2026, 5),
            payload: OcptChangeset(
              fieldStamps: [
                for (final MapEntry(:key, :value) in columns.entries)
                  OcptFieldStamp(
                    tableName: 'screenplay_revisions',
                    rowId: id,
                    columnName: key,
                    value: value,
                    version: 90,
                    deviceId: 'device-x',
                  ),
              ],
            ).encode(),
          ),
        );

        await b.sync(relay);

        final parked = await b.database.select(b.database.ocptSyncParkedChangesetsTable).get();
        expect(parked.single.reason, OcptParkedChangesetReason.missingDependency);
        expect(await revisionsOf(b), [parent], reason: 'the revision was not kept');
        expect(await b.text(), base);
        final summary = await b.changesetService.parkedSummary(database: b.database);
        expect(summary.count, 1);
      },
    );
  });
}
