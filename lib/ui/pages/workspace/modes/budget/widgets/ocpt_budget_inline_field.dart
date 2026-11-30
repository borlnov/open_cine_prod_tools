// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_tint.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_text_controller_sync.dart';

/// One editable field, mirroring `OcptResourcesSheetField`'s own controller idiom without depending
/// on that mode's widget — unchanged from `OcptBudgetAccountInspector`'s own private field widget.
class OcptBudgetInlineField extends StatefulWidget {
  /// The field's label.
  final String label;

  /// The field's current authoritative value.
  final String value;

  /// The greyed placeholder shown while the field is empty, or null.
  final String? hintText;

  /// A helper sentence drawn under the field, standing whatever the field holds, or null — the
  /// account estimate-to-complete field's own sentence saying what typing a figure changes.
  final String? helperText;

  /// Chrome shown after the typed text, or null.
  final String? suffixText;

  /// Whether this field is written as several lines.
  final bool multiline;

  /// An inline error message, or null while the field's own value stands as typed. Never blocks nor
  /// reverts the typed value — it is drawn beside it, exactly the way a duplicate account code is
  /// signalled rather than blocked (`docs/architecture/budget.md`).
  final String? errorText;

  /// Called with the field's raw text on every keystroke, or null while it may not be written to.
  final ValueChanged<String>? onChanged;

  /// The SQL name of the table, the id of the row and the column (spelt as a stamp spells it) the
  /// field is, or null for a field no conflict can be about: what tints the field while one is
  /// open.
  final (String tableName, String rowId, String columnName)? conflict;

  /// Class constructor
  const OcptBudgetInlineField({
    super.key,
    required this.label,
    required this.value,
    this.hintText,
    this.helperText,
    this.suffixText,
    this.multiline = false,
    this.errorText,
    required this.onChanged,
    this.conflict,
  });

  /// Create the [_OcptBudgetInlineFieldState] holding the state of the budget inline field.
  @override
  State<OcptBudgetInlineField> createState() => _OcptBudgetInlineFieldState();
}

/// The state of [OcptBudgetInlineField]: owns the controller, kept in sync with the widget's own
/// authoritative value exactly as `OcptResourcesSheetField` keeps its own.
class _OcptBudgetInlineFieldState extends State<OcptBudgetInlineField> {
  /// The field's own text editing controller.
  late final TextEditingController _controller = TextEditingController(text: widget.value);

  /// Show the new value in [_controller] when it differs from the text already there.
  @override
  void didUpdateWidget(covariant OcptBudgetInlineField oldWidget) {
    super.didUpdateWidget(oldWidget);

    ocptShowExternalText(_controller, widget.value);
  }

  /// Build the budget inline field as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasError = widget.errorText != null;
    final conflict = widget.conflict;
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: hasError ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (conflict == null)
          Text(widget.label.toUpperCase(), style: labelStyle)
        else
          OcptConflictFieldLabel(
            tableName: conflict.$1,
            rowId: conflict.$2,
            columnName: conflict.$3,
            text: widget.label.toUpperCase(),
            style: labelStyle,
          ),
        const SizedBox(height: 4),
        _tinted(
          conflict,
          TextField(
            controller: _controller,
            readOnly: widget.onChanged == null,
            onChanged: widget.onChanged,
            maxLines: widget.multiline ? null : 1,
            minLines: widget.multiline ? 3 : 1,
            style: theme.textTheme.bodySmall,
            decoration: InputDecoration(
              isDense: true,
              hintText: widget.hintText,
              helperText: widget.helperText,
              helperMaxLines: 3,
              suffixText: widget.suffixText,
              errorText: widget.errorText,
            ),
          ),
        ),
      ],
    );
  }

  /// Get [field] tinted while an open conflict is about [conflict], or [field] itself.
  Widget _tinted((String tableName, String rowId, String columnName)? conflict, Widget field) =>
      conflict == null
      ? field
      : OcptConflictFieldTint(
          tableName: conflict.$1,
          rowId: conflict.$2,
          columnName: conflict.$3,
          child: field,
        );

  /// Dispose [_controller].
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
