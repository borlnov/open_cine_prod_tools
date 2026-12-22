// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_font_families.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';

/// The text styles of the on-set mode: the codes and figures in Roboto Mono, the labels of its
/// buttons in Roboto, sized by the pointer in use like [OcptOnSetMetrics] is.
///
/// A style carries a family, a size and a weight and never a colour. The sizes are the ones before
/// the user's text size, which scales the whole mode. The mode puts one of the two instances,
/// [touch] or [pointer], in its theme, and every widget reads it back through [of].
class OcptOnSetTypography extends ThemeExtension<OcptOnSetTypography> {
  /// The most a text that is already large grows with the text size.
  static const double largeTextMaxScale = 1.1;

  /// The typography of a touch platform.
  static const OcptOnSetTypography touch = OcptOnSetTypography(
    shotCode: TextStyle(
      fontFamily: ocptRobotoMonoFontFamily,
      fontSize: 24,
      fontWeight: FontWeight.w700,
    ),
    takeTitle: TextStyle(
      fontFamily: ocptRobotoMonoFontFamily,
      fontSize: 26,
      fontWeight: FontWeight.w700,
    ),
    timer: TextStyle(
      fontFamily: ocptRobotoMonoFontFamily,
      fontSize: 21,
      fontWeight: FontWeight.w500,
    ),
    listCode: TextStyle(
      fontFamily: ocptRobotoMonoFontFamily,
      fontSize: 14,
      fontWeight: FontWeight.w700,
    ),
    listFigure: TextStyle(
      fontFamily: ocptRobotoMonoFontFamily,
      fontSize: 12,
      fontWeight: FontWeight.w400,
    ),
    largeLabel: TextStyle(fontFamily: ocptUiFontFamily, fontSize: 15, fontWeight: FontWeight.w600),
    mediumLabel: TextStyle(
      fontFamily: ocptUiFontFamily,
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
    ),
    smallLabel: TextStyle(
      fontFamily: ocptUiFontFamily,
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
    ),
    accessLabel: TextStyle(fontFamily: ocptUiFontFamily, fontSize: 11, fontWeight: FontWeight.w600),
  );

  /// The typography of a pointer platform: the sizes follow the denser control heights.
  static const OcptOnSetTypography pointer = OcptOnSetTypography(
    shotCode: TextStyle(
      fontFamily: ocptRobotoMonoFontFamily,
      fontSize: 20,
      fontWeight: FontWeight.w700,
    ),
    takeTitle: TextStyle(
      fontFamily: ocptRobotoMonoFontFamily,
      fontSize: 22,
      fontWeight: FontWeight.w700,
    ),
    timer: TextStyle(
      fontFamily: ocptRobotoMonoFontFamily,
      fontSize: 18,
      fontWeight: FontWeight.w500,
    ),
    listCode: TextStyle(
      fontFamily: ocptRobotoMonoFontFamily,
      fontSize: 13,
      fontWeight: FontWeight.w700,
    ),
    listFigure: TextStyle(
      fontFamily: ocptRobotoMonoFontFamily,
      fontSize: 12,
      fontWeight: FontWeight.w400,
    ),
    largeLabel: TextStyle(fontFamily: ocptUiFontFamily, fontSize: 13, fontWeight: FontWeight.w600),
    mediumLabel: TextStyle(
      fontFamily: ocptUiFontFamily,
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
    ),
    smallLabel: TextStyle(fontFamily: ocptUiFontFamily, fontSize: 12, fontWeight: FontWeight.w600),
    accessLabel: TextStyle(fontFamily: ocptUiFontFamily, fontSize: 11, fontWeight: FontWeight.w600),
  );

  /// The code of the shot in the shot banner.
  final TextStyle shotCode;

  /// The title of a take, on the take screen.
  final TextStyle takeTitle;

  /// The running or elapsed time of a take.
  final TextStyle timer;

  /// A code at the start of a list row: a shot code, a take number.
  final TextStyle listCode;

  /// A figure of a list row: a duration, a clock time.
  final TextStyle listFigure;

  /// The label of a large, deciding button.
  final TextStyle largeLabel;

  /// The label of an ordinary button.
  final TextStyle mediumLabel;

  /// The label of a small control: a segment, a chip, the button to the previous or next take.
  final TextStyle smallLabel;

  /// The label of an access of the bottom bar, the same for all four.
  final TextStyle accessLabel;

  /// Class constructor
  const OcptOnSetTypography({
    required this.shotCode,
    required this.takeTitle,
    required this.timer,
    required this.listCode,
    required this.listFigure,
    required this.largeLabel,
    required this.mediumLabel,
    required this.smallLabel,
    required this.accessLabel,
  });

  /// Create a copy of this typography, with the given styles replaced.
  @override
  OcptOnSetTypography copyWith({
    TextStyle? shotCode,
    TextStyle? takeTitle,
    TextStyle? timer,
    TextStyle? listCode,
    TextStyle? listFigure,
    TextStyle? largeLabel,
    TextStyle? mediumLabel,
    TextStyle? smallLabel,
    TextStyle? accessLabel,
  }) => OcptOnSetTypography(
    shotCode: shotCode ?? this.shotCode,
    takeTitle: takeTitle ?? this.takeTitle,
    timer: timer ?? this.timer,
    listCode: listCode ?? this.listCode,
    listFigure: listFigure ?? this.listFigure,
    largeLabel: largeLabel ?? this.largeLabel,
    mediumLabel: mediumLabel ?? this.mediumLabel,
    smallLabel: smallLabel ?? this.smallLabel,
    accessLabel: accessLabel ?? this.accessLabel,
  );

  /// Interpolate between this typography and [other] at [t].
  @override
  OcptOnSetTypography lerp(ThemeExtension<OcptOnSetTypography>? other, double t) {
    if (other is! OcptOnSetTypography) {
      return this;
    }

    TextStyle mix(TextStyle a, TextStyle b) => TextStyle.lerp(a, b, t) ?? a;

    return OcptOnSetTypography(
      shotCode: mix(shotCode, other.shotCode),
      takeTitle: mix(takeTitle, other.takeTitle),
      timer: mix(timer, other.timer),
      listCode: mix(listCode, other.listCode),
      listFigure: mix(listFigure, other.listFigure),
      largeLabel: mix(largeLabel, other.largeLabel),
      mediumLabel: mix(mediumLabel, other.mediumLabel),
      smallLabel: mix(smallLabel, other.smallLabel),
      accessLabel: mix(accessLabel, other.accessLabel),
    );
  }

  /// Get the typography that goes with [metrics]: [pointer] for control heights no taller than the
  /// pointer's, [touch] for any other.
  static OcptOnSetTypography matching(OcptOnSetMetrics metrics) =>
      metrics.large <= OcptOnSetMetrics.pointer.large ? pointer : touch;

  /// Get the typography of the on-set theme in scope, or [touch] when the theme carries none.
  static OcptOnSetTypography of(BuildContext context) =>
      Theme.of(context).extension<OcptOnSetTypography>() ?? touch;

  /// Get the text scaler of a text that is already large (the code of a shot, the title and the
  /// timer of a take, the label of the central gesture): the one in scope, held to
  /// [largeTextMaxScale] so that it stays on one line at the largest text size.
  static TextScaler largeScalerOf(BuildContext context) =>
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: largeTextMaxScale);
}

/// Measure the width of [text] drawn on one line with [style] at [scaler], in logical pixels.
double ocptOnSetTextWidthOf(String text, TextStyle? style, TextScaler scaler) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();

  return width;
}

/// Measure the width of [span] drawn on one line at [scaler], in logical pixels.
double ocptOnSetSpanWidthOf(TextSpan span, TextScaler scaler) {
  final painter = TextPainter(
    text: span,
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();

  return width;
}
