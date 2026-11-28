// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_revision_graph.dart';

OcptRevisionNode _node(
  String id, {
  String? parent,
  String? merged,
  int version = 1,
  String device = 'd',
}) => OcptRevisionNode(
  id: id,
  parentId: parent,
  mergedParentId: merged,
  authorVersion: version,
  authorDeviceId: device,
);

void main() {
  group('the common ancestor', () {
    test('of two branches is where they forked', () {
      final graph = OcptRevisionGraph([
        _node('r'),
        _node('a1', parent: 'r'),
        _node('a2', parent: 'a1'),
        _node('b1', parent: 'a1'),
      ]);

      expect(graph.bestCommonAncestor('a2', 'b1'), 'a1');
      expect(graph.bestCommonAncestor('b1', 'a2'), 'a1');
    });

    test('of a revision and its descendant is the revision', () {
      final graph = OcptRevisionGraph([_node('r'), _node('a', parent: 'r')]);

      expect(graph.bestCommonAncestor('r', 'a'), 'r');
    });

    test('goes through the second parent of a merge', () {
      final graph = OcptRevisionGraph([
        _node('r'),
        _node('a', parent: 'r'),
        _node('b', parent: 'r'),
        _node('m', parent: 'a', merged: 'b'),
        _node('c', parent: 'b'),
      ]);

      // `b` is the freshest ancestor shared by the merge and `c`, not `r`.
      expect(graph.bestCommonAncestor('m', 'c'), 'b');
    });

    test('of crossed histories is the most recent of the maximal ones', () {
      final graph = OcptRevisionGraph([
        _node('r'),
        _node('x', parent: 'r', version: 5),
        _node('y', parent: 'r', version: 9),
        _node('m1', parent: 'x', merged: 'y', version: 10),
        _node('m2', parent: 'y', merged: 'x', version: 11),
        _node('p', parent: 'm1'),
        _node('q', parent: 'm2'),
      ]);

      // `x` and `y` are both maximal common ancestors of `p` and `q`: the later one is taken,
      // whichever side asks.
      expect(graph.bestCommonAncestor('p', 'q'), 'y');
      expect(graph.bestCommonAncestor('q', 'p'), 'y');
    });

    test('is null for two roots', () {
      final graph = OcptRevisionGraph([_node('r1'), _node('r2')]);

      expect(graph.bestCommonAncestor('r1', 'r2'), isNull);
    });
  });

  group('the leaves', () {
    test('are the revisions nothing descends from', () {
      final graph = OcptRevisionGraph([
        _node('r'),
        _node('a', parent: 'r'),
        _node('b', parent: 'r'),
        _node('m', parent: 'a', merged: 'b'),
        _node('c', parent: 'b'),
      ]);

      expect(graph.leaves(), ['c', 'm']);
    });

    test('leave out a revision whose parent has not arrived, and what hangs from it', () {
      final graph = OcptRevisionGraph([
        _node('r'),
        _node('b', parent: 'missing'),
        _node('c', parent: 'b'),
      ]);

      expect(graph.leaves(), ['r']);
      expect(graph.isComplete('c'), isFalse);
    });

    test('are not hidden by a revision still waiting for its other parent', () {
      final graph = OcptRevisionGraph([
        _node('r'),
        _node('a', parent: 'r'),
        _node('m', parent: 'a', merged: 'missing'),
      ]);

      expect(graph.leaves(), ['a']);
    });
  });

  test('a chain of first parents ends at the root, or is broken', () {
    final graph = OcptRevisionGraph([
      _node('r'),
      _node('a', parent: 'r'),
      _node('m', parent: 'a', merged: 'r'),
      _node('lost', parent: 'gone'),
    ]);

    expect(graph.firstParentChain('m'), ['m', 'a', 'r']);
    expect(graph.firstParentChain('lost'), isNull);
    expect(graph.firstParentChain('unknown'), isNull);
  });

  test('the authorship order is total and reads the version, then the device, then the id', () {
    final low = _node('a', device: 'z');
    final high = _node('b', version: 2, device: 'a');
    final sameVersionOtherDevice = _node('c', version: 2, device: 'b');

    expect(ocptCompareRevisionAuthorship(high, low), isPositive);
    expect(ocptCompareRevisionAuthorship(sameVersionOtherDevice, high), isPositive);
    expect(ocptCompareRevisionAuthorship(_node('b2', version: 2, device: 'a'), high), isPositive);
    expect(ocptCompareRevisionAuthorship(high, high), isZero);
  });
}
