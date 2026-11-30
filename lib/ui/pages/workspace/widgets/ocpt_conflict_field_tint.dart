// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// Tint the label and the border of the text field below it with the warning colour while an open
/// conflict is about the column [columnName] of the object [rowId] of [tableName].
///
/// It only restyles the input decoration of its subtree (and never rebuilds it by itself on a
/// keystroke: it reads the conflicts, not the text), so a field keeps its focus and its caret. With
/// no conflict, or with no conflicts bloc above it, it builds [child] as it is.
class OcptConflictFieldTint extends StatelessWidget {
  /// The SQL name of the table of the object.
  final String tableName;

  /// The id of the object.
  final String rowId;

  /// The column, spelt as a stamp spells it.
  final String columnName;

  /// The field to tint.
  final Widget child;

  /// Class constructor
  const OcptConflictFieldTint({
    super.key,
    required this.tableName,
    required this.rowId,
    required this.columnName,
    required this.child,
  });

  /// Build [child], under a themed copy of its input decoration when the field is in conflict.
  @override
  Widget build(BuildContext context) => OcptConflictsBuilder(
    builder: (context, state) {
      if (state.openFor(tableName, rowId, columnName).isEmpty) {
        return child;
      }

      return Theme(
        data: ocptConflictTintedTheme(Theme.of(context), ocptWarningColor(context)),
        child: child,
      );
    },
  );
}

/// Get [theme] with the label and the borders of its inputs in [color], the way a field in
/// conflict is drawn.
ThemeData ocptConflictTintedTheme(ThemeData theme, Color color) {
  final inputs = theme.inputDecorationTheme;
  InputBorder? tinted(InputBorder? border) =>
      border?.copyWith(borderSide: border.borderSide.copyWith(color: color));

  return theme.copyWith(
    inputDecorationTheme: inputs.copyWith(
      labelStyle: (inputs.labelStyle ?? theme.textTheme.bodyMedium)?.copyWith(color: color),
      floatingLabelStyle: (inputs.floatingLabelStyle ?? inputs.labelStyle)?.copyWith(color: color),
      border: tinted(inputs.border),
      enabledBorder: tinted(inputs.enabledBorder ?? inputs.border),
      focusedBorder: tinted(inputs.focusedBorder ?? inputs.border),
    ),
  );
}

/// The label [text] of a field in [style], in the warning colour while an open conflict is about
/// the column [columnName] of the object [rowId] of [tableName]: the label of a field whose box is
/// tinted by an [OcptConflictFieldTint] and that draws its label apart from the input.
class OcptConflictFieldLabel extends StatelessWidget {
  /// The SQL name of the table of the object.
  final String tableName;

  /// The id of the object.
  final String rowId;

  /// The column, spelt as a stamp spells it.
  final String columnName;

  /// The words of the label.
  final String text;

  /// The style of the label when there is no conflict.
  final TextStyle? style;

  /// Class constructor
  const OcptConflictFieldLabel({
    super.key,
    required this.tableName,
    required this.rowId,
    required this.columnName,
    required this.text,
    this.style,
  });

  /// Build the label as a [Text].
  @override
  Widget build(BuildContext context) => OcptConflictsBuilder(
    builder: (context, state) => Text(
      text,
      style: state.openFor(tableName, rowId, columnName).isEmpty
          ? style
          : style?.copyWith(color: ocptWarningColor(context)),
    ),
  );
}
