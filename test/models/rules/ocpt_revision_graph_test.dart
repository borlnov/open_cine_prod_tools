// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_revision_graph.dart';

/// Build the history node [id] written over [parent] and the revisions [merged], by [device].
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

/// Run the tests of the revision graph.
void main() {
  group('the maximal common ancestors', () {
    test('of two branches is where they forked', () {
      final graph = OcptRevisionGraph([
        _node('r'),
        _node('a1', parent: 'r'),
        _node('a2', parent: 'a1'),
        _node('b1', parent: 'a1'),
      ]);

      expect(graph.maximalCommonAncestors(['a2'], ['b1']), {'a1'});
      expect(graph.maximalCommonAncestors(['b1'], ['a2']), {'a1'});
    });

    test('of a revision and its descendant is the revision', () {
      final graph = OcptRevisionGraph([_node('r'), _node('a', parent: 'r')]);

      expect(graph.maximalCommonAncestors(['r'], ['a']), {'r'});
    });

    test('go through every parent of a revision written over several leaves', () {
      final graph = OcptRevisionGraph([
        _node('r'),
        _node('a', parent: 'r'),
        _node('b', parent: 'r'),
        _node('m', parent: 'a', merged: ['b']),
        _node('c', parent: 'b'),
      ]);

      // `b` is the freshest ancestor shared by `m` and `c`, not `r`.
      expect(graph.maximalCommonAncestors(['m'], ['c']), {'b'});
    });

    test('are several when both sides were written over the same several leaves', () {
      final graph = OcptRevisionGraph([
        _node('r'),
        _node('x', parent: 'r'),
        _node('y', parent: 'r'),
        _node('p', parent: 'x', merged: ['y']),
        _node('q', parent: 'x', merged: ['y']),
      ]);

      expect(graph.maximalCommonAncestors(['p'], ['q']), {'x', 'y'});
    });

    test('of sets of revisions are the ones the whole sets descend from', () {
      final graph = OcptRevisionGraph([
        _node('r'),
        _node('a', parent: 'r'),
        _node('b', parent: 'r'),
        _node('c', parent: 'r'),
      ]);

      expect(graph.maximalCommonAncestors(['a', 'b'], ['c']), {'r'});
    });

    test('are none for two roots', () {
      final graph = OcptRevisionGraph([_node('r1'), _node('r2')]);

      expect(graph.maximalCommonAncestors(['r1'], ['r2']), isEmpty);
    });
  });

  group('the leaves', () {
    test('are the revisions nothing descends from', () {
      final graph = OcptRevisionGraph([
        _node('r'),
        _node('a', parent: 'r'),
        _node('b', parent: 'r'),
        _node('m', parent: 'a', merged: ['b']),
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
        _node('m', parent: 'a', merged: ['missing']),
      ]);

      expect(graph.leaves(), ['a']);
    });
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
