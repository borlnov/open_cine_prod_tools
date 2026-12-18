// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// The bottom bar of the on-set mode: the accesses to the log of takes and to the text, the one
/// gesture that moves the shoot on (the next take, the next shot, back to the current shot), when
/// there is one, and the accesses to the continuity notes and to what the day still holds.
///
/// It is one [OcptOnSetMetrics.large] target plus its padding high whatever it holds, so the body
/// above it never moves. The central gesture is absent (not greyed) while it would mean nothing.
class OcptOnSetBottomBar extends StatelessWidget {
  /// The width of the central gesture, in logical pixels, whatever the metrics: its label must stay
  /// readable with a pointer too, where the targets are lower.
  static const double gestureWidth = 110;

  /// The width of each access, in logical pixels: the same on both sides, so the central gesture
  /// sits in the middle of the bar, and the accesses at its edges.
  static const double accessWidth = 48;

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

  /// Build the bar as a [SizedBox] holding a [Row].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);

    return SizedBox(
      height: metrics.large + 2 * metrics.gap,
      child: ColoredBox(
        color: theme.colorScheme.surfaceContainerLow,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: metrics.gap),
          child: Row(
            spacing: metrics.gap,
            children: [
              SizedBox(
                width: accessWidth,
                child: _OcptOnSetBarAccess(
                  label: tr.onSetTakesAccess,
                  icon: Icons.format_list_numbered,
                  isOpen: isTakesOpen,
                  onPressed: onTakesRequested,
                ),
              ),
              SizedBox(
                width: accessWidth,
                child: _OcptOnSetBarAccess(
                  label: tr.onSetTextAccess,
                  icon: Icons.article_outlined,
                  isOpen: isTextOpen,
                  onPressed: onTextRequested,
                ),
              ),
              Expanded(
                child: gestureLabel == null || onGestureRequested == null
                    ? const SizedBox.shrink()
                    : Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: gestureWidth),
                          child: SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              style: _gestureStyle(metrics, OcptOnSetTypography.of(context)),
                              onPressed: onGestureRequested,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  spacing: 4,
                                  children: [
                                    if (gestureIcon != null) Icon(gestureIcon),
                                    Text(gestureLabel!, maxLines: 1, style: ocptOnSetBoldLabel),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
              SizedBox(
                width: accessWidth,
                child: _OcptOnSetBarAccess(
                  label: tr.onSetContinuityAccess,
                  icon: Icons.compare_outlined,
                  isOpen: isContinuityOpen,
                  onPressed: onContinuityRequested,
                ),
              ),
              SizedBox(
                width: accessWidth,
                child: _OcptOnSetBarAccess(
                  label: tr.onSetNextUpTitle,
                  icon: Icons.playlist_play,
                  isOpen: isNextUpOpen,
                  onPressed: onNextUpRequested,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Get the style of the central gesture: a radius of 14 and a narrow padding.
ButtonStyle _gestureStyle(OcptOnSetMetrics metrics, OcptOnSetTypography typography) =>
    ocptOnSetLargeButtonStyle(metrics, typography).copyWith(
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6)),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );

/// One access of the bottom bar: an icon above its word, without a frame, which takes the "on" look
/// of the mode while the sheet it opens is the open one.
class _OcptOnSetBarAccess extends StatelessWidget {
  /// The word of the access.
  final String label;

  /// The icon of the access.
  final IconData icon;

  /// Whether the sheet the access opens is the open one.
  final bool isOpen;

  /// Called when the access is tapped.
  final VoidCallback onPressed;

  /// Class constructor
  const _OcptOnSetBarAccess({
    required this.label,
    required this.icon,
    required this.isOpen,
    required this.onPressed,
  });

  /// Build the access as a [TextButton] holding the icon and the word.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final base = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(metrics.medium, metrics.large)),
      maximumSize: WidgetStatePropertyAll(Size.fromHeight(metrics.large)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 4)),
      foregroundColor: WidgetStatePropertyAll(theme.colorScheme.onSurfaceVariant),
    );

    return TextButton(
      style: isOpen ? base.merge(ocptOnSetSelectedButtonStyle(theme.colorScheme)) : base,
      onPressed: onPressed,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 2,
          children: [
            Icon(icon, size: 22),
            Text(label, maxLines: 1, style: theme.textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}
