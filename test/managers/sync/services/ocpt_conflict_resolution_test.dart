// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_decisions.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';

import '../../../ocpt_result_expectations.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the tests of the resolution of the conflicts a screenplay merge set aside, between replicas.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  const base = 'INT. HOUSE - DAY\n\nAction one.\n\nEXT. STREET - NIGHT\n\nAction two.';
  const aText = 'Action one, A.';
  const bText = 'Action one, B.';

  late Directory tempDir;
  late OcptFolderRemoteStorage relay;
  final replicas = <OcptSyncReplica>[];

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ocpt_conflict_resolution_test_');
    relay = OcptFolderRemoteStorage(tempDir);
  });

  tearDown(() async {
    for (final replica in replicas) {
      await replica.close();
    }
    replicas.clear();
    await tempDir.delete(recursive: true);
  });

  /// Settle every replica against the relay, enough rounds for everything to circulate.
  Future<void> settle(List<OcptSyncReplica> all) async {
    for (var round = 0; round < 4; round++) {
      for (final replica in all) {
        await replica.sync(relay);
      }
    }
  }

  /// Build two replicas that edited the same passage apart, and settle them on its conflict.
  Future<(OcptSyncReplica, OcptSyncReplica)> conflicted() async {
    final a = await OcptSyncReplica.first('device-0');
    replicas.add(a);
    await a.save(base);
    await a.sync(relay);
    final b = await a.copyTo('device-1', File('${tempDir.path}/b.ocpt'));
    replicas.add(b);
    await a.save(base.replaceFirst('Action one.', aText));
    await b.save(base.replaceFirst('Action one.', bText));
    await settle([a, b]);

    return (a, b);
  }

  Future<OcptConflictResolveOutcome> resolve(
    OcptSyncReplica replica,
    OcptConflictChoice choice, {
    String? editedText,
  }) async {
    final group = (await replica.groups()).single;

    return replica.conflictService
        .resolve(database: replica.database, group: group, choice: choice, editedText: editedText)
        .valueOrFail;
  }

  /// Pull before pushing, the other order a replica meets the relay in.
  Future<void> pullThenPush(OcptSyncReplica replica) async {
    final pulled = await replica.changesetService.pullAndApply(
      database: replica.database,
      storage: relay,
      relayId: 'relay-1',
    );
    expect(pulled.status.isSuccess, isTrue);
    await replica.sync(relay);
  }

  Future<OcptConflictVerdict> verdictOf(OcptSyncReplica replica) async =>
      (await replica.groups()).single.verdict;

  test('a conflict is one open card, the same on both replicas', () async {
    final (a, b) = await conflicted();

    final card = (await a.groups()).single;

    expect(card.isOpen, isTrue);
    expect(card.canTakeOther, isTrue);
    expect(card.sceneNumber, 1);
    expect(card.sceneHeading, 'INT. HOUSE - DAY');
    expect({card.winnerText, card.loserText}, {aText, bText});
    expect(await a.text(), contains(card.winnerText));
    expect((await b.groups()).single.id, card.id);
  });

  test('taking the other version converges the text and the card', () async {
    final (a, b) = await conflicted();
    final card = (await a.groups()).single;

    final outcome = await resolve(a, OcptConflictChoice.takeOther);
    await settle([a, b]);

    expect(outcome, OcptConflictResolveOutcome.resolved);
    expect(await a.text(), contains(card.loserText));
    expect(await a.text(), isNot(contains(card.winnerText)));
    expect(await b.text(), await a.text());
    expect((await a.groups()).single.isOpen, isFalse);
    expect((await b.groups()).single.isOpen, isFalse);
    expect((await b.groups()).single.lastDecision?.choice, OcptConflictChoice.takeOther);
  });

  test('keeping seals a revision, so a stale save cannot flip the text afterwards', () async {
    final (a, b) = await conflicted();
    final before = await a.text();
    final revisionsBefore =
        (await a.database.select(a.database.ocptScreenplayRevisionsTable).get()).length;

    await resolve(a, OcptConflictChoice.keep);

    final revisions = await a.database.select(a.database.ocptScreenplayRevisionsTable).get();
    expect(revisions.length, revisionsBefore + 1);
    expect((await a.groups()).single.lastDecision?.revisionId, isNotEmpty);
    await settle([a, b]);
    // The other replica now edits elsewhere from what it loaded, as a stale buffer does.
    await b.save((await b.text()).replaceFirst('Action two.', 'Action two, B.'));
    await settle([a, b]);

    expect(await a.text(), before.replaceFirst('Action two.', 'Action two, B.'));
    expect(await b.text(), await a.text());
    expect((await a.groups()).single.isOpen, isFalse);
    expect(await a.conflicts(), hasLength(1));
  });

  test('a result composed by hand replaces the passage everywhere', () async {
    final (a, b) = await conflicted();

    await resolve(a, OcptConflictChoice.edit, editedText: 'Action one, merged by hand.');
    await settle([a, b]);

    expect(await b.text(), contains('Action one, merged by hand.'));
    expect(await b.text(), await a.text());
    expect((await b.groups()).single.lastDecision?.outcomeText, 'Action one, merged by hand.');
  });

  test('two equal decisions made apart close the card on both replicas', () async {
    final (a, b) = await conflicted();

    await resolve(a, OcptConflictChoice.keep);
    await resolve(b, OcptConflictChoice.keep);
    await settle([a, b]);

    expect((await a.groups()).single.isOpen, isFalse);
    expect((await b.groups()).single.isOpen, isFalse);
  });

  for (final orderName in ['push before pull', 'pull before push']) {
    for (final aTakes in [true, false]) {
      test('opposite decisions made apart ($orderName, ${aTakes ? 'device-0' : 'device-1'} takes) '
          'reopen one card, then an informed decision closes it, text included', () async {
        final (a, b) = await conflicted();
        final other = aTakes ? a : b;
        final keeper = aTakes ? b : a;

        await resolve(keeper, OcptConflictChoice.edit, editedText: 'Action one, K.');
        await resolve(other, OcptConflictChoice.edit, editedText: 'Action one, O.');
        for (var round = 0; round < 4; round++) {
          for (final replica in [a, b]) {
            orderName == 'push before pull'
                ? await replica.sync(relay)
                : await pullThenPush(replica);
          }
        }

        // One card, no second row beside the reopened one, the same text on both.
        expect(await a.conflicts(), hasLength(1));
        expect(await b.conflicts(), hasLength(1));
        for (final replica in [a, b]) {
          final verdict = await verdictOf(replica);
          expect(verdict.phase, OcptConflictPhase.reopened);
          expect(verdict.candidates, hasLength(2));
          expect(
            (await replica.groups()).single.currentText,
            isNot((await replica.groups()).single.otherText),
          );
        }
        expect(await b.text(), await a.text());
        final inText = (await a.groups()).single.currentText;
        expect(await a.text(), contains(inText));

        await resolve(a, OcptConflictChoice.keep);
        await settle([a, b]);

        expect((await a.groups()).single.isOpen, isFalse);
        expect((await b.groups()).single.isOpen, isFalse);
        expect(await a.text(), contains(inText));
        expect(await b.text(), await a.text());
        expect(await a.conflicts(), hasLength(1));
      });
    }
  }

  test('three replicas settle on the same cards and text, and then stop exchanging', () async {
    final (a, b) = await conflicted();
    final c = await a.copyTo('device-2', File('${tempDir.path}/c.ocpt'));
    replicas.add(c);
    await settle([a, b, c]);

    await resolve(a, OcptConflictChoice.keep);
    await resolve(b, OcptConflictChoice.takeOther);
    await resolve(c, OcptConflictChoice.edit, editedText: 'Action one, C.');
    await settle([a, b, c]);

    for (final replica in [a, b, c]) {
      expect((await verdictOf(replica)).phase, OcptConflictPhase.reopened);
      expect((await verdictOf(replica)).candidates, hasLength(3));
    }
    expect(await b.text(), await a.text());
    expect(await c.text(), await a.text());

    final texts = [await a.text(), await b.text(), await c.text()];
    final before = [
      for (final replica in [a, b, c]) (await replica.groups()).single.verdict.standing,
    ];
    await settle([a, b, c]);
    expect([await a.text(), await b.text(), await c.text()], texts);
    expect([
      for (final replica in [a, b, c]) (await replica.groups()).single.verdict.standing,
    ], before);
  });

  for (final index in [0, 1]) {
    test(
      'of three outcomes that stand, the other ${index + 1} is taken through the card',
      () async {
        final (a, b) = await conflicted();
        final c = await a.copyTo('device-2', File('${tempDir.path}/c.ocpt'));
        replicas.add(c);
        await settle([a, b, c]);
        await resolve(a, OcptConflictChoice.edit, editedText: 'Action one, from a.');
        await resolve(b, OcptConflictChoice.edit, editedText: 'Action one, from b.');
        await resolve(c, OcptConflictChoice.edit, editedText: 'Action one, from c.');
        await settle([a, b, c]);

        final card = (await a.groups()).single;
        expect(card.verdict.candidates, hasLength(3));
        expect(card.others, hasLength(2));
        final taken = card.others[index];

        final outcome = await a.conflictService
            .resolve(
              database: a.database,
              group: card,
              choice: OcptConflictChoice.takeOther,
              takenDecisionId: taken.id,
            )
            .valueOrFail;
        await settle([a, b, c]);

        expect(outcome, OcptConflictResolveOutcome.resolved);
        for (final replica in [a, b, c]) {
          expect(await replica.text(), contains(taken.outcomeText));
          expect((await replica.groups()).single.isOpen, isFalse);
        }
      },
    );
  }

  test('the version set aside cannot be put back once the passage that stayed is gone', () async {
    final (a, _) = await conflicted();
    final card = (await a.groups()).single;
    await a.save((await a.text()).replaceFirst(card.winnerText, 'Rewritten since.'));

    final outcome = await resolve(a, OcptConflictChoice.takeOther);

    expect((await a.groups()).single.canTakeOther, isFalse);
    expect(outcome, OcptConflictResolveOutcome.passageNotFound);
    expect((await a.groups()).single.isOpen, isTrue);
    expect(await a.text(), contains('Rewritten since.'));
  });

  test('an edit of a rewritten passage starts from the text found by its context', () async {
    final (a, _) = await conflicted();
    final card = (await a.groups()).single;
    await a.save((await a.text()).replaceFirst(card.winnerText, 'Rewritten since.'));

    final shown = (await a.groups()).single;
    expect(shown.canTakeOther, isFalse);
    expect(shown.gapText, 'Rewritten since.');

    final outcome = await resolve(a, OcptConflictChoice.edit, editedText: 'Final version.');

    expect(outcome, OcptConflictResolveOutcome.resolved);
    expect(await a.text(), contains('Final version.'));
    expect(await a.text(), isNot(contains('Rewritten since.')));
    expect((await a.groups()).single.lastDecision?.discardedText, 'Rewritten since.');
  });

  test('an edit with no place to find only records the result', () async {
    final (a, _) = await conflicted();
    await a.save('Something else entirely.');

    final shown = (await a.groups()).single;
    expect(shown.gapText, isNull);

    final outcome = await resolve(a, OcptConflictChoice.edit, editedText: 'Final version.');

    expect(outcome, OcptConflictResolveOutcome.resolvedWithoutPlacing);
    expect(await a.text(), 'Something else entirely.');
  });

  test('the other version is still put back after a neighbouring line changed', () async {
    final (a, _) = await conflicted();
    final card = (await a.groups()).single;
    await a.save((await a.text()).replaceFirst('INT. HOUSE - DAY', '#3# INT. HOUSE - DAY'));

    final outcome = await resolve(a, OcptConflictChoice.takeOther);

    expect(outcome, OcptConflictResolveOutcome.resolved);
    expect(await a.text(), contains(card.loserText));
  });

  test('a decision made more than thirty days ago is not shown, and nothing is deleted', () async {
    final (a, b) = await conflicted();
    await resolve(a, OcptConflictChoice.keep);
    await settle([a, b]);

    final later = DateTime.now().add(const Duration(days: 31));
    final shown = await a.conflictService
        .loadGroups(fileDatabase: a.database, now: later)
        .valueOrFail;

    expect(shown, isEmpty);
    expect(await a.groups(), hasLength(1));
    expect(await a.database.select(a.database.ocptSyncConflictDecisionsTable).get(), isNotEmpty);
  });

  test('a decision with a choice this build does not know is kept and ignored', () async {
    final (a, _) = await conflicted();
    final card = (await a.groups()).single;
    await a.database.customStatement(
      "INSERT INTO sync_conflict_decisions (id, conflict_id, choice, outcome_digest, device_id, "
      "decided_at, is_deleted) VALUES ('future', '${card.id}', 'merge', 'x', 'device-9', "
      "'2026-01-01T00:00:00.000', 0)",
    );

    final after = (await a.groups()).single;

    expect(after.isOpen, isTrue);
    expect(after.decisions, isEmpty);
  });

  /// Copy the conflict row of [replica] under the id [id], with [change] applied to the copy.
  Future<void> copyConflict(OcptSyncReplica replica, String id, {String change = ''}) async {
    final row = (await replica.conflicts()).first;
    await replica.database.customStatement(
      "INSERT INTO sync_conflicts SELECT '$id' AS id, kind, target_table_name, row_id, "
      'column_name, screenplay_id, revision_id, '
      "${change.isEmpty ? 'step_id' : change}, start_line, "
      'base_text, winner_text, loser_text, context_before, context_after, winner_device_id, '
      'winner_version, loser_device_id, loser_version, is_from_restore, detected_at, '
      'is_deleted FROM sync_conflicts '
      "WHERE id = '${row.id}'",
    );
  }

  test(
    'rows of another merge step about the same lost passage are one card, resolved together',
    () async {
      final (a, _) = await conflicted();
      await copyConflict(a, 'other-step', change: "'another-step' AS step_id");

      final card = (await a.groups()).single;
      expect(card.rowIds, hasLength(2));

      await resolve(a, OcptConflictChoice.keep);

      expect((await a.groups()).single.isOpen, isFalse);
      expect(
        await a.database.select(a.database.ocptSyncConflictDecisionsTable).get(),
        hasLength(2),
      );
    },
  );

  test('a later step ending on the same revision is still the same card', () async {
    final (a, _) = await conflicted();
    await copyConflict(a, 'later-step', change: "'later' AS step_id");

    final card = (await a.groups()).single;

    expect(card.rowIds, hasLength(2));
    await resolve(a, OcptConflictChoice.keep);
    expect((await a.groups()).single.isOpen, isFalse);
  });

  test('the row standing for a card is the one whose kept passage is in the text', () async {
    final (a, _) = await conflicted();
    final kept = (await a.groups()).single.winnerText;
    await copyConflict(a, 'older-step', change: "'older' AS step_id");
    await (a.database.update(
      a.database.ocptSyncConflictsTable,
    )..where((table) => table.id.equals('older-step'))).write(
      OcptSyncConflictsTableCompanion(
        winnerText: const Value('gone'),
        detectedAt: Value(DateTime.utc(2000)),
      ),
    );

    final card = (await a.groups()).single;

    expect(card.rowIds, hasLength(2));
    expect(card.winnerText, kept);
    expect(card.canTakeOther, isTrue);
  });

  test(
    'a winner that edited its passage again offline leaves one card, closed in one go',
    () async {
      final a = await OcptSyncReplica.first('device-0');
      replicas.add(a);
      await a.save(base);
      await a.sync(relay);
      final b = await a.copyTo('device-1', File('${tempDir.path}/b.ocpt'));
      replicas.add(b);
      await b.save(base.replaceFirst('Action one.', bText));
      await b.sync(relay);
      await a.save(base.replaceFirst('Action one.', aText));
      await a.sync(relay);
      // `b`, whose edit won, writes the passage again before it hears of `a`'s edit.
      await b.save((await b.text()).replaceFirst(bText, 'Action one, B again.'));
      await settle([a, b]);

      // Each merge wrote its own row about the same lost passage; there is one card for them.
      for (final replica in [a, b]) {
        expect(await replica.conflicts(), hasLength(2), reason: replica.deviceId);
        final cards = await replica.groups();
        expect(cards, hasLength(1), reason: replica.deviceId);
        expect(cards.single.rowIds, hasLength(2));
        expect(cards.single.winnerText, 'Action one, B again.');
        expect(cards.single.canTakeOther, isTrue);
      }

      await resolve(a, OcptConflictChoice.keep);
      await settle([a, b]);

      expect((await a.groups()).single.isOpen, isFalse);
      expect((await b.groups()).single.isOpen, isFalse);
    },
  );

  test('a third replica joining late never splits the card, whatever its ids sort like', () async {
    // The ids of the revisions are random, so repeating covers a leaf sorting before and after.
    for (var i = 0; i < 6; i++) {
      final (a, b) = await conflicted();
      final c = await a.copyTo('device-2-$i', File('${tempDir.path}/c$i.ocpt'));
      replicas.add(c);
      await c.save((await c.text()).replaceFirst('Action two.', 'Action two, C.'));
      await settle([a, b, c]);

      for (final replica in [a, b, c]) {
        final cards = await replica.groups();
        expect(cards, hasLength(1), reason: '$i ${replica.deviceId}');
        expect(cards.single.rowIds, hasLength((await replica.conflicts()).length));
      }

      await resolve(a, OcptConflictChoice.keep);
      await settle([a, b, c]);

      for (final replica in [a, b, c]) {
        expect((await replica.groups()).single.isOpen, isFalse, reason: '$i ${replica.deviceId}');
      }

      for (final replica in [a, b, c]) {
        await replica.close();
      }
      replicas.clear();
      // A relay of its own for the next round.
      for (final entry in tempDir.listSync()) {
        entry.deleteSync(recursive: true);
      }
    }
  });

  test('two rows of one merge step are two cards, however alike', () async {
    final (a, _) = await conflicted();
    await copyConflict(a, 'same-step');

    expect(await a.groups(), hasLength(2));
  });

  test('rows with another lost text, base text or loser are other cards', () async {
    final (a, _) = await conflicted();
    await copyConflict(a, 'other-loser', change: "'x' AS step_id");
    await a.database.customStatement(
      "UPDATE sync_conflicts SET loser_text = 'Oui.', base_text = 'Oui.' WHERE id = 'other-loser'",
    );

    expect(await a.groups(), hasLength(2));
  });

  test(
    'a whole-text conflict records the real text on Keep and never offers an empty one',
    () async {
      final a = await OcptSyncReplica.first('device-0');
      final b = await OcptSyncReplica.first('device-1');
      replicas.addAll([a, b]);
      await a.save(base);
      await b.save('Something else entirely.');
      await settle([a, b]);
      final card = (await a.groups()).single;
      expect(card.isFullText, isTrue);

      await resolve(a, OcptConflictChoice.keep);
      await resolve(b, OcptConflictChoice.takeOther);
      await settle([a, b]);

      for (final replica in [a, b]) {
        final decisions = (await replica.groups()).single.decisions;
        expect(decisions.map((d) => d.outcomeText), everyElement(isNotEmpty));
        expect(
          (await replica.groups()).single.others.map((d) => d.outcomeText),
          everyElement(isNotEmpty),
        );
        expect(await replica.text(), isNotEmpty);
      }
      expect(await b.text(), await a.text());
    },
  );

  test('a card decided or reopened since it was shown refuses a stale decision', () async {
    final (a, b) = await conflicted();
    final shown = (await a.groups()).single;
    await resolve(b, OcptConflictChoice.keep);
    await settle([a, b]);

    final stale = await a.conflictService
        .resolve(
          database: a.database,
          group: shown,
          choice: OcptConflictChoice.takeOther,
          expectedStandingIds: const [],
        )
        .valueOrFail;

    expect(stale, OcptConflictResolveOutcome.changed);
    expect(await a.text(), await b.text());
  });

  test('nothing is in the text when a passage was rewritten: no version is kept', () async {
    final (a, b) = await conflicted();
    await resolve(a, OcptConflictChoice.edit, editedText: 'K from a');
    await resolve(b, OcptConflictChoice.edit, editedText: 'K from b');
    await settle([a, b]);
    final inText = (await a.groups()).single.currentText;
    await a.save((await a.text()).replaceFirst(inText, 'Rewritten by hand.'));

    final card = (await a.groups()).single;

    expect(card.isPresentKnown, isFalse);
    expect(card.canTakeOther, isFalse);
    expect(await a.text(), contains('Rewritten by hand.'));
  });
}
