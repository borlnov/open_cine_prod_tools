// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The part of a screenplay revision the history graph needs: its place in the graph and who wrote
/// it.
class OcptRevisionNode {
  /// The id of the revision.
  final String id;

  /// The revision it was written from, or null for a root.
  final String? parentId;

  /// The second revision a merge combined, or null outside a merge.
  final String? mergedParentId;

  /// The Lamport version its author stamped it with.
  final int authorVersion;

  /// The device that wrote it.
  final String authorDeviceId;

  /// Class constructor
  const OcptRevisionNode({
    required this.id,
    required this.parentId,
    required this.mergedParentId,
    required this.authorVersion,
    required this.authorDeviceId,
  });
}

/// Compare the authorship of the revisions [a] and [b]: positive when [a] was written after [b],
/// by `(authorVersion, authorDeviceId)`, then by id so the answer is total.
///
/// This is the one rule that decides which side of a merge keeps an overlapping passage and which
/// common ancestor is the most recent: it reads nothing but the two revisions, so every replica
/// answers the same, whichever of the two it wrote itself.
int ocptCompareRevisionAuthorship(OcptRevisionNode a, OcptRevisionNode b) {
  final byVersion = a.authorVersion.compareTo(b.authorVersion);
  if (byVersion != 0) {
    return byVersion;
  }

  final byDevice = a.authorDeviceId.compareTo(b.authorDeviceId);

  return byDevice != 0 ? byDevice : a.id.compareTo(b.id);
}

/// The history of one screenplay's revisions: a graph whose edges go from a revision to its parent
/// and, for a merge, to the revision it merged.
///
/// A pure value over [nodes]. A revision whose ancestry is not all here yet (a parent that has not
/// arrived) is **incomplete**: it takes no part in [leaves] nor in a common ancestor, and joins
/// them once what it waits for is here.
class OcptRevisionGraph {
  /// Every revision, by id.
  final Map<String, OcptRevisionNode> nodes;

  /// The ids of the revisions whose whole ancestry is in [nodes].
  final Set<String> _complete;

  /// Build the graph of [nodes].
  factory OcptRevisionGraph(Iterable<OcptRevisionNode> nodes) {
    final byId = {for (final node in nodes) node.id: node};

    return OcptRevisionGraph._(byId, _completeIds(byId));
  }

  /// Class constructor
  OcptRevisionGraph._(this.nodes, this._complete);

  /// Tell whether the revision [id] is here with its whole ancestry.
  bool isComplete(String id) => _complete.contains(id);

  /// Get the ids of the complete revisions no complete revision descends from, sorted.
  List<String> leaves() {
    final parents = <String>{};
    for (final id in _complete) {
      final node = nodes[id]!;
      if (node.parentId != null) {
        parents.add(node.parentId!);
      }
      if (node.mergedParentId != null) {
        parents.add(node.mergedParentId!);
      }
    }

    return _complete.where((id) => !parents.contains(id)).toList()..sort();
  }

  /// Get [id] and every revision it descends from, through both parents of a merge; empty when
  /// [id] is unknown.
  Set<String> ancestorsOf(String id) {
    final seen = <String>{};
    final stack = [id];
    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      final node = nodes[current];
      if (node == null || !seen.add(current)) {
        continue;
      }

      if (node.parentId != null) {
        stack.add(node.parentId!);
      }
      if (node.mergedParentId != null) {
        stack.add(node.mergedParentId!);
      }
    }

    return seen;
  }

  /// Tell whether [ancestorId] is [id] or one of its ancestors.
  bool isAncestor({required String ancestorId, required String id}) =>
      ancestorsOf(id).contains(ancestorId);

  /// Get the best common ancestor of [a] and [b], or null when they share none: among the common
  /// ancestors, the ones no other common ancestor descends from, and when several remain the most
  /// recent by [ocptCompareRevisionAuthorship].
  String? bestCommonAncestor(String a, String b) {
    final common = ancestorsOf(a).intersection(ancestorsOf(b));
    if (common.isEmpty) {
      return null;
    }

    final dominated = <String>{};
    for (final id in common) {
      dominated.addAll(ancestorsOf(id)..remove(id));
    }

    final candidates = common.difference(dominated).toList()
      ..sort((x, y) => ocptCompareRevisionAuthorship(nodes[y]!, nodes[x]!));

    return candidates.first;
  }

  /// Get the chain of first parents from [id] up to its root, [id] first, or null when the chain
  /// is broken (a parent is not here) or [id] is unknown.
  List<String>? firstParentChain(String id) {
    final chain = <String>[];
    String? current = id;
    while (current != null) {
      final node = nodes[current];
      if (node == null) {
        return null;
      }

      chain.add(current);
      current = node.parentId;
    }

    return chain;
  }

  /// Find which revisions of [nodes] have their whole ancestry in [nodes]: a revision is complete
  /// once all its parents are, a root being complete from the start, so a missing parent (or a
  /// cycle) leaves everything below it out.
  static Set<String> _completeIds(Map<String, OcptRevisionNode> nodes) {
    final children = <String, List<String>>{};
    final waitingFor = <String, int>{};
    final ready = <String>[];
    for (final node in nodes.values) {
      final parents = [
        if (node.parentId != null) node.parentId!,
        if (node.mergedParentId != null) node.mergedParentId!,
      ];
      waitingFor[node.id] = parents.length;
      if (parents.isEmpty) {
        ready.add(node.id);
      }
      for (final parent in parents) {
        children.putIfAbsent(parent, () => []).add(node.id);
      }
    }

    final complete = <String>{};
    while (ready.isNotEmpty) {
      final id = ready.removeLast();
      complete.add(id);
      for (final child in children[id] ?? const <String>[]) {
        final remaining = waitingFor[child]! - 1;
        waitingFor[child] = remaining;
        if (remaining == 0) {
          ready.add(child);
        }
      }
    }

    return complete;
  }
}
