// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// How large the on-set mode draws its text, a per-device preference persisted through
/// `OcptPropertiesManager.onSetTextSize`.
///
/// A person reading the screen at arm's length, in the dark or in a hurry, picks the size once on
/// their own device; it is never shared with the rest of the crew.
enum OcptOnSetTextSize {
  /// The default size.
  normal(1),

  /// A size larger than the default.
  large(1.15),

  /// The largest size.
  extraLarge(1.3);

  /// The factor the mode's text is scaled by.
  final double scale;

  /// Class constructor
  const OcptOnSetTextSize(this.scale);
}
