// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';

/// What the drawings of the help of the on-set mode are drawn in: the theme, the metrics and the
/// text size of the mode itself, so that a widget of the mode looks in the help as it does on
/// the set, even though the help is a dialog above the mode and not inside it.
class OcptOnSetHelpScope extends StatelessWidget {
  /// The control heights of the mode.
  final OcptOnSetMetrics metrics;

  /// The text size this device chose for the mode.
  final OcptOnSetTextSize textSize;

  /// The drawing.
  final Widget child;

  /// Class constructor
  const OcptOnSetHelpScope({
    super.key,
    required this.metrics,
    required this.textSize,
    required this.child,
  });

  /// Build the drawing under the theme and the text size of the mode.
  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textSize.scale)),
    child: Theme(
      data: ocptOnSetThemeOf(
        Theme.of(context),
        metrics.scaledBy(textSize.scale),
        typography: OcptOnSetTypography.matching(metrics),
      ),
      child: child,
    ),
  );
}
