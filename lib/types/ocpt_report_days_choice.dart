// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// How the days of a report are chosen in its options dialog.
enum OcptReportDaysChoice {
  /// The day the mode follows.
  followed,

  /// Every day that has a take.
  all,

  /// The days ticked in a list.
  picked,
}
