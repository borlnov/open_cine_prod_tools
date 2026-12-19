// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_take_marks_palette.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_verdict_mark.dart';

/// The mark of the opinion on a recording device, a camera or a recorder: a rounded square that
/// carries the icon of the device and never a word.
///
/// Filled green when the device's take is good, filled red with a bar across the icon when it is
/// no good, a grey outline when nobody gave an opinion. It is a mark to read, never a control.
class OcptDeviceOpinionMark extends StatelessWidget {
  /// The radius of the mark's corners, in logical pixels.
  static const double radius = 8;

  /// The icon of the device.
  final IconData icon;

  /// The opinion given on the device.
  final OcptTakeVerdict opinion;

  /// The side of the square, in logical pixels.
  final double size;

  /// The short name of the device (its letter), written under the icon, or null for the icon alone.
  final String? label;

  /// Class constructor
  const OcptDeviceOpinionMark({
    super.key,
    required this.icon,
    required this.opinion,
    this.size = 26,
    this.label,
  });

  /// Build the mark as a square [DecoratedBox] around the icon.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = OcptVerdictMark.colorOf(theme, opinion);
    final foreground = color == null
        ? theme.colorScheme.onSurfaceVariant
        : const Color(ocptVerdictOnFillColor);
    final iconSize = size * 0.6;

    final tr = Tr.of(context);

    return Semantics(
      label: tr.onSetDeviceMarkSemantics(label ?? '', ocptTakeVerdictLabel(tr, opinion)),
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            border: color == null ? Border.all(color: theme.colorScheme.outline) : null,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (label == null)
                Icon(icon, size: iconSize, color: foreground)
              else
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: size * 0.4, color: foreground),
                    Text(
                      label!,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: size * 0.3,
                        height: 1,
                        fontWeight: FontWeight.w700,
                        color: foreground,
                      ),
                    ),
                  ],
                ),
              if (opinion == OcptTakeVerdict.noGood)
                Transform.rotate(
                  angle: -0.785,
                  child: Container(width: size * 0.8, height: 2, color: foreground),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
