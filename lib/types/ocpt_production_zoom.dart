// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// How wide a day is on the production's timeline, one value per step of its zoom.
enum OcptProductionZoom {
  /// Wide enough to read a week day by day.
  weeks(dayWidth: 22),

  /// Narrow enough to see several months at once.
  months(dayWidth: 7);

  /// The width of one day, in logical pixels.
  final double dayWidth;

  /// Class constructor
  const OcptProductionZoom({required this.dayWidth});
}
