// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';

/// Which versions of one device's writes a replica has applied, as a union of ranges.
///
/// A range `(lo, hi]` holds every version above `lo` up to `hi`. A device's changeset covers the
/// range from the version its previous push to that relay stopped at to the highest version it
/// carries, so a replica that applied it knows every write of the device in that range, and
/// nothing outside the ranges it applied: a changeset waiting parked, or on another relay, leaves
/// a hole. A single "highest version seen" could not say so, and would claim knowledge of writes
/// never applied.
///
/// Immutable: [add] answers a new coverage.
class OcptVersionCoverage extends Equatable {
  /// The coverage of nothing.
  static const empty = OcptVersionCoverage._([]);

  /// The disjoint ranges, ascending and never touching: each is `(lo, hi]`.
  final List<(int lo, int hi)> _ranges;

  /// Get the version up to which every write is known (0 when none is).
  int get prefix => _ranges.isNotEmpty && _ranges.first.$1 == 0 ? _ranges.first.$2 : 0;

  /// Get the ranges beyond [prefix], each `(lo, hi]`.
  List<(int lo, int hi)> get extraRanges =>
      _ranges.isNotEmpty && _ranges.first.$1 == 0 ? _ranges.skip(1).toList() : [..._ranges];

  /// Tell whether nothing is known.
  bool get isEmpty => _ranges.isEmpty;

  /// Get the highest version known, 0 when none is.
  int get highest => _ranges.isEmpty ? 0 : _ranges.last.$2;

  /// Get the ranges beyond [prefix] as the `lo:hi,lo:hi` text a `sync_device_knowledge` row holds.
  String get encodedRanges => extraRanges.map((range) => '${range.$1}:${range.$2}').join(',');

  /// Class constructor
  const OcptVersionCoverage._(this._ranges);

  /// Build a coverage of the versions up to [prefix], then of [ranges] (each `(lo, hi]`).
  factory OcptVersionCoverage.of({int prefix = 0, Iterable<(int lo, int hi)> ranges = const []}) {
    var coverage = empty;
    if (prefix > 0) {
      coverage = coverage.add(from: 0, to: prefix);
    }
    for (final (lo, hi) in ranges) {
      coverage = coverage.add(from: lo, to: hi);
    }

    return coverage;
  }

  /// Parse the `lo:hi,lo:hi` text [encodedRanges] writes, beyond [prefix]. A part that is not
  /// a range is ignored.
  factory OcptVersionCoverage.parse({required int prefix, required String ranges}) {
    final parsed = <(int, int)>[];
    for (final part in ranges.split(',')) {
      final bounds = part.split(':');
      final lo = bounds.length == 2 ? int.tryParse(bounds[0]) : null;
      final hi = bounds.length == 2 ? int.tryParse(bounds[1]) : null;
      if (lo != null && hi != null) {
        parsed.add((lo, hi));
      }
    }

    return OcptVersionCoverage.of(prefix: prefix, ranges: parsed);
  }

  /// Parse the JSON a changeset carries: a list of `[lo, hi]` pairs.
  factory OcptVersionCoverage.fromJson(List<dynamic> json) => OcptVersionCoverage.of(
    ranges: [
      for (final pair in json)
        if (pair is List && pair.length == 2 && pair[0] is int && pair[1] is int)
          (pair[0] as int, pair[1] as int),
    ],
  );

  /// Tell whether the write of [version] is known.
  bool contains(int version) {
    for (final (lo, hi) in _ranges) {
      if (version > lo && version <= hi) {
        return true;
      }
      if (version <= lo) {
        return false;
      }
    }

    return false;
  }

  /// Get this coverage together with the versions above [from] up to [to]. A range that is empty
  /// (`to <= from`) adds nothing.
  OcptVersionCoverage add({required int from, required int to}) {
    if (to <= from) {
      return this;
    }

    var lo = from;
    var hi = to;
    final merged = <(int, int)>[];
    var inserted = false;
    for (final range in _ranges) {
      if (range.$2 < lo) {
        merged.add(range);
      } else if (range.$1 > hi) {
        if (!inserted) {
          merged.add((lo, hi));
          inserted = true;
        }
        merged.add(range);
      } else {
        // Overlapping or touching ranges are one.
        lo = range.$1 < lo ? range.$1 : lo;
        hi = range.$2 > hi ? range.$2 : hi;
      }
    }
    if (!inserted) {
      merged.add((lo, hi));
    }

    return OcptVersionCoverage._(merged);
  }

  /// Get the JSON a changeset carries: every range as a `[lo, hi]` pair.
  List<List<int>> toJson() => [
    for (final (lo, hi) in _ranges) [lo, hi],
  ];

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [_ranges];
}
