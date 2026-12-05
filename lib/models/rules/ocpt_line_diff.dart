// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

/// The largest table, in cells, the longest-common-subsequence step of [ocptMatchingLineBlocks]
/// may allocate (one `Uint32List` cell is 4 bytes): past it, the lines between the common prefix
/// and the common suffix are reported as wholly changed rather than aligned.
const ocptLineDiffMaxTableCells = 16000000;

/// One run of consecutive lines [ocptMatchingLineBlocks] found identical, in order, between two
/// texts.
class OcptLineMatch {
  /// The index of the first line of the run in the base text.
  final int baseStart;

  /// The index of the first line of the run in the other text.
  final int otherStart;

  /// The number of lines in the run.
  final int length;

  /// Class constructor
  const OcptLineMatch({required this.baseStart, required this.otherStart, required this.length});
}

/// Get the matching blocks — maximal runs of consecutive lines common to [base] and [other], in
/// document order on both sides.
///
/// The common prefix and the common suffix of the two line lists are matched first, at no cost, so
/// the longest-common-subsequence table only covers the zone between them: an edit in the middle
/// of a long screenplay costs the size of that edit, not the size of the screenplay. The table
/// itself is the standard bottom-up dynamic-programming one, `dp[i][j]` holding the length of the
/// LCS of `base[i:]` and `other[j:]`, walked forward from `(0, 0)` to rebuild the blocks in order.
/// A zone whose table would pass [ocptLineDiffMaxTableCells] is left unmatched.
List<OcptLineMatch> ocptMatchingLineBlocks(List<String> base, List<String> other) {
  var prefix = 0;
  while (prefix < base.length && prefix < other.length && base[prefix] == other[prefix]) {
    prefix++;
  }

  var suffix = 0;
  while (suffix < base.length - prefix &&
      suffix < other.length - prefix &&
      base[base.length - 1 - suffix] == other[other.length - 1 - suffix]) {
    suffix++;
  }

  final blocks = <OcptLineMatch>[];
  if (prefix > 0) {
    blocks.add(OcptLineMatch(baseStart: 0, otherStart: 0, length: prefix));
  }

  blocks.addAll(
    _middleBlocks(
      base.sublist(prefix, base.length - suffix),
      other.sublist(prefix, other.length - suffix),
      offset: prefix,
    ),
  );

  if (suffix > 0) {
    blocks.add(
      OcptLineMatch(
        baseStart: base.length - suffix,
        otherStart: other.length - suffix,
        length: suffix,
      ),
    );
  }

  return blocks;
}

/// Get the matching blocks of [base] and [other], two zones whose first and last lines differ,
/// shifted by [offset] lines on both sides.
List<OcptLineMatch> _middleBlocks(List<String> base, List<String> other, {required int offset}) {
  final n = base.length;
  final m = other.length;
  if (n == 0 || m == 0 || (n + 1) * (m + 1) > ocptLineDiffMaxTableCells) {
    return const [];
  }

  final dp = List.generate(n + 1, (_) => Uint32List(m + 1));
  for (var i = n - 1; i >= 0; i--) {
    final rowBelow = dp[i + 1];
    final row = dp[i];
    for (var j = m - 1; j >= 0; j--) {
      row[j] = base[i] == other[j]
          ? rowBelow[j + 1] + 1
          : (rowBelow[j] >= row[j + 1] ? rowBelow[j] : row[j + 1]);
    }
  }

  final blocks = <OcptLineMatch>[];
  var i = 0;
  var j = 0;
  while (i < n && j < m) {
    if (base[i] == other[j]) {
      final blockBaseStart = i;
      final blockOtherStart = j;
      while (i < n && j < m && base[i] == other[j]) {
        i++;
        j++;
      }
      blocks.add(
        OcptLineMatch(
          baseStart: offset + blockBaseStart,
          otherStart: offset + blockOtherStart,
          length: i - blockBaseStart,
        ),
      );
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }

  return blocks;
}

/// Tell whether [a] and [b] hold the same lines in the same order — `List<String>`'s own `==` is
/// identity, not content equality.
bool ocptLinesEqual(List<String> a, List<String> b) {
  if (identical(a, b)) {
    return true;
  }
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}
