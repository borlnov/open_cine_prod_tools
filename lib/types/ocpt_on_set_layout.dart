// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The three layouts of the on-set mode, chosen by the width of the area the mode is drawn in and
/// never by the width of the screen.
enum OcptOnSetLayout {
  /// The column of a phone: the shot area over a bottom bar, a sheet replacing the shot area.
  phone,

  /// The centre on the full width over the bottom bar, a sheet opening as a drawer on the right.
  portrait,

  /// Three columns (what is next up, the shot, the text, the continuity and the takes), no bottom
  /// bar, a sheet opening as a window.
  landscape;

  /// The width from which the area is [portrait] rather than a [phone], in logical pixels.
  static const double portraitFrom = 720;

  /// The width from which the area is [landscape] rather than [portrait], in logical pixels.
  static const double landscapeFrom = 1100;

  /// Get the layout of an area [width] logical pixels wide.
  static OcptOnSetLayout ofWidth(double width) {
    if (width >= landscapeFrom) {
      return landscape;
    }

    return width >= portraitFrom ? portrait : phone;
  }
}
