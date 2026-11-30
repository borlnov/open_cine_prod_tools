// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The size of the dot.
const _ocptConflictRowMarkSize = 8.0;

/// The amber dot a row of a list carries while an open conflict is about it, with a tooltip
/// counting them; nothing at all otherwise.
///
/// It reads the workspace's conflicts through `OcptConflictsState.openFor`, an index worked out
/// once per state, so a row may ask on every build. [columnName] narrows it to the conflicts about
/// one column of the row.
class OcptConflictRowMark extends StatelessWidget {
  /// The SQL name of the table of the row.
  final String tableName;

  /// The id of the row.
  final String rowId;

  /// The column, spelt as a stamp spells it, to look at, or null for the whole row.
  final String? columnName;

  /// Class constructor
  const OcptConflictRowMark({
    super.key,
    required this.tableName,
    required this.rowId,
    this.columnName,
  });

  /// Build the mark as a [Tooltip] around a dot, or nothing.
  @override
  Widget build(BuildContext context) => OcptConflictsBuilder(
    builder: (context, state) {
      final count = state.openFor(tableName, rowId, columnName).length;
      if (count == 0) {
        return const SizedBox.shrink();
      }

      return Tooltip(
        message: Tr.of(context).conflictRowMarkTooltip(count),
        child: Container(
          width: _ocptConflictRowMarkSize,
          height: _ocptConflictRowMarkSize,
          decoration: BoxDecoration(color: ocptWarningColor(context), shape: BoxShape.circle),
        ),
      );
    },
  );
}
