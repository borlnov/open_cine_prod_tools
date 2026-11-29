// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_decisions.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the tests of the decisions two replicas take apart about one multi-line conflict.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  const passage = 'one\ntwo\nthree';
  const base = 'INT. HOUSE - DAY\n\n$passage\n\nEXT. STREET - NIGHT\n\nAction two.';
  const aText = 'a one\na two\na three';
  const bText = 'b one\nb two\nb three';
  const keeperOutcome = 'K first\nshared two\nshared three';
  const otherOutcome = 'O first\nshared two\nshared three';

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ocpt_concurrent_decisions_test_');
    relay = OcptFolderRemoteStorage(tempDir);
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  Future<void> settle(List<OcptSyncReplica> all) async {
    for (var round = 0; round < 4; round++) {
      for (final replica in all) {
        await replica.sync(relay);
      }
    }
  }

  Future<void> pullThenPush(OcptSyncReplica replica) async {
    final pulled = await replica.changesetService.pullAndApply(
      database: replica.database,
      storage: relay,
      relayId: 'relay-1',
    );
    expect(pulled.status.isSuccess, isTrue);
    await replica.sync(relay);
  }

  Future<(OcptSyncReplica, OcptSyncReplica)> conflicted() async {
    final a = await OcptSyncReplica.first('device-0');
    replicas.add(a);
    await a.save(base);
    await a.sync(relay);
    final b = await a.copyTo('device-1', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await a.save(base.replaceFirst(passage, aText));
    await b.save(base.replaceFirst(passage, bText));
    await settle([a, b]);

    return (a, b);
  }

  Future<void> edit(OcptSyncReplica replica, String outcome) async {
    final group = (await replica.groups()).single;
    await replica.conflictService
        .resolve(
          database: replica.database,
          group: group,
          choice: OcptConflictChoice.edit,
          editedText: outcome,
        )
        .valueOrFail;
  }

  for (final orderName in ['push before pull', 'pull before push']) {
    for (final aTakes in [true, false]) {
      for (final withThird in [false, true]) {
        test('two multi-line edits made apart ($orderName, ${aTakes ? 'device-0' : 'device-1'} '
            'second${withThird ? ', a third unrelated edit alongside' : ''}) reopen the one card '
            'and add no row', () async {
          final (a, b) = await conflicted();
          final all = [a, b];
          if (withThird) {
            final c = await a.copyTo('device-2', File('${tempDir.path}/c.ocpt'));
            replicas.add(c);
            all.add(c);
            await settle(all);
          }

          await edit(aTakes ? b : a, keeperOutcome);
          await edit(aTakes ? a : b, otherOutcome);
          if (withThird) {
            await all.last.save((await all.last.text()).replaceFirst('Action two.', 'Action 2.'));
          }
          for (var round = 0; round < 4; round++) {
            for (final replica in all) {
              orderName == 'push before pull'
                  ? await replica.sync(relay)
                  : await pullThenPush(replica);
            }
          }

          for (final replica in all) {
            expect(await replica.conflicts(), hasLength(1), reason: replica.deviceId);
            final verdict = (await replica.groups()).single.verdict;
            expect(verdict.phase, OcptConflictPhase.reopened, reason: replica.deviceId);
            expect(verdict.candidates, hasLength(2));
            expect(await replica.text(), await a.text());
          }
          if (withThird) {
            expect(await a.text(), contains('Action 2.'));
          }
        });
      }
    }
  }

  test('a new conflict whose texts equal two old decisions is a card of its own', () async {
    final (a, b) = await conflicted();
    await edit(a, keeperOutcome);
    await settle([a, b]);
    await edit(b, otherOutcome);
    await settle([a, b]);
    expect((await a.groups()).single.isOpen, isFalse);

    // Both replicas know both decisions now; one puts the first line back to what the older one
    // left, the other writes yet another, which is a real conflict between two edits.
    await a.save((await a.text()).replaceFirst('O first', 'K first'));
    await b.save((await b.text()).replaceFirst('O first', 'O first, again'));
    await settle([a, b]);

    expect(await a.conflicts(), hasLength(2));
    expect((await a.groups()).where((group) => group.isOpen), hasLength(1));
    expect(await b.text(), await a.text());
  });
}
