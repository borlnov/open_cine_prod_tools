// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_tint.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// A part of a sheet of the production mode: its label, set as a field's, over its content.
///
/// While an open conflict is about [conflictField], the label and the inputs of the content take
/// the warning colour, and a content that is no input is outlined with it ([isOutlinedInConflict]).
class OcptProductionSheetSection extends StatelessWidget {
  /// The label, upper-cased for display, or null for a content that names itself.
  final String? label;

  /// The content under the label.
  final Widget child;

  /// The column of a row the section edits, spelt as a stamp spells it, or null for a section no
  /// conflict is about.
  final ({String tableName, String rowId, String columnName})? conflictField;

  /// Whether the content is outlined while in conflict, having no input border to colour.
  final bool isOutlinedInConflict;

  /// Class constructor
  const OcptProductionSheetSection({
    super.key,
    required this.label,
    required this.child,
    this.conflictField,
    this.isOutlinedInConflict = false,
  });

  /// Build the section as a [Column].
  @override
  Widget build(BuildContext context) => OcptConflictsBuilder(
    builder: (context, state) {
      final theme = Theme.of(context);
      final field = conflictField;
      final isInConflict =
          field != null && state.openFor(field.tableName, field.rowId, field.columnName).isNotEmpty;
      final warning = ocptWarningColor(context);
      final label = this.label;
      final content = isInConflict
          ? Theme(data: ocptConflictTintedTheme(theme, warning), child: child)
          : child;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (label != null) ...[
            Text(
              label.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: isInConflict ? warning : theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
          ],
          if (isInConflict && isOutlinedInConflict)
            DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                border: Border.all(color: warning),
                borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusSmall),
              ),
              child: content,
            )
          else
            content,
        ],
      );
    },
  );
}
