// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_font_families.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_placement.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_table_column.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_table_constants.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_row_mark.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// One shot of the shot list table.
///
/// The selected row wears the accent bar down its left edge and the accent wash behind it; the
/// leading gutter carries the ⚠ of a shot that needs checking. The shot code is typeset in the
/// screenplay's own fixed-pitch family, and both the difficulty and the status take a colour of
/// their own when they have something to say.
class OcptShotListRow extends StatelessWidget {
  /// The shot this row shows.
  final OcptShot shot;

  /// The heading of the sequence this shot belongs to.
  final String sequenceHeading;

  /// The columns laid out, in order.
  final List<OcptShotListTableColumn> columns;

  /// The resolved pixel width of each of [columns], in the same order.
  final List<double> widths;

  /// Whether this shot is the selected one.
  final bool isSelected;

  /// [shot]'s own placement(s) in the schedule, empty while it hasn't been placed on any day yet.
  final List<OcptShotPlacement> placements;

  /// Called when the row is clicked.
  final VoidCallback onTap;

  /// Class constructor
  const OcptShotListRow({
    super.key,
    required this.shot,
    required this.sequenceHeading,
    required this.columns,
    required this.widths,
    required this.isSelected,
    required this.placements,
    required this.onTap,
  });

  /// Build the shot list row as an [InkWell].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);

    return InkWell(
      onTap: onTap,
      mouseCursor: ocpt_theme.ocptClickableCursor,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.primary.withValues(alpha: ocpt_theme.ocptSelectedStateAlpha)
              : Colors.transparent,
          border: Border(
            left: BorderSide(
              color: isSelected ? theme.colorScheme.primary : Colors.transparent,
              width: ocptShotListTableSelectionBarWidth,
            ),
            bottom: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: ocptShotListTableGutterWidth,
                child: shot.needsCheck
                    ? Tooltip(
                        message: tr.shotListNeedsCheckTooltip,
                        child: Icon(
                          Icons.warning_amber_rounded,
                          size: 12,
                          color: ocptWarningColor(context),
                        ),
                      )
                    : null,
              ),
              for (var index = 0; index < columns.length; index++)
                Padding(
                  padding: const EdgeInsets.only(right: ocptShotListTableColumnGap),
                  child: SizedBox(
                    width: widths[index],
                    child: columns[index] == OcptShotListTableColumn.shot
                        ? Row(
                            children: [
                              Flexible(
                                child: _OcptShotListCellText(row: this, index: index),
                              ),
                              if (shot.isSoundOnly)
                                Tooltip(
                                  message: tr.shotListSoundOnlyTooltip,
                                  child: Padding(
                                    padding: const EdgeInsets.only(left: 2),
                                    child: Icon(
                                      Icons.mic_none_outlined,
                                      size: 12,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              if (shot.isMos)
                                Tooltip(
                                  message: tr.shotListMosTooltip,
                                  child: Padding(
                                    padding: const EdgeInsets.only(left: 2),
                                    child: Icon(
                                      Icons.mic_off_outlined,
                                      size: 12,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              OcptConflictRowMark(
                                tableName: 'shots',
                                rowId: shot.id,
                                mode: OcptWorkspaceMode.shotList,
                              ),
                            ],
                          )
                        : _OcptShotListCellText(row: this, index: index),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Get the text style of [column]'s cell for this shot: the shot code in the screenplay's
  /// fixed-pitch family, the difficulty warning-coloured once it reaches its threshold, the
  /// status in its own status colour, everything else the table's plain body style.
  TextStyle? _styleFor(BuildContext context, OcptShotListTableColumn column) {
    final theme = Theme.of(context);
    final baseStyle = theme.textTheme.bodySmall;

    return switch (column) {
      OcptShotListTableColumn.shot => baseStyle?.copyWith(
        fontFamily: ocptMonospaceFontFamily,
        fontWeight: FontWeight.w600,
      ),
      OcptShotListTableColumn.difficulty => baseStyle?.copyWith(
        fontWeight: FontWeight.w600,
        color: shot.averageDifficulty >= ocptShotListDifficultyWarningThreshold
            ? ocptWarningColor(context)
            : null,
      ),
      OcptShotListTableColumn.status => baseStyle?.copyWith(
        color: ocptShotStatusColor(context, shot.status),
      ),
      _ => baseStyle,
    };
  }
}

/// The text of one cell of an [OcptShotListRow], in the style of its column.
class _OcptShotListCellText extends StatelessWidget {
  /// The row the cell belongs to.
  final OcptShotListRow row;

  /// The index of the cell's column among the row's columns.
  final int index;

  /// Class constructor
  const _OcptShotListCellText({required this.row, required this.index});

  /// Build the cell text as a [Text].
  @override
  Widget build(BuildContext context) {
    final column = row.columns[index];

    return Text(
      column.valueFor(context, row.shot, row.sequenceHeading, row.placements),
      maxLines: column.wraps ? null : 1,
      overflow: column.wraps ? TextOverflow.clip : TextOverflow.ellipsis,
      softWrap: column.wraps,
      textAlign: column.alignment,
      style: row._styleFor(context, column),
    );
  }
}
