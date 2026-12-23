// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

/// The control heights of the on-set mode, which depend on the pointer in use and never on the
/// width of the window: a finger needs large targets, a mouse does not.
///
/// The mode puts one of the two instances, [touch] or [pointer], in its theme, and every widget of
/// the mode reads it back through [of].
class OcptOnSetMetrics extends ThemeExtension<OcptOnSetMetrics> {
  /// The metrics of a touch platform: targets a gloved finger does not miss.
  static const OcptOnSetMetrics touch = OcptOnSetMetrics(small: 48, medium: 56, large: 64, gap: 8);

  /// The metrics of a pointer platform: the density of the rest of the app, except for the buttons
  /// that decide, whose round ones must still hold their word.
  static const OcptOnSetMetrics pointer = OcptOnSetMetrics(
    small: 28,
    medium: 36,
    large: 48,
    gap: 8,
  );

  /// The height of what is small by nature: a chip, a segment of a choice, an icon alone.
  final double small;

  /// The height of what opens, files or reads as a list: a list row, a field, a secondary button,
  /// a sheet's header.
  final double medium;

  /// The height of what decides or creates: the buttons that must not be missed.
  final double large;

  /// The space kept between two targets.
  final double gap;

  /// Class constructor
  const OcptOnSetMetrics({
    required this.small,
    required this.medium,
    required this.large,
    required this.gap,
  });

  /// Get these metrics with every height multiplied by [factor], the gap kept: the heights follow
  /// the text size the person chose, so a control always holds the words it carries.
  OcptOnSetMetrics scaledBy(double factor) => factor == 1
      ? this
      : OcptOnSetMetrics(
          small: small * factor,
          medium: medium * factor,
          large: large * factor,
          gap: gap,
        );

  /// Create a copy of these metrics, with the given values replaced.
  @override
  OcptOnSetMetrics copyWith({double? small, double? medium, double? large, double? gap}) =>
      OcptOnSetMetrics(
        small: small ?? this.small,
        medium: medium ?? this.medium,
        large: large ?? this.large,
        gap: gap ?? this.gap,
      );

  /// Interpolate between these metrics and [other] at [t].
  @override
  OcptOnSetMetrics lerp(ThemeExtension<OcptOnSetMetrics>? other, double t) {
    if (other is! OcptOnSetMetrics) {
      return this;
    }

    return OcptOnSetMetrics(
      small: lerpDouble(small, other.small, t) ?? small,
      medium: lerpDouble(medium, other.medium, t) ?? medium,
      large: lerpDouble(large, other.large, t) ?? large,
      gap: lerpDouble(gap, other.gap, t) ?? gap,
    );
  }

  /// Get the metrics of the on-set theme in scope, or [touch] when the theme carries none.
  static OcptOnSetMetrics of(BuildContext context) =>
      Theme.of(context).extension<OcptOnSetMetrics>() ?? touch;
}
