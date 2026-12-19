// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_surfaces.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_control.dart';

/// The bottom bar of the on-set mode: the accesses to the text and to the continuity notes, the one
/// gesture that moves the shoot on (the next take, the next shot, back to the current shot), when
/// there is one, and the accesses to the log of takes and to what the day still holds.
///
/// It is one [OcptOnSetMetrics.large] target plus its padding high whatever it holds, so the body
/// above it never moves. The central gesture is absent (not greyed) while it would mean nothing.
/// The four accesses are bordered controls of the same width, the same icon and the same label
/// size: the width is what the longest label needs at the current text size, and when the bar is
/// too narrow for that, the labels of the four are scaled down together. Over [wideFrom] the five
/// are grouped in the middle, with wider accesses, instead of being spread to the edges.
class OcptOnSetBottomBar extends StatelessWidget {
  /// The width of the bar from which the group of five is centred with wider accesses, in logical
  /// pixels.
  static const double wideFrom = 480;

  /// The narrowest an access gets, in logical pixels.
  static const double minAccessWidth = 56;

  /// The width of an access of a wide bar, in logical pixels.
  static const double wideAccessWidth = 96;

  /// The width of the central gesture of a wide bar, in logical pixels.
  static const double wideGestureWidth = 140;

  /// The widest the central gesture gets on a narrow bar, in logical pixels; it is also the room
  /// kept for it when there is none, so the accesses stay where they are.
  static const double gestureWidth = 110;

  /// The narrowest the central gesture gets before the labels of the accesses give way, in logical
  /// pixels.
  static const double minGestureWidth = 80;

  /// The space kept between two controls of the bar, in logical pixels.
  static const double _gap = 6;

  /// The space kept at both ends of a narrow bar, in logical pixels.
  static const double _edge = 12;

  /// The label of the central gesture, or null while there is none.
  final String? gestureLabel;

  /// The icon of the central gesture, or null for none.
  final IconData? gestureIcon;

  /// Called when the central gesture is tapped, or null while there is none.
  final VoidCallback? onGestureRequested;

  /// Whether the log of takes is the open sheet.
  final bool isTakesOpen;

  /// Called when the access to the log of takes is tapped.
  final VoidCallback onTakesRequested;

  /// Whether the text is the open sheet.
  final bool isTextOpen;

  /// Called when the access to the text is tapped.
  final VoidCallback onTextRequested;

  /// Whether the continuity notes are the open sheet.
  final bool isContinuityOpen;

  /// Called when the access to the continuity notes is tapped.
  final VoidCallback onContinuityRequested;

  /// Whether the next up list is the open sheet.
  final bool isNextUpOpen;

  /// Called when the access to the next up list is tapped.
  final VoidCallback onNextUpRequested;

  /// Class constructor
  const OcptOnSetBottomBar({
    super.key,
    required this.gestureLabel,
    required this.gestureIcon,
    required this.onGestureRequested,
    required this.isTakesOpen,
    required this.onTakesRequested,
    required this.isTextOpen,
    required this.onTextRequested,
    required this.isContinuityOpen,
    required this.onContinuityRequested,
    required this.isNextUpOpen,
    required this.onNextUpRequested,
  });

  /// Build the bar as a [SizedBox] holding a [Row] of the five controls, grouped in the middle.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border(top: BorderSide(color: theme.colorScheme.onSetHairline)),
      ),
      child: SizedBox(
        height: metrics.large + 2 * metrics.gap,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final labels = [
              tr.onSetTextAccess,
              tr.onSetContinuityAccess,
              tr.onSetTakesAccess,
              tr.onSetNextUpTitle,
            ];
            final geometry = _OcptOnSetBarGeometry.of(
              width: constraints.maxWidth,
              labels: labels,
              style: typography.accessLabel,
              textScale: MediaQuery.textScalerOf(context).scale(1),
            );
            final hasGesture = gestureLabel != null && onGestureRequested != null;

            _OcptOnSetBarAccess access(
              String label,
              IconData icon, {
              required bool isOpen,
              required VoidCallback tap,
            }) => _OcptOnSetBarAccess(
              label: label,
              icon: icon,
              isOpen: isOpen,
              onPressed: tap,
              geometry: geometry,
              height: metrics.large,
            );

            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: _gap,
              children: [
                access(labels[0], Icons.article_outlined, isOpen: isTextOpen, tap: onTextRequested),
                access(
                  labels[1],
                  Icons.compare_outlined,
                  isOpen: isContinuityOpen,
                  tap: onContinuityRequested,
                ),
                SizedBox(
                  width: geometry.gestureWidth,
                  child: hasGesture
                      ? OcptOnSetControl(
                          look: OcptOnSetControlLook.accent,
                          radius: 14,
                          height: metrics.large,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          onPressed: onGestureRequested,
                          child: _OcptOnSetGestureFace(
                            label: gestureLabel!,
                            icon: gestureIcon,
                            isStacked: geometry.gestureWidth < 120,
                            style: typography.mediumLabel.merge(ocptOnSetBoldLabel),
                            scaler: OcptOnSetTypography.largeScalerOf(context),
                          ),
                        )
                      : null,
                ),
                access(
                  labels[2],
                  Icons.format_list_numbered,
                  isOpen: isTakesOpen,
                  tap: onTakesRequested,
                ),
                access(
                  labels[3],
                  Icons.playlist_play,
                  isOpen: isNextUpOpen,
                  tap: onNextUpRequested,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The measures of the controls of the bottom bar for a width and a text size: shared by the four
/// accesses so that they come out the same.
class _OcptOnSetBarGeometry {
  /// The width of an access.
  final double accessWidth;

  /// The width of the room of the central gesture.
  final double gestureWidth;

  /// The size of the icon of an access.
  final double iconSize;

  /// The scale of the label of an access, never above the text size of the person.
  final double labelScale;

  /// Class constructor
  const _OcptOnSetBarGeometry({
    required this.accessWidth,
    required this.gestureWidth,
    required this.iconSize,
    required this.labelScale,
  });

  /// Measure the controls for a bar [width] wide, from the longest of [labels] drawn with [style]
  /// at [textScale].
  factory _OcptOnSetBarGeometry.of({
    required double width,
    required List<String> labels,
    required TextStyle style,
    required double textScale,
  }) {
    var longest = 0.0;
    for (final label in labels) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      longest = math.max(longest, painter.width);
      painter.dispose();
    }

    const labelPadding = 8.0;
    if (width > OcptOnSetBottomBar.wideFrom) {
      final accessWidth = math.max(
        OcptOnSetBottomBar.wideAccessWidth,
        longest * textScale + labelPadding,
      );
      final left = width - 2 * OcptOnSetBottomBar._edge - 4 * OcptOnSetBottomBar._gap;
      return _OcptOnSetBarGeometry(
        accessWidth: accessWidth,
        gestureWidth: math.min(OcptOnSetBottomBar.wideGestureWidth, left - 4 * accessWidth),
        iconSize: 24,
        labelScale: textScale,
      );
    }

    final room = width - 2 * OcptOnSetBottomBar._edge - 4 * OcptOnSetBottomBar._gap;
    final widest = (room - OcptOnSetBottomBar.minGestureWidth) / 4;
    final needed = math.max(OcptOnSetBottomBar.minAccessWidth, longest * textScale + labelPadding);
    final accessWidth = math.min(needed, widest);
    final labelScale = math.min(textScale, math.max(0.1, (accessWidth - labelPadding) / longest));

    return _OcptOnSetBarGeometry(
      accessWidth: accessWidth,
      gestureWidth: (room - 4 * accessWidth).clamp(
        OcptOnSetBottomBar.minGestureWidth,
        OcptOnSetBottomBar.gestureWidth,
      ),
      iconSize: 22,
      labelScale: labelScale,
    );
  }
}

/// One access of the bottom bar: an icon above its word in a bordered control, which takes the "on"
/// look of the mode while the sheet it opens is the open one.
class _OcptOnSetBarAccess extends StatelessWidget {
  /// The word of the access.
  final String label;

  /// The icon of the access.
  final IconData icon;

  /// Whether the sheet the access opens is the open one.
  final bool isOpen;

  /// Called when the access is tapped.
  final VoidCallback onPressed;

  /// The measures the four accesses share.
  final _OcptOnSetBarGeometry geometry;

  /// The height of the access.
  final double height;

  /// Class constructor
  const _OcptOnSetBarAccess({
    required this.label,
    required this.icon,
    required this.isOpen,
    required this.onPressed,
    required this.geometry,
    required this.height,
  });

  /// Build the access as an [OcptOnSetControl] holding the icon and the word.
  @override
  Widget build(BuildContext context) => OcptOnSetControl(
    look: isOpen ? OcptOnSetControlLook.on : OcptOnSetControlLook.resting,
    width: geometry.accessWidth,
    height: height,
    onPressed: onPressed,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        Icon(icon, size: geometry.iconSize),
        Text(
          label,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.clip,
          textScaler: TextScaler.linear(geometry.labelScale),
          style: OcptOnSetTypography.of(context).accessLabel,
        ),
      ],
    ),
  );
}

/// What the central button of the bottom bar shows: its icon and its word, side by side when the
/// room allows it and the icon above the word like the accesses beside it when it does not.
///
/// The word is always whole: a stacked face shrinks to fit its button rather than cut it.
class _OcptOnSetGestureFace extends StatelessWidget {
  /// The word of the button.
  final String label;

  /// The icon of the button, or null for none.
  final IconData? icon;

  /// Whether the icon sits above the word instead of beside it.
  final bool isStacked;

  /// The style of the word.
  final TextStyle style;

  /// The scaler of the word.
  final TextScaler scaler;

  /// Class constructor
  const _OcptOnSetGestureFace({
    required this.label,
    required this.icon,
    required this.isStacked,
    required this.style,
    required this.scaler,
  });

  /// Build the icon and the word.
  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      maxLines: isStacked ? 1 : 2,
      textAlign: TextAlign.center,
      overflow: isStacked ? TextOverflow.visible : TextOverflow.ellipsis,
      textScaler: scaler,
      style: style,
    );

    if (isStacked) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [if (icon != null) Icon(icon, size: 18), text],
        ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        if (icon != null) Icon(icon, size: 18),
        Flexible(child: text),
      ],
    );
  }
}
