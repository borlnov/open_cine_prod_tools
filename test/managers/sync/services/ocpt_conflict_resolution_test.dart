// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_resolution_record.dart';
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

  test('a conflict is one open card, the same on both replicas', () async {
    final (a, b) = await conflicted();

    final card = (await a.groups()).single;

    expect(card.isOpen, isTrue);
    expect(card.canTakeOther, isTrue);
    expect(card.sceneNumber, 1);
    expect(card.sceneHeading, 'INT. HOUSE - DAY');
    expect({card.winnerText, card.loserText}, {aText, bText});
    expect(card.winnerText, isNot(card.loserText));
    expect(await a.text(), contains(card.winnerText));
    expect((await b.groups()).single.id, card.id);
  });

  test('taking the other version on one replica converges the text and the status', () async {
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
    expect((await b.groups()).single.record?.choice, OcptConflictChoice.takeOther);
  });

  test('keeping the version in the text leaves the text and closes the card', () async {
    final (a, b) = await conflicted();
    final before = await a.text();

    await resolve(b, OcptConflictChoice.keep);
    await settle([a, b]);

    expect(await a.text(), before);
    expect(await b.text(), before);
    expect((await a.groups()).single.isOpen, isFalse);
  });

  test('a result composed by hand replaces the passage everywhere', () async {
    final (a, b) = await conflicted();

    await resolve(a, OcptConflictChoice.edit, editedText: 'Action one, merged by hand.');
    await settle([a, b]);

    expect(await b.text(), contains('Action one, merged by hand.'));
    expect(await b.text(), await a.text());
    expect((await b.groups()).single.record?.resolvedText, 'Action one, merged by hand.');
  });

  test('two equal decisions made apart close the card on both replicas', () async {
    final (a, b) = await conflicted();

    await resolve(a, OcptConflictChoice.keep);
    await resolve(b, OcptConflictChoice.keep);
    await settle([a, b]);

    expect((await a.groups()).single.isOpen, isFalse);
    expect((await b.groups()).single.isOpen, isFalse);
    expect((await a.groups()).single.record, (await b.groups()).single.record);
  });

  test('two different decisions made apart reopen the card the same way, and an informed '
      'one closes it', () async {
    final (a, b) = await conflicted();

    await resolve(a, OcptConflictChoice.keep);
    await resolve(b, OcptConflictChoice.takeOther);
    await settle([a, b]);

    final onA = (await a.groups()).single;
    final onB = (await b.groups()).single;
    expect(onA.isOpen, isTrue);
    expect(onB.isOpen, isTrue);
    expect(onA.record, onB.record);
    expect(onA.record?.choice, OcptConflictChoice.reopened);
    expect(onA.record?.alternatives, hasLength(2));
    expect(await b.text(), await a.text());

    await resolve(b, OcptConflictChoice.keep);
    await settle([a, b]);

    expect((await a.groups()).single.isOpen, isFalse);
    expect((await b.groups()).single.isOpen, isFalse);
    expect((await a.groups()).single.record, (await b.groups()).single.record);
  });

  test('three replicas settle on the same cards and text, and then stop exchanging', () async {
    final (a, b) = await conflicted();
    final c = await a.copyTo('device-2', File('${tempDir.path}/c.ocpt'));
    replicas.add(c);
    await settle([a, b, c]);

    await resolve(a, OcptConflictChoice.keep);
    await resolve(b, OcptConflictChoice.takeOther);
    await resolve(c, OcptConflictChoice.edit, editedText: 'Action one, C.');
    await settle([a, b, c]);

    final records = [
      for (final replica in [a, b, c]) (await replica.groups()).single.record,
    ];
    expect(records.toSet(), hasLength(1));
    expect(records.first?.choice, OcptConflictChoice.reopened);
    expect(await b.text(), await a.text());
    expect(await c.text(), await a.text());

    // Quiescence: another round of every replica changes nothing anywhere.
    final texts = [await a.text(), await b.text(), await c.text()];
    final before = [
      for (final replica in [a, b, c]) (await replica.groups()).single,
    ];
    await settle([a, b, c]);
    expect([await a.text(), await b.text(), await c.text()], texts);
    expect([
      for (final replica in [a, b, c]) (await replica.groups()).single,
    ], before);
  });

  test('the version set aside cannot be put back once the passage that stayed changed', () async {
    final (a, _) = await conflicted();
    final card = (await a.groups()).single;
    await a.save((await a.text()).replaceFirst(card.winnerText, 'Rewritten since.'));

    final changed = (await a.groups()).single;
    final outcome = await resolve(a, OcptConflictChoice.takeOther);

    expect(changed.canTakeOther, isFalse);
    expect(outcome, OcptConflictResolveOutcome.passageNotFound);
    expect((await a.groups()).single.isOpen, isTrue);
    expect(await a.text(), contains('Rewritten since.'));
  });

  test('keeping stays possible when the passage changed', () async {
    final (a, _) = await conflicted();
    final card = (await a.groups()).single;
    await a.save((await a.text()).replaceFirst(card.winnerText, 'Rewritten since.'));

    final outcome = await resolve(a, OcptConflictChoice.keep);

    expect(outcome, OcptConflictResolveOutcome.resolved);
    expect(await a.text(), contains('Rewritten since.'));
  });

  test('rows about the same lost passage are one card, resolved together', () async {
    final (a, _) = await conflicted();
    final row = (await a.conflicts()).single;
    // A second row for the same lost passage, as a step superseded by a later leaf can leave.
    await a.database.customStatement(
      'INSERT INTO sync_conflicts (id, kind, target_table_name, row_id, column_name, '
      'screenplay_id, '
      'revision_id, start_line, base_text, winner_text, loser_text, context_before, '
      'context_after, winner_device_id, winner_version, loser_device_id, loser_version, '
      "detected_at, status, is_deleted) SELECT 'duplicate', kind, target_table_name, row_id, "
      'column_name, screenplay_id, revision_id, start_line, base_text, winner_text, loser_text, '
      'context_before, context_after, winner_device_id, winner_version, loser_device_id, '
      'loser_version, detected_at, status, is_deleted FROM sync_conflicts '
      "WHERE id = '${row.id}'",
    );

    final card = (await a.groups()).single;
    expect(card.rowIds, hasLength(2));

    await resolve(a, OcptConflictChoice.keep);
    final rows = await a.conflicts();
    expect(rows.map((row) => row.resolutionRecord), everyElement(isNotNull));
    expect(
      rows.map((row) => OcptConflictResolutionRecord.tryParse(row.resolutionRecord)!.id).toSet(),
      hasLength(2),
    );
  });

  test('a resolved conflict is tombstoned thirty days later, on every replica', () async {
    final (a, b) = await conflicted();
    await resolve(a, OcptConflictChoice.keep);
    await settle([a, b]);

    await a.conflictService
        .purgeResolved(fileDatabase: a.database, now: DateTime.now().add(const Duration(days: 29)))
        .okOrFail;
    expect(await a.groups(), hasLength(1));

    await a.conflictService
        .purgeResolved(fileDatabase: a.database, now: DateTime.now().add(const Duration(days: 31)))
        .okOrFail;
    await settle([a, b]);

    expect(await a.groups(), isEmpty);
    expect(await b.groups(), isEmpty);
  });

  test('an open conflict is never retired', () async {
    final (a, _) = await conflicted();

    await a.conflictService
        .purgeResolved(fileDatabase: a.database, now: DateTime.now().add(const Duration(days: 400)))
        .okOrFail;

    expect(await a.groups(), hasLength(1));
  });
}
