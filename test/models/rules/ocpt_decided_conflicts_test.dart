// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_decided_conflicts.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_frontier_merge.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_revision_graph.dart';

/// Build the history node [id] written over [parent] and the leaves [merged], by [device].
OcptRevisionNode _node(
  String id, {
  String? parent,
  List<String> merged = const [],
  int version = 1,
  String device = 'd',
}) => OcptRevisionNode(
  id: id,
  parentId: parent,
  mergedParentIds: merged,
  authorVersion: version,
  authorDeviceId: device,
);

/// Merge [frontier] and keep the conflicts [decisions] do not explain, as the merge service does.
({String text, List<OcptFrontierConflict> recorded}) _merge(
  List<OcptRevisionNode> nodes,
  Map<String, String> texts,
  List<String> frontier,
  List<OcptSealedDecision> decisions,
) {
  final merge = ocptMergeFrontier(
    graph: OcptRevisionGraph(nodes),
    frontier: frontier,
    textOf: (id) => texts[id],
  )!;
  final decided = OcptDecidedConflicts(decisions);

  return (
    text: merge.text,
    recorded: [
      for (final conflict in merge.conflicts)
        if (!decided.isAbout(conflict)) conflict,
    ],
  );
}

/// Run the tests of the rule telling a conflict about decisions from a conflict about a text.
void main() {
  const base = 'a\nb1\nb2\nb3\nc\nd';
  const unrelated = 'a\nb1\nb2\nb3\nc\nD';

  /// The two deciders' revisions over a conflict whose passage is the three lines b1..b3, with the
  /// ids [ids] for `ka`, `kb`, `u`; the texts that follow are the two outcomes and an unrelated
  /// edit.
  ({List<OcptRevisionNode> nodes, Map<String, String> texts, List<OcptSealedDecision> decisions})
  scenario(Map<String, String> ids, {required String outcomeA, required String outcomeB}) {
    final textA = 'a\n$outcomeA\nc\nd';
    final textB = 'a\n$outcomeB\nc\nd';
    final nodes = [
      _node('r'),
      _node('x', parent: 'r', version: 2, device: 'dx'),
      _node('y', parent: 'r', version: 3, device: 'dy'),
      _node(ids['ka']!, parent: 'x', merged: ['y'], version: 5, device: 'dA'),
      _node(ids['kb']!, parent: 'x', merged: ['y'], version: 6, device: 'dB'),
      _node(ids['u']!, parent: 'r', version: 4, device: 'dU'),
    ];
    final texts = {
      'r': base,
      'x': 'a\nx1\nx2\nx3\nc\nd',
      'y': 'a\ny1\ny2\ny3\nc\nd',
      ids['ka']!: textA,
      ids['kb']!: textB,
      ids['u']!: unrelated,
    };

    return (
      nodes: nodes,
      texts: texts,
      decisions: [
        (conflictId: 'C', revisionId: ids['ka']!, outcomeText: outcomeA),
        (conflictId: 'C', revisionId: ids['kb']!, outcomeText: outcomeB),
      ],
    );
  }

  test('a hunk covering a line of two multi-line outcomes is about their decisions', () {
    final s = scenario(
      {'ka': 'ka', 'kb': 'kb', 'u': 'u'},
      outcomeA: 'A1\nb2\nb3',
      outcomeB: 'B1\nb2\nb3',
    );

    final result = _merge(s.nodes, s.texts, ['ka', 'kb'], s.decisions);

    expect(result.recorded, isEmpty);
    expect(result.text, 'a\nB1\nb2\nb3\nc\nd');
  });

  test('a third unrelated leaf changes nothing, whatever order the ids sort in', () {
    const roles = ['ka', 'kb', 'u'];
    final orders = [
      ['a', 'b', 'c'],
      ['a', 'c', 'b'],
      ['b', 'a', 'c'],
      ['b', 'c', 'a'],
      ['c', 'a', 'b'],
      ['c', 'b', 'a'],
    ];
    for (final order in orders) {
      final ids = {for (var i = 0; i < 3; i++) roles[i]: order[i]};
      final s = scenario(ids, outcomeA: 'A1\nb2\nb3', outcomeB: 'B1\nb2\nb3');

      final result = _merge(s.nodes, s.texts, order, s.decisions);

      expect(result.recorded, isEmpty, reason: '$order');
      expect(result.text, 'a\nB1\nb2\nb3\nc\nD', reason: '$order');
    }
  });

  test('a decision only one side carries hides nothing', () {
    final s = scenario(
      {'ka': 'ka', 'kb': 'kb', 'u': 'u'},
      outcomeA: 'A1\nb2\nb3',
      outcomeB: 'B1\nb2\nb3',
    );

    final result = _merge(s.nodes, s.texts, ['ka', 'kb'], [s.decisions.first]);

    expect(result.recorded, hasLength(1));
  });

  test('two decisions about two different conflicts hide nothing', () {
    final s = scenario(
      {'ka': 'ka', 'kb': 'kb', 'u': 'u'},
      outcomeA: 'A1\nb2\nb3',
      outcomeB: 'B1\nb2\nb3',
    );
    final other = [
      s.decisions.first,
      (conflictId: 'D', revisionId: 'kb', outcomeText: 'B1\nb2\nb3'),
    ];

    expect(_merge(s.nodes, s.texts, ['ka', 'kb'], other).recorded, hasLength(1));
  });

  test('old decisions both sides know do not swallow a new conflict equal to their outcomes', () {
    // Three decisions were taken before the fork, `kc` the last: `x2` and `y2` then edit the line
    // into the outcomes of the two earlier ones, which is a real conflict between two edits.
    final nodes = [
      _node('r'),
      _node('ka', parent: 'r', version: 2, device: 'dA'),
      _node('kb', parent: 'ka', version: 3, device: 'dB'),
      _node('kc', parent: 'kb', version: 4, device: 'dC'),
      _node('x2', parent: 'kc', version: 5, device: 'dx'),
      _node('y2', parent: 'kc', version: 6, device: 'dy'),
    ];
    final texts = {
      'r': base,
      'ka': 'a\nA1\nb2\nb3\nc\nd',
      'kb': 'a\nB1\nb2\nb3\nc\nd',
      'kc': 'a\nC1\nb2\nb3\nc\nd',
      'x2': 'a\nA1\nb2\nb3\nc\nd',
      'y2': 'a\nB1\nb2\nb3\nc\nd',
    };
    final decisions = [
      (conflictId: 'C', revisionId: 'ka', outcomeText: 'A1\nb2\nb3'),
      (conflictId: 'C', revisionId: 'kb', outcomeText: 'B1\nb2\nb3'),
      (conflictId: 'C', revisionId: 'kc', outcomeText: 'C1\nb2\nb3'),
    ];

    final result = _merge(nodes, texts, ['x2', 'y2'], decisions);

    expect(result.recorded, hasLength(1));
    expect(result.recorded.single.winnerText, 'B1');
  });

  test('an empty hunk is a run only of an outcome with a blank line or of a deleted passage', () {
    const decided = OcptDecidedConflicts([
      (conflictId: 'C', revisionId: 'w', outcomeText: 'kept'),
      (conflictId: 'C', revisionId: 'l', outcomeText: 'other'),
    ]);
    OcptFrontierConflict conflict(String base) => OcptFrontierConflict(
      id: 'k',
      isFullText: false,
      leafId: 'l',
      stepId: 's',
      startLine: 0,
      baseText: base,
      winnerText: '',
      loserText: '',
      contextBefore: '',
      contextAfter: '',
      winner: _node('w'),
      loser: _node('l'),
      winnerSide: const {'w'},
      loserSide: const {'l'},
    );

    expect(decided.isAbout(conflict('line deleted')), isTrue);
    expect(decided.isAbout(conflict('')), isFalse);
  });
}
