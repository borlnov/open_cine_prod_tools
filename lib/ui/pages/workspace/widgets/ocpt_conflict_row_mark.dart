// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The size of the dot.
const _ocptConflictRowMarkSize = 8.0;

/// The amber dot a row of a list carries while an open conflict is about it, with a tooltip
/// counting them; nothing at all otherwise.
///
/// It reads the workspace's conflicts through `OcptConflictsState.openFor`, an index worked out
/// once per state, so a row may ask on every build. [columnName] narrows it to the conflicts about
/// one column of the row. A row that shows a container passes [mode], the mode it is shown in: the
/// mark then also counts the conflicts about what the object holds that this mode edits, the one
/// about a deleted object included, since nothing else in a list can carry it.
class OcptConflictRowMark extends StatelessWidget {
  /// The SQL name of the table of the row.
  final String tableName;

  /// The id of the row.
  final String rowId;

  /// The column, spelt as a stamp spells it, to look at, or null for the whole row.
  final String? columnName;

  /// The mode whose conflicts about what the object holds are counted too, or null to count only
  /// the ones about the object itself.
  final OcptWorkspaceMode? mode;

  /// The empty space left before the dot when there is one, so that a row carries no gap while it
  /// has nothing to mark.
  final double leadingGap;

  /// Class constructor
  const OcptConflictRowMark({
    super.key,
    required this.tableName,
    required this.rowId,
    this.columnName,
    this.mode,
    this.leadingGap = 6,
  });

  /// Build the mark as a [Tooltip] around a dot, or nothing.
  @override
  Widget build(BuildContext context) => OcptConflictsBuilder(
    builder: (context, state) {
      final count = ocptConflictMarkCount(state, tableName, rowId, columnName, mode);
      if (count == 0) {
        return const SizedBox.shrink();
      }

      return Padding(
        padding: EdgeInsets.only(left: leadingGap),
        child: Tooltip(
          message: Tr.of(context).conflictRowMarkTooltip(count),
          child: Container(
            width: _ocptConflictRowMarkSize,
            height: _ocptConflictRowMarkSize,
            decoration: BoxDecoration(color: ocptWarningColor(context), shape: BoxShape.circle),
          ),
        ),
      );
    },
  );
}

/// Get how many open conflicts a row of the object [rowId] of [tableName] is marked with: the ones
/// about the object ([columnName] narrowing them), and, when [mode] is given, the ones about what
/// it holds that the mode edits, the ones about a deleted object included.
int ocptConflictMarkCount(
  OcptConflictsState state,
  String tableName,
  String rowId,
  String? columnName,
  OcptWorkspaceMode? mode,
) {
  if (mode == null || columnName != null) {
    return state.openFor(tableName, rowId, columnName).length;
  }

  return state.openWithin(tableName, rowId, mode: mode).length;
}
