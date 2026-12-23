// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';

/// Get the diameter of a round button of the on-set mode holding [label] drawn with [style]: the
/// metrics' large height, or what the word needs when that is more (a lower height of the pointer
/// metrics, a larger text size), plus the room a ring and some air take.
double ocptOnSetRoundDiameterOf(BuildContext context, String label, TextStyle? style) {
  final painter = TextPainter(
    text: TextSpan(text: label, style: style),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final diameter = math.max(OcptOnSetMetrics.of(context).large, painter.width + 14);
  painter.dispose();

  return diameter;
}

/// The round timer button: a stopwatch above its word in a circle, [OcptOnSetMetrics.large] across
/// at least, and wider only when its word needs it.
///
/// It is the accent filled while it starts the timer, and ringed in the error colour while the
/// timer runs and it stops it.
class OcptOnSetRoundButton extends StatelessWidget {
  /// The word inside the circle.
  final String label;

  /// Called when the button is pressed.
  final VoidCallback? onPressed;

  /// Whether the timer runs, so the button stops it.
  final bool isRunning;

  /// Class constructor
  const OcptOnSetRoundButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.isRunning,
  });

  /// Build the button as a circular [Material] with an [InkWell] over a [Column].
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
      color: isRunning ? scheme.error : scheme.onPrimary,
    );
    final diameter = ocptOnSetRoundDiameterOf(context, label, style);
    final shape = CircleBorder(
      side: isRunning
          ? BorderSide(color: scheme.error, width: 2)
          : BorderSide(color: scheme.primary),
    );

    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: SizedBox.square(
        dimension: diameter,
        child: Material(
          color: isRunning
              ? Color.alphaBlend(scheme.error.withValues(alpha: 0.15), scheme.surface)
              : scheme.primary,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: shape,
            onTap: onPressed,
            child: Center(
              child: IconTheme.merge(
                data: IconThemeData(color: style?.color, size: 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.timer_outlined),
                    Text(label, maxLines: 1, softWrap: false, style: style),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
