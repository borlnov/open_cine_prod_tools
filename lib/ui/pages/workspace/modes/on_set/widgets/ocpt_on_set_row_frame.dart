// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_control.dart';

/// The frame of a row of a list of the on-set mode: a filled, bordered [OcptOnSetControl], 12 px
/// from the sides of the list and 8 px from the next row.
///
/// A row that can be tapped always sits in it, tinted with the accent while [isSelected]; a row
/// that cannot (a meal, a move) is left [OcptOnSetRowFrame.bare] with no fill nor border and grey
/// text.
class OcptOnSetRowFrame extends StatelessWidget {
  /// The side margin of a row, in logical pixels.
  static const double defaultSideMargin = 12;

  /// The space above and under a row, half the gap between two rows, in logical pixels.
  static const double halfGap = 4;

  /// What the row holds.
  final Widget child;

  /// The margin on each side of the row, 12 unless the list holding it already has one.
  final double sideMargin;

  /// Called when the row is tapped, or null for a row drawn bare.
  final VoidCallback? onPressed;

  /// Called when the row is pressed for long, or null.
  final VoidCallback? onLongPressed;

  /// Whether the row is the selected or the current one, tinted with the accent.
  final bool isSelected;

  /// The lowest the row gets, or null for [OcptOnSetMetrics.medium].
  final double? minHeight;

  /// The space between the border and what the row holds.
  final EdgeInsetsGeometry padding;

  /// Class constructor
  const OcptOnSetRowFrame({
    super.key,
    required this.child,
    required this.onPressed,
    this.onLongPressed,
    this.isSelected = false,
    this.sideMargin = defaultSideMargin,
    this.minHeight,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  });

  /// Class constructor of a row that cannot be tapped: no fill, no border, grey text.
  const OcptOnSetRowFrame.bare({
    super.key,
    required this.child,
    this.sideMargin = defaultSideMargin,
    this.minHeight,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  }) : onPressed = null,
       onLongPressed = null,
       isSelected = false;

  /// Build the row, framed when it can be tapped.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final height = minHeight ?? OcptOnSetMetrics.of(context).medium;
    final tap = onPressed;
    final body = tap == null
        ? DefaultTextStyle.merge(
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            child: Padding(
              padding: padding,
              child: Align(alignment: Alignment.centerLeft, heightFactor: 1, child: child),
            ),
          )
        : OcptOnSetControl(
            width: double.infinity,
            look: isSelected ? OcptOnSetControlLook.tinted : OcptOnSetControlLook.resting,
            padding: padding,
            onPressed: tap,
            onLongPressed: onLongPressed,
            child: child,
          );

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: sideMargin, vertical: halfGap),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: height),
        child: body,
      ),
    );
  }
}
