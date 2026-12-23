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

  /// The take has good things and weaker ones: neither good nor no good.
  partial,

  /// The take is not good.
  noGood,
}

/// The verdicts a person can give, in the order every widget offers them: good, partly good, no
/// good. `undecided` is no choice, it is what pressing a lit one again goes back to.
const List<OcptTakeVerdict> ocptTakeVerdictChoices = [
  OcptTakeVerdict.good,
  OcptTakeVerdict.partial,
  OcptTakeVerdict.noGood,
];
