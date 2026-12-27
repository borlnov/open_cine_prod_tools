// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// The size, in logical pixels, of the indicator of a picture being imported.
const double _indicatorSize = 16;

/// What takes the place of the icon of an import control while the picture picked is reduced.
class OcptImportProgress extends StatelessWidget {
  /// The side of the room of the icon replaced, so that the control keeps its layout.
  final double size;

  /// The colour of the indicator, or null for the theme's own.
  final Color? color;

  /// Class constructor
  const OcptImportProgress({super.key, this.size = _indicatorSize, this.color});

  /// Build the indicator centred in the room of the icon.
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Center(
      child: SizedBox.square(
        dimension: _indicatorSize,
        child: CircularProgressIndicator(strokeWidth: 2, color: color),
      ),
    ),
  );
}
