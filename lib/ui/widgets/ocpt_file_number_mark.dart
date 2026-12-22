// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// The number of a file a device recorded, in a frame: dashed while it is still to be checked,
/// solid with a closed lock once it was verified with the crew.
///
/// It is a mark to read, never a control: the card that holds it makes it tappable. The number is
/// written in the style it is given, which the mode sets in Roboto Mono.
class OcptFileNumberMark extends StatelessWidget {
  /// The radius of the frame's corners, in logical pixels.
  static const double radius = 12;

  /// The number of the file, or an empty text when none is proposed yet.
  final String fileNumber;

  /// Whether the number was verified.
  final bool isVerified;

  /// The style of the number.
  final TextStyle? style;

  /// The height of the mark, in logical pixels.
  final double height;

  /// The room kept between the frame and the number on each side, in logical pixels.
  final double horizontalPadding;

  /// Whether the closed lock is drawn inside the frame of a verified number, which a caller that
  /// draws the lock itself turns off.
  final bool isLockShown;

  /// Class constructor
  const OcptFileNumberMark({
    super.key,
    required this.fileNumber,
    required this.isVerified,
    required this.height,
    this.style,
    this.horizontalPadding = 0,
    this.isLockShown = true,
  });

  /// Build the mark as a framed number, the lock closed on a verified one.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isVerified ? theme.colorScheme.onSurface : theme.colorScheme.outline;

    return CustomPaint(
      painter: _OcptFileNumberFramePainter(color: color, isDashed: !isVerified),
      child: SizedBox(
        height: height,
        child: Center(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      isVerified || fileNumber.isEmpty ? fileNumber : '$fileNumber ?',
                      maxLines: 1,
                      style: theme.textTheme.titleLarge?.merge(style),
                    ),
                  ),
                ),
                if (isVerified && isLockShown) Icon(Icons.lock, size: 20, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Paint the frame of an [OcptFileNumberMark]: a rounded rectangle, dashed or solid.
class _OcptFileNumberFramePainter extends CustomPainter {
  /// The colour of the frame.
  final Color color;

  /// Whether the frame is dashed.
  final bool isDashed;

  /// Class constructor
  const _OcptFileNumberFramePainter({required this.color, required this.isDashed});

  /// Paint the frame inside [size].
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(OcptFileNumberMark.radius),
        ).deflate(1),
      );
    if (!isDashed) {
      canvas.drawPath(path, paint);
      return;
    }

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + 6), paint);
        distance += 11;
      }
    }
  }

  /// Repaint when the frame changes.
  @override
  bool shouldRepaint(_OcptFileNumberFramePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.isDashed != isDashed;
}
