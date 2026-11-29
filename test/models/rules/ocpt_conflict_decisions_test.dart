// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_decisions.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';

/// Build the decision [id] with the outcome [digest], knowing [known].
OcptConflictDecision _decide(String id, String digest, Iterable<OcptConflictDecision> known) =>
    OcptConflictDecision(
      id: id,
      conflictId: 'c',
      choice: OcptConflictChoice.edit,
      outcomeText: digest,
      outcomeDigest: digest,
      discardedText: '',
      deviceId: 'd-$id',
      decidedAtMs: 0,
      revisionId: '',
      replacedIds: ocptReplacedIdsFor(known),
    );

/// Run the tests of what a set of decisions says of a conflict.
void main() {
  test('no decision is an open conflict', () {
    expect(ocptConflictVerdict(const []).phase, OcptConflictPhase.open);
  });

  test('decisions that agree resolve it, those that disagree reopen it', () {
    final a = _decide('a', 'x', const []);
    final b = _decide('b', 'x', const []);
    final c = _decide('c', 'y', const []);

    expect(ocptConflictVerdict([a, b]).phase, OcptConflictPhase.resolved);
    expect(ocptConflictVerdict([a, c]).phase, OcptConflictPhase.reopened);
    expect(ocptConflictVerdict([a, c]).candidates, hasLength(2));
  });

  test('a decision that knew the others replaces them', () {
    final a = _decide('a', 'x', const []);
    final c = _decide('c', 'y', const []);
    final e = _decide('e', 'z', [a, c]);

    final verdict = ocptConflictVerdict([a, c, e]);

    expect(verdict.phase, OcptConflictPhase.resolved);
    expect(verdict.standing.single, e);
  });

  test('the candidate found in the text comes first', () {
    final a = _decide('a', 'x', const []);
    final c = _decide('c', 'y', const []);

    expect(ocptConflictVerdict([a, c], isInText: (d) => d.outcomeText == 'y').candidates.first, c);
    expect(ocptConflictVerdict([a, c], isInText: (d) => d.outcomeText == 'x').candidates.first, a);
    expect(ocptConflictVerdict([a, c], isInText: (_) => false).located, isNull);
  });

  test('random causal histories give the same verdict in every delivery order', () {
    final random = Random(116);
    for (var round = 0; round < 200; round++) {
      final replicas = 3 + random.nextInt(2);
      final held = List.generate(replicas, (_) => <OcptConflictDecision>[]);
      final every = <OcptConflictDecision>[];
      for (var step = 0; step < 8; step++) {
        final who = random.nextInt(replicas);
        if (random.nextBool() && every.isNotEmpty) {
          // A sync: this replica receives what another holds.
          final from = random.nextInt(replicas);
          held[who].addAll(held[from].where((d) => !held[who].contains(d)));
        } else {
          final decision = _decide('d$round-$step', 'o${random.nextInt(3)}', held[who]);
          held[who].add(decision);
          every.add(decision);
        }
      }

      final expected = ocptConflictVerdict(every);
      for (var shuffle = 0; shuffle < 5; shuffle++) {
        final order = [...every]..shuffle(random);
        final verdict = ocptConflictVerdict(order);

        expect(verdict.phase, expected.phase);
        expect(verdict.standing.map((d) => d.id), expected.standing.map((d) => d.id));
      }
    }
  });
}
