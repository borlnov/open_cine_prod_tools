// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What the cards of one trade ask of the crew, as the role bodies sum it up in one line.
enum OcptMediaCardsSummaryLevel {
  /// The trade declared no card.
  none,

  /// Cards exist and none is to be offloaded or left on a single copy.
  quiet,

  /// Nothing is left to offload, but some cards hold their reel on a single copy.
  singleCopy,

  /// Some cards are out of their device and not offloaded.
  toOffload,
}
