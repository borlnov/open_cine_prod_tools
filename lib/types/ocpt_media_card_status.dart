// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Where a physical card stands, read from its latest reel and never stored.
///
/// The values come in the order the card list shows them: what asks the crew for something first.
/// The application never says a card is "ready to format": a copy count is all it knows, and
/// reusing a card is a decision of the laboratory.
enum OcptMediaCardStatus {
  /// The card is out of its device and its reel was not offloaded yet.
  toOffload,

  /// The card was offloaded once: the reel has a single copy, and the card is not to be reused yet.
  singleCopy,

  /// The card is in a device, on the reel that device is shooting.
  inDevice,

  /// The reel of the card has two copies or more, or the card was never used.
  reusable,
}
