// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_frontier_merge.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_revision_graph.dart';

/// Build the history node [id] written over [parent] and the leaves [merged], by [device].
OcptRevisionNode _node(
  String id, {
  String? parent,
  List<String> merged = const [],
  int version = 1,
  String device = 'd',
  bool isEmpty = false,
}) => OcptRevisionNode(
  id: id,
  parentId: parent,
  mergedParentIds: merged,
  authorVersion: version,
  authorDeviceId: device,
  isEmpty: isEmpty,
);

/// Run the tests of the merge of the leaves of a screenplay's history.
void main() {
  const base = 'a\nb\nc\nd\ne\nf\ng\nh';

  /// Merge [frontier] over a history of [nodes] whose texts are [texts].
  OcptFrontierMerge? merge(
    List<OcptRevisionNode> nodes,
    Map<String, String> texts,
    List<String> frontier,
  ) => ocptMergeFrontier(
    graph: OcptRevisionGraph(nodes),
    frontier: frontier,
    textOf: (id) => texts[id],
  );

  final nodes = [
    _node('r'),
    _node('x', parent: 'r', version: 2, device: 'dx'),
    _node('y', parent: 'r', version: 3, device: 'dy'),
    _node('z', parent: 'r', version: 4, device: 'dz'),
  ];

  test('a single leaf is its own text, with nothing set aside', () {
    final result = merge(nodes, {'x': 'one'}, ['x'])!;

    expect(result.text, 'one');
    expect(result.conflicts, isEmpty);
  });

  test('two leaves that changed different passages merge cleanly, whatever order they come in', () {
    final texts = {'r': base, 'x': base.replaceFirst('b', 'B'), 'y': base.replaceFirst('g', 'G')};

    final one = merge(nodes, texts, ['x', 'y'])!;
    final other = merge(nodes, texts, ['y', 'x'])!;

    expect(one.text, 'a\nB\nc\nd\ne\nf\nG\nh');
    expect(other.text, one.text);
    expect(one.conflicts, isEmpty);
  });

  test('a passage both changed keeps the later author and sets the other aside', () {
    final texts = {
      'r': base,
      'x': base.replaceFirst('b', 'from x'),
      'y': base.replaceFirst('b', 'from y'),
    };

    final result = merge(nodes, texts, ['x', 'y'])!;

    expect(result.text, 'a\nfrom y\nc\nd\ne\nf\ng\nh');
    expect(result.conflicts, hasLength(1));
    final conflict = result.conflicts.single;
    expect(conflict.winnerText, 'from y');
    expect(conflict.loserText, 'from x');
    expect(conflict.baseText, 'b');
    expect(conflict.winner.id, 'y');
    expect(conflict.loser.id, 'x');
    expect(conflict.contextBefore, 'a');
  });

  test('the conflicts do not depend on the order the leaves are listed in', () {
    final texts = {
      'r': base,
      'x': base.replaceFirst('b', 'from x'),
      'y': base.replaceFirst('b', 'from y'),
      'z': base.replaceFirst('b', 'from z').replaceFirst('g', 'G'),
    };

    final one = merge(nodes, texts, ['x', 'y', 'z'])!;
    final other = merge(nodes, texts, ['z', 'x', 'y'])!;

    expect(other.text, one.text);
    expect(other.conflicts.map((conflict) => conflict.id), one.conflicts.map((c) => c.id));
    expect(one.text, 'a\nfrom z\nc\nd\ne\nf\nG\nh');
    expect(one.conflicts, hasLength(2));
  });

  test('histories with no common ancestor keep the later whole text', () {
    final roots = [_node('p', version: 2, device: 'dp'), _node('q', version: 5, device: 'dq')];

    final result = merge(roots, {'p': 'text p', 'q': 'text q'}, ['p', 'q'])!;

    expect(result.text, 'text q');
    expect(result.conflicts.single.isFullText, isTrue);
    expect(result.conflicts.single.loserText, 'text p');
  });

  test('a whole text that is blank is no conflict', () {
    final roots = [_node('p', version: 5, device: 'dp'), _node('q', version: 2, device: 'dq')];

    final result = merge(roots, {'p': 'text p', 'q': '  '}, ['p', 'q'])!;

    expect(result.text, 'text p');
    expect(result.conflicts, isEmpty);
  });

  test('two edits made over the same two leaves are merged against the merge of those leaves', () {
    final history = [
      _node('r'),
      _node('x', parent: 'r', version: 2),
      _node('y', parent: 'r', version: 3),
      _node('p', parent: 'x', merged: ['y'], version: 4, device: 'dp'),
      _node('q', parent: 'x', merged: ['y'], version: 5, device: 'dq'),
    ];
    // `x` changed line b, `y` line g: the text both edits were written over has both changes.
    final merged = 'a\nB\nc\nd\ne\nf\nG\nh';
    final texts = {
      'r': base,
      'x': base.replaceFirst('b', 'B'),
      'y': base.replaceFirst('g', 'G'),
      'p': merged.replaceFirst('d', 'd by p'),
      'q': merged.replaceFirst('f', 'f by q'),
    };

    final result = merge(history, texts, ['p', 'q'])!;

    expect(result.text, 'a\nB\nc\nd by p\ne\nf by q\nG\nh');
    expect(result.conflicts, isEmpty);
  });

  test('a common ancestor that cannot be rebuilt makes the merge wait, not set a text aside', () {
    final texts = {'x': base.replaceFirst('b', 'from x'), 'y': base.replaceFirst('b', 'from y')};

    expect(merge(nodes, texts, ['x', 'y']), isNull);
  });

  test('a text that is not available is answered as null', () {
    expect(merge(nodes, {'r': base, 'x': base}, ['x', 'y']), isNull);
    expect(merge(nodes, {}, []), isNull);
  });

  group('an empty revision is no authorship', () {
    final history = [
      _node('r'),
      _node('a', parent: 'r', version: 2, device: 'da'),
      // A decision sealed over `a` with a higher version, which changed nothing.
      _node('k', parent: 'a', version: 9, device: 'dk', isEmpty: true),
      _node('e', parent: 'r', version: 5, device: 'de'),
    ];
    final texts = {
      'r': base,
      'a': base.replaceFirst('b', 'b by a').replaceFirst('f', 'f by a'),
      'k': base.replaceFirst('b', 'b by a').replaceFirst('f', 'f by a'),
      'e': base.replaceFirst('f', 'f by e'),
    };

    test('a passage it did not touch is not flipped by its version', () {
      for (final frontier in [
        ['k', 'e'],
        ['e', 'k'],
      ]) {
        final result = merge(history, texts, frontier)!;

        expect(result.text, 'a\nb by a\nc\nd\ne\nf by e\ng\nh');
        final conflict = result.conflicts.single;
        expect(conflict.winner.id, 'e');
        expect(conflict.loser.id, 'a');
        expect(conflict.loser.authorDeviceId, 'da');
        expect(conflict.loserText, 'f by a');
      }
    });

    test('an empty revision over several leaves is the latest of theirs', () {
      final merged = [
        _node('r'),
        _node('x', parent: 'r', version: 2, device: 'dx'),
        _node('y', parent: 'r', version: 4, device: 'dy'),
        _node('k', parent: 'x', merged: ['y'], version: 9, device: 'dk', isEmpty: true),
        _node('e', parent: 'r', version: 6, device: 'de'),
      ];
      final both = {
        'r': base,
        'x': base.replaceFirst('b', 'b by x'),
        'y': base.replaceFirst('f', 'f by y'),
        'k': 'a\nb by x\nc\nd\ne\nf by y\ng\nh',
        'e': base.replaceFirst('b', 'b by e'),
      };

      final result = merge(merged, both, ['k', 'e'])!;

      // `e` (6) is later than `y` (4), the latest of what `k` was written over, though `k` (9) is
      // later than all of them.
      expect(result.text, contains('b by e'));
      expect(result.conflicts.single.loser.id, 'y');
    });
  });
}
