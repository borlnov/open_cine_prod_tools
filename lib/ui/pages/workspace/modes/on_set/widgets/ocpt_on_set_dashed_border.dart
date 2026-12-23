// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// A dashed outline drawn over [child], with rounded corners: the look of what is not there yet
/// and is offered, an empty lens or the option of the cards that is off.
///
/// It only draws; the child carries the touch.
class OcptOnSetDashedBorder extends StatelessWidget {
  /// The length of a dash, in logical pixels.
  static const double dashLength = 6;

  /// The gap between two dashes, in logical pixels.
  static const double dashGap = 5;

  /// The corner radius of the outline.
  final double radius;

  /// The colour of the outline.
  final Color color;

  /// What the outline is drawn over.
  final Widget child;

  /// Class constructor
  const OcptOnSetDashedBorder({
    super.key,
    required this.radius,
    required this.color,
    required this.child,
  });

  /// Build the child with the outline painted over it.
  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _OcptOnSetDashedBorderPainter(radius: radius, color: color),
    child: child,
  );
}

/// Paint the dashed outline of an [OcptOnSetDashedBorder].
class _OcptOnSetDashedBorderPainter extends CustomPainter {
  /// The corner radius of the outline.
  final double radius;

  /// The colour of the outline.
  final Color color;

  /// Class constructor
  const _OcptOnSetDashedBorderPainter({required this.radius, required this.color});

  /// Paint the outline inside [size].
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)).deflate(0.5));
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(
          metric.extractPath(distance, distance + OcptOnSetDashedBorder.dashLength),
          paint,
        );
        distance += OcptOnSetDashedBorder.dashLength + OcptOnSetDashedBorder.dashGap;
      }
    }
  }

  /// Repaint when the outline changes.
  @override
  bool shouldRepaint(_OcptOnSetDashedBorderPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.color != color;
}
