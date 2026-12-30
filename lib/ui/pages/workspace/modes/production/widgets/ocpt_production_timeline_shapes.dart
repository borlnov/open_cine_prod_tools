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

  /// Whether it is drawn raised, being held.
  final bool isHeld;

  /// Class constructor
  const OcptProductionTimelineBarShape({
    super.key,
    required this.style,
    required this.isHighlighted,
    this.isHeld = false,
  });

  /// Build the bar as a [DecoratedBox].
  @override
  Widget build(BuildContext context) {
    final after = style.afterMilestone;
    final body = DecoratedBox(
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

    return isHeld
        ? DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(5),
              boxShadow: [_heldShadow(context)],
            ),
            child: body,
          )
        : body;
  }
}

/// Get the shadow of what is held and may be moved, around it only: under a see-through fill it
/// would grey the colour that tells the status.
BoxShadow _heldShadow(BuildContext context) => BoxShadow(
  color: Theme.of(context).colorScheme.shadow.withValues(alpha: 0.6),
  blurRadius: 9,
  blurStyle: BlurStyle.outer,
);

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

  /// Whether it is drawn raised, being held.
  final bool isHeld;

  /// Class constructor
  const OcptProductionTimelineDiamond({
    super.key,
    required this.isHighlighted,
    this.isHeld = false,
  });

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
          boxShadow: isHeld ? [_heldShadow(context)] : null,
        ),
      ),
    );
  }
}

/// The round knob a finger or a mouse drags an end of the selected bar by.
class OcptProductionTimelineKnob extends StatelessWidget {
  /// Its diameter, in logical pixels.
  static const double size = 16;

  /// Class constructor
  const OcptProductionTimelineKnob({super.key});

  /// Build the knob as a [DecoratedBox].
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surface,
          shape: BoxShape.circle,
          border: Border.all(color: scheme.primary, width: 3),
          boxShadow: [BoxShadow(color: scheme.shadow.withValues(alpha: 0.4), blurRadius: 3)],
        ),
      ),
    );
  }
}
