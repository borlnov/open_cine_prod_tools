// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';

/// Where the production's timeline is scrolled to: the day at its left edge, which stays the same
/// when the axis grows or the width of a day changes, and how far down its rows.
class OcptProductionTimelinePlace extends Equatable {
  /// The day at the left edge.
  final DateTime day;

  /// The part of [day] already gone past the left edge, from 0 up to 1.
  final double dayFraction;

  /// How far the rows are scrolled, in logical pixels.
  final double rowsOffset;

  /// Class constructor
  const OcptProductionTimelinePlace({
    required this.day,
    required this.dayFraction,
    this.rowsOffset = 0,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [day, dayFraction, rowsOffset];
}
