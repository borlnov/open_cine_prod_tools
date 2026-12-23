// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_control.dart';

/// The bordered chip going to the previous or the next take (`‹ 3`, `4 ›`),
/// [OcptOnSetMetrics.small] high.
class OcptOnSetNeighbourChip extends StatelessWidget {
  /// The side of the chevron, in logical pixels.
  static const _iconSize = 16.0;

  /// The room left on each side of the label and its chevron, in logical pixels.
  static const _padding = 8.0;

  /// The room of the two borders, in logical pixels.
  static const _borderSlack = 2.0;

  /// The words of the chip.
  final String label;

  /// The words of its tooltip.
  final String tooltip;

  /// Called when the chip is tapped.
  final VoidCallback onPressed;

  /// Whether the chip leads to the take before (a chevron before the number) rather than to the
  /// one after (a chevron behind it).
  final bool isPrevious;

  /// Class constructor
  const OcptOnSetNeighbourChip({
    super.key,
    required this.label,
    required this.tooltip,
    required this.onPressed,
    required this.isPrevious,
  });

  /// Build the chip as an [OcptOnSetControl].
  @override
  Widget build(BuildContext context) {
    final metrics = OcptOnSetMetrics.of(context);

    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: metrics.small),
      child: OcptOnSetControl(
        height: metrics.small,
        padding: const EdgeInsets.symmetric(horizontal: _padding),
        tooltip: tooltip,
        onPressed: onPressed,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isPrevious) const Icon(Icons.chevron_left, size: _iconSize),
            Text(label, maxLines: 1, style: OcptOnSetTypography.of(context).smallLabel),
            if (!isPrevious) const Icon(Icons.chevron_right, size: _iconSize),
          ],
        ),
      ),
    );
  }

  /// Measure the width a chip carrying [label] takes, so that a row can tell what fits beside it.
  static double widthOf(BuildContext context, String label) => math.max(
    OcptOnSetMetrics.of(context).small,
    ocptOnSetTextWidthOf(
          label,
          OcptOnSetTypography.of(context).smallLabel,
          MediaQuery.textScalerOf(context),
        ) +
        _iconSize +
        2 * _padding +
        _borderSlack,
  );
}
