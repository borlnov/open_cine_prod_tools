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

  /// The other revisions this one was written over, when its author held several leaves of the
  /// history at once: empty for a revision with one parent or none.
  final List<String> mergedParentIds;

  /// The Lamport version its author stamped it with.
  final int authorVersion;

  /// The device that wrote it.
  final String authorDeviceId;

  /// Tell whether the revision changed nothing of the text it was written over (a decision that
  /// left the passage alone): it is no authorship, since it holds none of the edits it carries a
  /// version for. A root is never empty.
  final bool isEmpty;

  /// Class constructor
  const OcptRevisionNode({
    required this.id,
    required this.parentId,
    required this.mergedParentIds,
    required this.authorVersion,
    required this.authorDeviceId,
    this.isEmpty = false,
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
/// and to the other revisions its author held at once ([OcptRevisionNode.mergedParentIds]).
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
      parents.addAll(parentsOf(nodes[id]!));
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

      stack.addAll(parentsOf(node));
    }

    return seen;
  }

  /// Tell whether [ancestorId] is [id] or one of its ancestors.
  bool isAncestor({required String ancestorId, required String id}) =>
      ancestorsOf(id).contains(ancestorId);

  /// Get [ids] and every revision any of them descends from.
  Set<String> ancestorsOfAll(Iterable<String> ids) => {for (final id in ids) ...ancestorsOf(id)};

  /// Get the maximal common ancestors of the two sets of revisions [a] and [b]: the revisions both
  /// descend from (or are) that no other common ancestor descends from. Empty when they share none.
  ///
  /// A single revision when the histories fork once, which is the ordinary case; several when
  /// both were written over the same several leaves, whose merge is then the base.
  Set<String> maximalCommonAncestors(Iterable<String> a, Iterable<String> b) {
    final common = ancestorsOfAll(a).intersection(ancestorsOfAll(b));
    // The common ancestors are closed under "ancestor of": one is dominated exactly when it is a
    // parent of another one, so a single pass over their parents finds the maximal ones.
    final dominated = <String>{};
    for (final id in common) {
      dominated.addAll(parentsOf(nodes[id]!));
    }

    return common.difference(dominated);
  }

  /// Get the revision that stands as the author of [id]: [id] itself, unless it changed nothing
  /// ([OcptRevisionNode.isEmpty]), in which case the latest of the authors of the revisions it was
  /// written over, recursively; null when [id] is unknown. [cache] keeps the answers, by id.
  ///
  /// A decision that left the text alone (Keep) is stamped with a version above everything its
  /// replica had seen, which says nothing of who wrote the passages the merge compares: counting it
  /// would let a replica flip a passage it never touched.
  OcptRevisionNode? authorOf(String id, Map<String, OcptRevisionNode> cache) {
    final cached = cache[id];
    if (cached != null) {
      return cached;
    }

    final node = nodes[id];
    if (node == null) {
      return null;
    }

    var author = node;
    if (node.isEmpty) {
      OcptRevisionNode? latest;
      for (final parentId in parentsOf(node)) {
        final parent = authorOf(parentId, cache);
        if (parent != null &&
            (latest == null || ocptCompareRevisionAuthorship(parent, latest) > 0)) {
          latest = parent;
        }
      }
      author = latest ?? node;
    }

    return cache[id] = author;
  }

  /// Get the ids of the revisions [node] was written over, the first parent first.
  static List<String> parentsOf(OcptRevisionNode node) => [
    if (node.parentId != null) node.parentId!,
    ...node.mergedParentIds,
  ];

  /// Find which revisions of [nodes] have their whole ancestry in [nodes]: a revision is complete
  /// once all its parents are, a root being complete from the start, so a missing parent (or a
  /// cycle) leaves everything below it out.
  static Set<String> _completeIds(Map<String, OcptRevisionNode> nodes) {
    final children = <String, List<String>>{};
    final waitingFor = <String, int>{};
    final ready = <String>[];
    for (final node in nodes.values) {
      final parents = parentsOf(node);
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
