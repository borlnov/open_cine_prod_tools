// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// The bottom bar of the on-set mode: the one gesture that moves the shoot on, when there is one,
/// and the access to what the day still holds.
///
/// It is [height] high whatever it holds, so the body above it never moves. The central gesture
/// is absent (not greyed) while it would mean nothing.
class OcptOnSetBottomBar extends StatelessWidget {
  /// The height of the bar, in logical pixels.
  static const double height = 80;

  /// The label of the central gesture, or null while there is none.
  final String? gestureLabel;

  /// Called when the central gesture is tapped, or null while there is none.
  final VoidCallback? onGestureRequested;

  /// Whether the next up list is the open sheet.
  final bool isNextUpOpen;

  /// Called when the access to the next up list is tapped.
  final VoidCallback onNextUpRequested;

  /// Class constructor
  const OcptOnSetBottomBar({
    super.key,
    required this.gestureLabel,
    required this.onGestureRequested,
    required this.isNextUpOpen,
    required this.onNextUpRequested,
  });

  /// Build the bar as a [SizedBox] holding a [Row].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);

    return SizedBox(
      height: height,
      child: ColoredBox(
        color: theme.colorScheme.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            spacing: ocptOnSetControlGap,
            children: [
              Expanded(
                child: gestureLabel == null || onGestureRequested == null
                    ? const SizedBox.shrink()
                    : FilledButton(onPressed: onGestureRequested, child: Text(gestureLabel!)),
              ),
              if (isNextUpOpen)
                FilledButton.tonal(onPressed: onNextUpRequested, child: Text(tr.onSetNextUpTitle))
              else
                OutlinedButton(onPressed: onNextUpRequested, child: Text(tr.onSetNextUpTitle)),
            ],
          ),
        ),
      ),
    );
  }
}
