// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// Draw a drawing of the help of a mode at the size its parts were laid out for, whatever text
/// size the system asks for: a picture of a toolbar or of a sheet has no room to grow with the
/// words, which the title and the sentences of the page do follow.
class OcptModeHelpFixedText extends StatelessWidget {
  /// The drawing.
  final Widget child;

  /// Class constructor
  const OcptModeHelpFixedText({super.key, required this.child});

  /// Build the drawing under a text scaler that does not scale.
  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
    child: child,
  );
}
