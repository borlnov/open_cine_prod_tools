// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_bar_style.dart';

/// The painted body of a task's bar.
class OcptProductionTimelineBarShape extends StatelessWidget {
  /// How it is painted.
  final OcptProductionTimelineBarStyle style;

  /// Whether it is drawn with the outline of the selection.
  final bool isHighlighted;

  /// Class constructor
  const OcptProductionTimelineBarShape({
    super.key,
    required this.style,
    required this.isHighlighted,
  });

  /// Build the bar as a [DecoratedBox].
  @override
  Widget build(BuildContext context) {
    final after = style.afterMilestone;

    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: isHighlighted ? Theme.of(context).colorScheme.onSurface : style.border,
          width: isHighlighted ? 2 : 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: CustomPaint(
          painter: _BarPainter(fill: style.fill, stripes: style.isHatched ? style.border : null),
          child: after == null
              ? const SizedBox.expand()
              : Align(
                  alignment: Alignment.centerRight,
                  child: FractionallySizedBox(
                    heightFactor: 1,
                    child: SizedBox(width: 4, child: ColoredBox(color: after)),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Paint the inside of a bar, striped when [stripes] is given.
class _BarPainter extends CustomPainter {
  /// The colour inside.
  final Color fill;

  /// The colour of the stripes, or null for none.
  final Color? stripes;

  /// Class constructor
  const _BarPainter({required this.fill, required this.stripes});

  /// Paint the fill, then the stripes.
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = fill);
    final color = stripes;
    if (color == null) {
      return;
    }

    final paint = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..strokeWidth = 3;
    for (var x = -size.height; x < size.width; x += 10) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), paint);
    }
  }

  /// Repaint when the colours change.
  @override
  bool shouldRepaint(_BarPainter oldDelegate) =>
      oldDelegate.fill != fill || oldDelegate.stripes != stripes;
}

/// The diamond of a milestone.
class OcptProductionTimelineDiamond extends StatelessWidget {
  /// Whether it is drawn as focused.
  final bool isHighlighted;

  /// Class constructor
  const OcptProductionTimelineDiamond({super.key, required this.isHighlighted});

  /// Build the diamond as a [Transform].
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Transform.rotate(
      angle: 0.785398,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.onSurface,
          border: isHighlighted ? Border.all(color: scheme.primary, width: 3) : null,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

/// The grip a finger sees at an end of the selected bar.
class OcptProductionTimelineGrip extends StatelessWidget {
  /// Which side of its zone the grip is on.
  final Alignment alignment;

  /// The distance from that side.
  final double inset;

  /// Class constructor
  const OcptProductionTimelineGrip({super.key, required this.alignment, required this.inset});

  /// Build the grip as an [IgnorePointer].
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: inset),
      child: Align(
        alignment: alignment,
        child: FractionallySizedBox(
          heightFactor: 0.6,
          child: SizedBox(
            width: 4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.onSurface,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
