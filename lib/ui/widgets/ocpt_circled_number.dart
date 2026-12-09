// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_take_marks_palette.dart';

/// The number of a take, with a gold ring around it when the take is circled: the gesture of the
/// paper script supervisor's report, which the log and the report keep.
///
/// It is a mark to read, never a control. Without the ring the number takes the room of the ring
/// all the same, so a column of numbers stays aligned whichever takes are circled.
class OcptCircledNumber extends StatelessWidget {
  /// The width of the ring, in logical pixels.
  static const double ringWidth = 2;

  /// The number to show.
  final int number;

  /// Whether the ring is drawn.
  final bool isCircled;

  /// The style laid over the title style the number is drawn in, or null for that style alone.
  final TextStyle? style;

  /// Class constructor
  const OcptCircledNumber({super.key, required this.number, required this.isCircled, this.style});

  /// Build the number inside a circular [DecoratedBox], as high as a row of the on-set mode less
  /// the room the ring needs.
  @override
  Widget build(BuildContext context) {
    final diameter = (OcptOnSetMetrics.of(context).medium - 8).clamp(24.0, 40.0);

    return SizedBox.square(
      dimension: diameter,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: CircleBorder(
            side: isCircled
                ? const BorderSide(color: Color(ocptCircledGoldColor), width: ringWidth)
                : const BorderSide(width: ringWidth, color: Colors.transparent),
          ),
        ),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.all(ringWidth + 2),
              child: Text('$number', maxLines: 1, style: _styleOf(context)),
            ),
          ),
        ),
      ),
    );
  }

  /// Get the title style of the theme with [style] laid over it.
  TextStyle? _styleOf(BuildContext context) {
    final base = Theme.of(context).textTheme.titleSmall;
    final over = style;

    return over == null ? base : base?.merge(over) ?? over;
  }
}
