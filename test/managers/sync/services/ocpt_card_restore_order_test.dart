// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_conflict_cards.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the tests of restoring a card that holds the edits of one long text by two editors.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await createRelayDirectory('ocpt_card_restore_order_');
    relay = OcptFolderRemoteStorage(Directory('${tempDir.path}/relay')..createSync());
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

  /// A deletes a shot that B and C edit apart; [pullsBFirst] tells which edit A learns of first.
  Future<List<OcptSyncReplica>> deletedAndEditedTwice({required bool pullsBFirst}) async {
    final a = await OcptSyncReplica.first('device-a');
    replicas.add(a);
    await a.insertShot('shot-1');
    await a.sync(relay);
    final b = await a.copyTo('device-b', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await b.sync(relay);
    final c = await a.copyTo('device-c', File('${tempDir.path}/c.ocpt'));
    replicas.add(c);
    await c.sync(relay);

    await a.deleteRow('shots', 'shot-1');
    await a.sync(relay);
    // B writes a lot (its clock runs ahead of C's), then C writes once: B's edit is the newest by
    // version, whichever of the two A learns of last.
    for (var i = 0; i < 3; i++) {
      await b.setColumns('shots', 'shot-1', {'notes': 'B note $i'});
    }
    await b.setColumns('shots', 'shot-1', {'framing': 'framing of B'});
    await c.setColumns('shots', 'shot-1', {'framing': 'framing of C'});
    final first = pullsBFirst ? b : c;
    final second = pullsBFirst ? c : b;
    await first.sync(relay);
    await a.sync(relay);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await second.sync(relay);
    await a.sync(relay);

    return [a, b, c];
  }

  for (final pullsBFirst in [true, false]) {
    test('restoring leaves the edit newest by version in place whichever was learned of last '
        '(B first: $pullsBFirst)', () async {
      final all = await deletedAndEditedTwice(pullsBFirst: pullsBFirst);
      final a = all.first;
      final card = ocptFieldConflictCards((await a.fieldConflicts()).conflicts)
          .singleWhere((card) => card.kind == OcptSyncConflictKind.editVersusDelete);

      final outcome = await a.conflictService
          .resolveFieldCard(database: a.database, card: card, choice: OcptConflictChoice.restore)
          .valueOrFail;
      await settle(all);

      expect(outcome, OcptConflictResolveOutcome.resolved);
      for (final replica in all) {
        expect(await replica.read('shots', 'shot-1', 'is_deleted'), 0, reason: replica.deviceId);
        expect(
          await replica.read('shots', 'shot-1', 'framing'),
          'framing of B',
          reason: '${replica.deviceId} holds the edit newest by version',
        );
        final open = ocptFieldConflictCards((await replica.fieldConflicts()).conflicts)
            .where((card) => card.isOpen);
        for (final card in open) {
          for (final row in card.openRows) {
            expect(
              row.loserValue,
              isNot(row.currentValue),
              reason: '${replica.deviceId}: an open conflict tells of the value in place',
            );
          }
        }
      }
      await expectSameConflicts(all);
    });
  }
}
