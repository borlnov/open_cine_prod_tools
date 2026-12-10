// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';

/// The round timer button, [OcptOnSetMetrics.large] across, drawn as a stop while the timer runs.
class OcptOnSetRoundButton extends StatelessWidget {
  /// The word inside the circle.
  final String label;

  /// Called when the button is pressed.
  final VoidCallback? onPressed;

  /// Whether the button is filled.
  final bool isFilled;

  /// Class constructor
  const OcptOnSetRoundButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.isFilled,
  });

  /// Build the button.
  @override
  Widget build(BuildContext context) {
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);
    final style = isFilled
        ? ocptOnSetTimerStopButtonStyle(Theme.of(context), metrics, typography)
        : ocptOnSetRoundButtonStyle(metrics, typography);
    final child = Padding(
      padding: const EdgeInsets.all(4),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label, maxLines: 1, style: ocptOnSetBoldLabel),
      ),
    );

    return isFilled
        ? FilledButton(style: style, onPressed: onPressed, child: child)
        : OutlinedButton(style: style, onPressed: onPressed, child: child);
  }
}
