// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_fixed_text.dart';

/// The corner radius of the frame the dialog draws a picture in, less its border, in logical
/// pixels.
const double _frameRadius = 11;

/// The inner margin a drawing is given by default, in logical pixels.
const EdgeInsets _defaultMargin = EdgeInsets.symmetric(horizontal: 12, vertical: 8);

/// A drawing of the help of a mode as the dialog frames it: at a fixed text size, away from the
/// edges of the frame by an inner margin, and cut to the rounded border of the frame, so that a
/// part of the drawing that reaches a corner does not stick out of it.
class OcptModeHelpFramed extends StatelessWidget {
  /// The drawing.
  final Widget child;

  /// The inner margin between the frame and the drawing, for a drawing that has none of its own.
  final EdgeInsets margin;

  /// Class constructor
  const OcptModeHelpFramed({super.key, required this.child, this.margin = _defaultMargin});

  /// Build the drawing under a text scaler that does not scale, with an inner margin, clipped to
  /// the frame's corners.
  @override
  Widget build(BuildContext context) => OcptModeHelpFixedText(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(_frameRadius),
      child: Padding(padding: margin, child: child),
    ),
  );
}
