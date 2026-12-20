// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// The width the drawings of the budget help are laid out at: the room the wide controls of the
/// mode (the gauge of the resources) need.
const double ocptBudgetModeHelpDrawingWidth = 560;

/// Draw a part of the mode at the width it is laid out for, shrunk to fit when the room is
/// narrower, as a phone's is: a band of fixed parts is better small than cut.
class OcptBudgetModeHelpScaled extends StatelessWidget {
  /// The drawing.
  final Widget child;

  /// The width the drawing is laid out at.
  final double width;

  /// Class constructor
  const OcptBudgetModeHelpScaled({
    super.key,
    required this.child,
    this.width = ocptBudgetModeHelpDrawingWidth,
  });

  /// Build the drawing in a box of the design width, scaled down to the room.
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: SizedBox(width: width, child: child),
  );
}
