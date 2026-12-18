// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// A sheet of the on-set mode drawn as a drawer on the right of the area, [widthFactor] of its
/// width, over a shot area that stays visible on its left.
class OcptOnSetDrawer extends StatelessWidget {
  /// The share of the width of the area the drawer takes.
  static const double widthFactor = 0.6;

  /// The sheet in the drawer.
  final Widget child;

  /// Class constructor
  const OcptOnSetDrawer({super.key, required this.child});

  /// Build the drawer as a [Material] aligned to the right.
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: FractionallySizedBox(
      widthFactor: widthFactor,
      heightFactor: 1,
      child: Material(elevation: 8, color: Theme.of(context).colorScheme.surface, child: child),
    ),
  );
}

/// A sheet of the on-set mode drawn as a [width] wide window centred over the mode, with a scrim
/// behind it that no touch goes through.
///
/// It is drawn inside the mode and never through a dialog route, so that the mode's own router and
/// blocs stay the ones that open and close it.
class OcptOnSetWindow extends StatelessWidget {
  /// The width of the window, in logical pixels.
  static const double width = 480;

  /// The space kept between the window and the edge of the area, in logical pixels.
  static const double margin = 24;

  /// The sheet in the window.
  final Widget child;

  /// Class constructor
  const OcptOnSetWindow({super.key, required this.child});

  /// Build the scrim and the window over it.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Stack(
      children: [
        const Positioned.fill(child: ModalBarrier(dismissible: false, color: Color(0x8A000000))),
        Center(
          child: Padding(
            padding: const EdgeInsets.all(margin),
            child: SizedBox(
              width: width,
              child: Material(
                elevation: 12,
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: child,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
