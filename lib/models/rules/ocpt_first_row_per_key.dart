// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Keep one row per [key] of [rows]: the one with the lowest [id], at its own place in [rows].
///
/// A link row (one per pair, one per parent) is created under a deterministic id now, but a project
/// that two replicas of an older build edited apart may still hold two live rows for one pair. A
/// read that lists or counts the links goes through this, so that the pair is listed and counted
/// once, and the same row answers for it on every replica. Nothing is written to settle the
/// twins.
List<T> ocptFirstRowPerKey<T>(
  Iterable<T> rows, {
  required String Function(T row) key,
  required String Function(T row) id,
}) {
  final lowestIdByKey = <String, String>{};
  for (final row in rows) {
    final rowKey = key(row);
    final rowId = id(row);
    final known = lowestIdByKey[rowKey];
    if (known == null || rowId.compareTo(known) < 0) {
      lowestIdByKey[rowKey] = rowId;
    }
  }

  return [
    for (final row in rows)
      if (lowestIdByKey[key(row)] == id(row)) row,
  ];
}
