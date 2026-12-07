// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// The bottom bar of the on-set mode: the access to the log of takes, the one gesture that moves
/// the shoot on (the next take, the next shot, back to the current shot), when there is one, and
/// the access to what the day still holds.
///
/// It is one [OcptOnSetMetrics.medium] button plus its padding high whatever it holds, so the body
/// above it never moves. The central gesture is absent (not greyed) while it would mean nothing.
class OcptOnSetBottomBar extends StatelessWidget {
  /// The vertical padding above and below the buttons of the bar, in logical pixels.
  static const double verticalPadding = 12;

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
      height: metrics.medium + 2 * verticalPadding,
      child: ColoredBox(
        color: theme.colorScheme.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: verticalPadding),
          child: Row(
            spacing: metrics.gap,
            children: [
              Flexible(
                child: _OcptOnSetBarAccess(
                  label: tr.onSetTakesAccess,
                  isOpen: isTakesOpen,
                  onPressed: onTakesRequested,
                ),
              ),
              Expanded(
                flex: 2,
                child: gestureLabel == null || onGestureRequested == null
                    ? const SizedBox.shrink()
                    : FilledButton(
                        onPressed: onGestureRequested,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 4,
                            children: [
                              if (gestureIcon != null) Icon(gestureIcon),
                              Text(gestureLabel!, maxLines: 1),
                            ],
                          ),
                        ),
                      ),
              ),
              Flexible(
                child: _OcptOnSetBarAccess(
                  label: tr.onSetNextUpTitle,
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

/// One access of the bottom bar: a button opening a sheet, tonal while that sheet is the open one.
class _OcptOnSetBarAccess extends StatelessWidget {
  /// The word of the access.
  final String label;

  /// Whether the sheet the access opens is the open one.
  final bool isOpen;

  /// Called when the access is tapped.
  final VoidCallback onPressed;

  /// Class constructor
  const _OcptOnSetBarAccess({required this.label, required this.isOpen, required this.onPressed});

  /// Build the access as a tonal button while its sheet is open, an outlined one otherwise.
  @override
  Widget build(BuildContext context) {
    final child = FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1));

    return isOpen
        ? FilledButton.tonal(onPressed: onPressed, child: child)
        : OutlinedButton(onPressed: onPressed, child: child);
  }
}
