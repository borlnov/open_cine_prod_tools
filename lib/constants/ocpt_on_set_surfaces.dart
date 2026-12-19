// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// The corner radius of every control of the on-set mode that can be tapped.
const double ocptOnSetControlRadius = 12;

/// The corner radius of a control that is at most [ocptOnSetSmallControlHeight] high, where 12
/// would turn a square into a circle.
const double ocptOnSetSmallControlRadius = 8;

/// The height up to which a control takes [ocptOnSetSmallControlRadius].
const double ocptOnSetSmallControlHeight = 36;

/// The corner radius of the top corners of a sheet of the on-set mode.
const double ocptOnSetSheetRadius = 16;

/// The height of the chip naming the day in the shell's toolbar, in logical pixels, which keeps
/// the height of the toolbar's own controls.
const double ocptOnSetToolbarChipHeight = 34;

/// The opacity of the scrim drawn over what a sheet covers.
const double ocptOnSetScrimOpacity = 0.5;

/// The one rule of the on-set mode's drawing: what can be tapped has a fill and a border, and what
/// has neither cannot be tapped. These helpers are where that fill, that border and the surface of
/// a sheet are decided, from the theme's colour scheme in light and dark alike.
extension OcptOnSetSurfaces on ColorScheme {
  /// Get the fill of a control at rest: a raised container surface.
  Color get onSetControlFill => surfaceContainerHigh;

  /// Get the border of a control at rest.
  Color get onSetControlBorder => outline;

  /// Get the text and icon colour of a control at rest.
  Color get onSetControlForeground => onSurface;

  /// Get the fill of a control that is on (the open access, the chosen entry): an accent wash.
  Color get onSetOnFill => Color.alphaBlend(primary.withValues(alpha: 0.3), surface);

  /// Get the border of a control that is on.
  Color get onSetOnBorder => primary;

  /// Get the fill of a tinted chip, quieter than [onSetOnFill].
  Color get onSetTintFill => Color.alphaBlend(primary.withValues(alpha: 0.16), surface);

  /// Get the border of a tinted chip.
  Color get onSetTintBorder => primary.withValues(alpha: 0.55);

  /// Get the fill of the banner of the shot: a light wash of the accent.
  Color get onSetBannerFill => primary.withValues(alpha: 0.12);

  /// Get the hairline of the banner of the shot.
  Color get onSetBannerLine => primary.withValues(alpha: 0.45);

  /// Get the surface of a sheet, a notch lighter than the page it covers.
  Color get onSetSheetFill => surfaceContainer;

  /// Get the hairline between the page and a sheet, and between two bands of the mode.
  Color get onSetHairline => outlineVariant;

  /// Get the scrim drawn over what a sheet covers.
  Color get onSetScrim => Colors.black.withValues(alpha: ocptOnSetScrimOpacity);
}

/// Get the corner radius of a control [height] high.
double ocptOnSetControlRadiusFor(double height) =>
    height <= ocptOnSetSmallControlHeight ? ocptOnSetSmallControlRadius : ocptOnSetControlRadius;

/// Get the style of an icon button of the on-set mode drawn as a bordered square: the `⋯` of a
/// take, the actions and the cross of a sheet's header. Its size is the one the mode's icon button
/// theme gives, so it follows the metrics and the text size; [side] is that size, which picks the
/// corner radius.
ButtonStyle ocptOnSetSquareButtonStyle(ColorScheme scheme, {double side = 48}) => ButtonStyle(
  backgroundColor: WidgetStatePropertyAll(scheme.onSetControlFill),
  foregroundColor: WidgetStatePropertyAll(scheme.onSetControlForeground),
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(ocptOnSetControlRadiusFor(side)),
      side: BorderSide(color: scheme.onSetControlBorder),
    ),
  ),
);
