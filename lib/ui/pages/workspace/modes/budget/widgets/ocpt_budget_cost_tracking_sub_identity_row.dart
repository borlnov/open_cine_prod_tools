// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_cost_tracking_metrics.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_cost_tracking_sub_label.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_twisty.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_row_mark.dart';

/// The pinned pane's own generic sub-row: a quote line, a commitment, an entry or the muted "no
/// entry" hint — every one but the line one step smaller and muted, indented [depth] steps, a
/// twisty reserved only for a quote line. [builder] draws the row's own content (label, dot,
/// badge) — see [OcptBudgetCostTrackingSubLabel].
class OcptBudgetCostTrackingSubIdentityRow extends StatelessWidget {
  /// This row's own indentation, in steps from the account.
  final int depth;

  /// Whether the header's simplified/detailed switch currently reads simplified.
  final bool isSimplified;

  /// The `Poste` column's own width, computed by the table.
  final double accountWidth;

  /// Whether this row is the currently selected one.
  final bool isSelected;

  /// Whether this row prints one step smaller than a line row — every commitment, entry and hint
  /// row does; a line row does not.
  final bool isSmall;

  /// Whether this row has anything at all to expand onto — a quote line alone.
  final bool isExpandable;

  /// Whether this row is currently expanded.
  final bool isExpanded;

  /// Called when this row's own twisty is clicked, or null while it draws none.
  final VoidCallback? onTwistyTap;

  /// Called when this row is clicked, or null while it draws no selection at all (the hint row).
  final VoidCallback? onTap;

  /// Builds this row's own content.
  final WidgetBuilder builder;

  /// The SQL name of the table of the row's object, or null for a row of nothing a conflict can be
  /// about: with [conflictRowId], what marks the row while one is open.
  final String? conflictTableName;

  /// The id of the row's object.
  final String? conflictRowId;

  /// Class constructor
  const OcptBudgetCostTrackingSubIdentityRow({
    super.key,
    required this.depth,
    required this.isSimplified,
    required this.accountWidth,
    required this.isSelected,
    required this.isSmall,
    required this.isExpandable,
    required this.isExpanded,
    required this.onTwistyTap,
    required this.onTap,
    required this.builder,
    this.conflictTableName,
    this.conflictRowId,
  });

  /// Build the budget cost tracking sub identity row as a [SizedBox].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onTap = this.onTap;
    final tableName = conflictTableName;
    final rowId = conflictRowId;

    final content = SizedBox(
      width: accountWidth,
      child: Padding(
        padding: EdgeInsets.only(left: 12 + depth * ocptBudgetCostTrackingIndentStep, right: 8),
        child: Row(
          children: [
            if (isExpandable || !isSmall)
              OcptBudgetTwisty(
                width: ocptBudgetCostTrackingTwistyWidth,
                isExpandable: isExpandable,
                isExpanded: isExpanded,
                onTap: onTwistyTap,
                rowHeight: isSmall
                    ? ocptBudgetCostTrackingSubRowHeight
                    : ocptBudgetCostTrackingRowHeight,
              ),
            Expanded(child: builder(context)),
            if (tableName != null && rowId != null)
              OcptConflictRowMark(
                tableName: tableName,
                rowId: rowId,
                mode: OcptWorkspaceMode.budget,
              ),
          ],
        ),
      ),
    );

    return SizedBox(
      height: isSmall ? ocptBudgetCostTrackingSubRowHeight : ocptBudgetCostTrackingRowHeight,
      child: ColoredBox(
        color: isSelected
            ? theme.colorScheme.primary.withValues(alpha: ocpt_theme.ocptSelectedStateAlpha)
            : Colors.transparent,
        child: onTap == null
            ? Row(
                children: [
                  if (!isSimplified) const SizedBox(width: ocptBudgetCostTrackingNumberColumnWidth),
                  content,
                ],
              )
            : InkWell(
                onTap: onTap,
                mouseCursor: ocpt_theme.ocptClickableCursor,
                child: Row(
                  children: [
                    if (!isSimplified)
                      const SizedBox(width: ocptBudgetCostTrackingNumberColumnWidth),
                    content,
                  ],
                ),
              ),
      ),
    );
  }
}
