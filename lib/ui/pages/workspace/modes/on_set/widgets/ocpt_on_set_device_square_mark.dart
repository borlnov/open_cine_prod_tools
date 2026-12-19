// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_take_marks_palette.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_verdict_mark.dart';

/// The opinion on one recording device of a take, as the square of the take row draws it.
typedef OcptOnSetDeviceSquare = ({String label, OcptTakeVerdict opinion});

/// The square of a recording device in a take row: its letter, or the short word of the recorder,
/// on a fill given by the opinion (green good, red no good, an outline for none).
class OcptOnSetDeviceSquareMark extends StatelessWidget {
  /// The side of the square, in logical pixels.
  static const double side = 26;

  /// The device and its opinion.
  final OcptOnSetDeviceSquare square;

  /// Class constructor
  const OcptOnSetDeviceSquareMark({super.key, required this.square});

  /// Build the square.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fill = OcptVerdictMark.colorOf(theme, square.opinion);
    final foreground = fill == null
        ? theme.colorScheme.onSurfaceVariant
        : const Color(ocptVerdictOnFillColor);

    final tr = Tr.of(context);

    return Semantics(
      label: tr.onSetDeviceMarkSemantics(square.label, ocptTakeVerdictLabel(tr, square.opinion)),
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          border: fill == null ? Border.all(color: theme.colorScheme.outline) : null,
          borderRadius: BorderRadius.circular(OcptVerdictMark.radius),
        ),
        // A second cue besides the colour: a no good square carries a bar across it, a good one is
        // filled, one with no opinion is an outline. A later opinion in between would be drawn as
        // a half-filled square.
        child: CustomPaint(
          foregroundPainter: square.opinion == OcptTakeVerdict.noGood
              ? _OcptOnSetNoGoodBarPainter(color: foreground)
              : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: side, minHeight: side),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  square.label,
                  maxLines: 1,
                  textScaler: OcptOnSetTypography.largeScalerOf(context),
                  style: TextStyle(
                    color: foreground,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The bar across the square of a device whose opinion is no good, drawn from one corner to the
/// opposite one and interrupted around the letter, which stays readable.
class _OcptOnSetNoGoodBarPainter extends CustomPainter {
  /// The distance of each end of the bar from its corner, as a share of the side.
  static const _end = 0.1;

  /// The distance at which the bar stops before the letter, as a share of the side.
  static const _stop = 0.32;

  /// The colour of the bar.
  final Color color;

  /// Class constructor
  const _OcptOnSetNoGoodBarPainter({required this.color});

  /// Paint the two pieces of the bar, at the bottom left corner and at the top right one.
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final side = size.shortestSide;
    canvas
      ..drawLine(
        Offset(side * _end, size.height - side * _end),
        Offset(side * _stop, size.height - side * _stop),
        paint,
      )
      ..drawLine(
        Offset(size.width - side * _stop, side * _stop),
        Offset(size.width - side * _end, side * _end),
        paint,
      );
  }

  /// Tell whether the bar must be painted again.
  @override
  bool shouldRepaint(_OcptOnSetNoGoodBarPainter oldDelegate) => color != oldDelegate.color;
}
