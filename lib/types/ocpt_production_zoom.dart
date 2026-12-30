// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The width of a day in the weeks, in logical pixels: the width the timeline opens at.
const double ocptProductionWeeksDayWidth = 22;

/// The widths of a day the header of the production's timeline offers by name. A pinch, the wheel
/// and the zoom buttons set any width in between.
enum OcptProductionZoom {
  /// Wide enough to read a week day by day.
  weeks(dayWidth: ocptProductionWeeksDayWidth),

  /// Narrow enough to see several months at once.
  months(dayWidth: 7);

  /// The width of one day, in logical pixels.
  final double dayWidth;

  /// Class constructor
  const OcptProductionZoom({required this.dayWidth});
}
