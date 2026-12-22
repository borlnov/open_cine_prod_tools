// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_surfaces.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_dashed_border.dart';

/// How a [OcptOnSetControl] is filled and bordered.
enum OcptOnSetControlLook {
  /// A raised surface with an outline: what can be tapped.
  resting,

  /// A wash of the accent with the accent's border: the open access, the chosen entry.
  on,

  /// A quiet tint of the accent: a chip that names something of the mode, such as the day.
  tinted,

  /// The solid accent: the one decisive gesture.
  accent,

  /// A dashed outline over no fill: what is not there yet and is offered, an empty lens.
  dashed,
}

/// A tappable control of the on-set mode: a fill and a border (dashed for what is offered but not
/// there yet), with the corners of
/// [ocptOnSetControlRadiusFor] its height.
///
/// It is the one place where "what can be tapped has a fill and a border" is drawn, so a chip, a
/// square button, an access of the bottom bar or the head of a sheet all look alike and say, by
/// that look, that they answer a touch. It has no size of its own: a [width] or a [height], when
/// given, are the caller's, and the child is centred in what is left after the [padding].
class OcptOnSetControl extends StatelessWidget {
  /// What the control holds.
  final Widget child;

  /// Called when the control is tapped, or null for a control that is shown without answering.
  final VoidCallback? onPressed;

  /// Called by a long press, or null for none.
  final VoidCallback? onLongPressed;

  /// How the control is filled and bordered.
  final OcptOnSetControlLook look;

  /// The width of the control, or null to take the child's.
  final double? width;

  /// The height of the control, or null to take the child's.
  final double? height;

  /// The corner radius of the control, or null to follow its [height].
  final double? radius;

  /// The space kept around the child.
  final EdgeInsetsGeometry padding;

  /// The words of the tooltip, or null for none.
  final String? tooltip;

  /// Class constructor
  const OcptOnSetControl({
    super.key,
    required this.child,
    required this.onPressed,
    this.onLongPressed,
    this.look = OcptOnSetControlLook.resting,
    this.width,
    this.height,
    this.radius,
    this.padding = EdgeInsets.zero,
    this.tooltip,
  });

  /// Build the control as a bordered [Material] with an [InkWell] over its child.
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (fill, line, foreground) = switch (look) {
      OcptOnSetControlLook.resting => (
        scheme.onSetControlFill,
        scheme.onSetControlBorder,
        scheme.onSetControlForeground,
      ),
      OcptOnSetControlLook.on => (scheme.onSetOnFill, scheme.onSetOnBorder, scheme.onSurface),
      OcptOnSetControlLook.tinted => (scheme.onSetTintFill, scheme.onSetTintBorder, scheme.primary),
      OcptOnSetControlLook.accent => (scheme.primary, scheme.primary, scheme.onPrimary),
      OcptOnSetControlLook.dashed => (
        Colors.transparent,
        scheme.onSetControlBorder,
        scheme.onSetControlForeground,
      ),
    };
    final isDashed = look == OcptOnSetControlLook.dashed;
    final cornerRadius = radius ?? ocptOnSetControlRadiusFor(height ?? double.infinity);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(cornerRadius),
      side: isDashed ? BorderSide.none : BorderSide(color: line),
    );
    final body = DefaultTextStyle.merge(
      style: TextStyle(color: foreground),
      child: IconTheme.merge(
        data: IconThemeData(color: foreground),
        child: Padding(
          padding: padding,
          child: Center(
            widthFactor: width == null ? 1 : null,
            heightFactor: height == null ? 1 : null,
            child: child,
          ),
        ),
      ),
    );
    final surface = Material(
      color: fill,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        customBorder: shape,
        onTap: onPressed,
        onLongPress: onLongPressed,
        child: SizedBox(width: width, height: height, child: body),
      ),
    );
    final control = Semantics(
      button: true,
      enabled: onPressed != null,
      selected: look == OcptOnSetControlLook.on,
      child: isDashed
          ? OcptOnSetDashedBorder(radius: cornerRadius, color: line, child: surface)
          : surface,
    );
    final message = tooltip;

    return message == null ? control : Tooltip(message: message, child: control);
  }
}
