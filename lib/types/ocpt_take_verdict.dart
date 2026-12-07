// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What the script supervisor decided about a take: stored in `takes.result`, and worded at render
/// time.
enum OcptTakeVerdict {
  /// Nothing was said yet: the take is neither good nor not good.
  undecided,

  /// The take is good.
  good,

  /// The take is not good.
  noGood,
}
