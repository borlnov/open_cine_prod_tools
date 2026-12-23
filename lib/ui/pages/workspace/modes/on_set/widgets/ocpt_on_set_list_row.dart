// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_row_frame.dart';

/// A row of a list of the on-set mode: an optional [leading] widget, a [title] with an optional
/// grey [subtitle] under it, and an optional [trailing] widget, in an [OcptOnSetRowFrame].
///
/// It takes the place of a list tile: with an [onTap] it is a framed row (tinted while
/// [isSelected]), without one it is left bare and grey.
class OcptOnSetListRow extends StatelessWidget {
  /// What comes first in the row, or null.
  final Widget? leading;

  /// The main line of the row.
  final Widget title;

  /// The grey line under the title, or null.
  final Widget? subtitle;

  /// What ends the row, or null.
  final Widget? trailing;

  /// Called when the row is tapped, or null for a bare row.
  final VoidCallback? onTap;

  /// Whether the row is the selected or the current one.
  final bool isSelected;

  /// The margin on each side of the row, 12 unless the list holding it already has one.
  final double sideMargin;

  /// Class constructor
  const OcptOnSetListRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    required this.onTap,
    this.isSelected = false,
    this.sideMargin = OcptOnSetRowFrame.defaultSideMargin,
  });

  /// Build the row as an [OcptOnSetRowFrame] holding a [Row].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sub = subtitle;
    final isGrey = onTap == null;
    final titleStyle = isGrey
        ? theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)
        : theme.textTheme.bodyLarge;
    final row = Row(
      spacing: 12,
      children: [
        ?leading,
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DefaultTextStyle.merge(style: titleStyle, child: title),
              if (sub != null)
                DefaultTextStyle.merge(
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  child: sub,
                ),
            ],
          ),
        ),
        ?trailing,
      ],
    );

    // A row that cannot be tapped is grey, its icons too.
    final content = MergeSemantics(
      child: IconTheme.merge(
        data: IconThemeData(color: isGrey ? theme.colorScheme.onSurfaceVariant : null),
        child: row,
      ),
    );

    return onTap == null
        ? OcptOnSetRowFrame.bare(sideMargin: sideMargin, child: content)
        : OcptOnSetRowFrame(
            sideMargin: sideMargin,
            isSelected: isSelected,
            onPressed: onTap,
            child: content,
          );
  }
}
