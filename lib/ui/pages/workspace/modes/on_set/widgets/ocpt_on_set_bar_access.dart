// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_control.dart';

/// One access of the bottom bar: an icon above its word in a bordered control, which takes the "on"
/// look of the mode while the sheet it opens is the open one.
///
/// The bar measures the width, the icon and the scale of the word once for its four accesses, so
/// that they come out the same; the help of the mode draws the same access with its own measures.
class OcptOnSetBarAccess extends StatelessWidget {
  /// The word of the access.
  final String label;

  /// The icon of the access.
  final IconData icon;

  /// Whether the sheet the access opens is the open one.
  final bool isOpen;

  /// Called when the access is tapped.
  final VoidCallback onPressed;

  /// The width of the access, in logical pixels.
  final double width;

  /// The height of the access, in logical pixels.
  final double height;

  /// The size of the icon, in logical pixels.
  final double iconSize;

  /// The scale of the word, which already holds the text size of the person.
  final double labelScale;

  /// Class constructor
  const OcptOnSetBarAccess({
    super.key,
    required this.label,
    required this.icon,
    required this.isOpen,
    required this.onPressed,
    required this.width,
    required this.height,
    required this.iconSize,
    required this.labelScale,
  });

  /// Build the access as an [OcptOnSetControl] holding the icon and the word.
  @override
  Widget build(BuildContext context) => OcptOnSetControl(
    look: isOpen ? OcptOnSetControlLook.on : OcptOnSetControlLook.resting,
    width: width,
    height: height,
    onPressed: onPressed,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        Icon(icon, size: iconSize),
        Text(
          label,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.clip,
          textScaler: TextScaler.linear(labelScale),
          style: OcptOnSetTypography.of(context).accessLabel,
        ),
      ],
    ),
  );
}
