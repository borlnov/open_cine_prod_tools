// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_tint.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_text_controller_sync.dart';

/// A slot card's own note field, drawn as a body-sized field that grows with what is typed into it:
/// [value] is the field's current authoritative value, and the internal controller is only reset to
/// it when it genuinely differs from what the controller already holds, so the caret never jumps
/// mid-typing.
class OcptScheduleSlotNoteField extends StatefulWidget {
  /// The field's current authoritative value.
  final String value;

  /// The hint shown while [value] is empty.
  final String hintText;

  /// Called with the field's raw text on every keystroke.
  final ValueChanged<String> onChanged;

  /// The SQL name of the table of the row the field is the `notes` column of, or null for a field
  /// no conflict can be about: with [conflictRowId], what tints the field while one is open.
  final String? conflictTableName;

  /// The id of the row the field is a column of.
  final String? conflictRowId;

  /// Class constructor
  const OcptScheduleSlotNoteField({
    super.key,
    required this.value,
    required this.hintText,
    required this.onChanged,
    this.conflictTableName,
    this.conflictRowId,
  });

  /// Create the [_OcptScheduleSlotNoteFieldState] holding the state of the schedule slot note
  /// field.
  @override
  State<OcptScheduleSlotNoteField> createState() => _OcptScheduleSlotNoteFieldState();
}

/// The state of [OcptScheduleSlotNoteField]: owns the controller the class doc comment explains.
class _OcptScheduleSlotNoteFieldState extends State<OcptScheduleSlotNoteField> {
  /// {@macro open_cine_prod_tools.fieldTextEditingController}
  late final TextEditingController _controller = TextEditingController(text: widget.value);

  /// Show the new value in [_controller] when it differs from the text already there.
  @override
  void didUpdateWidget(covariant OcptScheduleSlotNoteField oldWidget) {
    super.didUpdateWidget(oldWidget);
    ocptShowExternalText(_controller, widget.value);
  }

  /// Build the schedule slot note field as a [TextField].
  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: _controller,
      onChanged: widget.onChanged,
      maxLines: null,
      style: Theme.of(context).textTheme.bodySmall,
      decoration: InputDecoration(isDense: true, hintText: widget.hintText),
    );
    final tableName = widget.conflictTableName;
    final rowId = widget.conflictRowId;
    if (tableName == null || rowId == null) {
      return field;
    }

    return OcptConflictFieldTint(
      tableName: tableName,
      rowId: rowId,
      columnName: 'notes',
      child: field,
    );
  }

  /// Dispose [_controller].
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
