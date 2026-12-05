// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_tint.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_text_controller_sync.dart';

/// A dense, multi-line text field for a note (a day's own weather or crew note, a block's own
/// notes), following the same controller-sync idiom as `OcptBreakdownHeader`'s own search field:
/// [value] is the field's current authoritative value, and the internal controller is only reset
/// to it when [ownerId] changes (the inspector now shows a different day or block) or when [value]
/// genuinely differs from what the controller already holds, so the caret never jumps mid-typing.
///
/// Reads as plain, selectable text with no field chrome at all while [onChanged] is null (a
/// project version being previewed read-only).
class OcptScheduleNoteField extends StatefulWidget {
  /// The id of the day or block this field belongs to.
  final String ownerId;

  /// The field's current authoritative value.
  final String value;

  /// Called with the field's raw text on every keystroke, or null while withheld.
  final ValueChanged<String>? onChanged;

  /// The SQL name of the table of the row the field is a column of (its id is [ownerId]) and the
  /// column, spelt as a stamp spells it: what tints the field while a conflict is open about it.
  final (String tableName, String columnName) conflict;

  /// Class constructor
  const OcptScheduleNoteField({
    super.key,
    required this.ownerId,
    required this.value,
    required this.onChanged,
    required this.conflict,
  });

  /// Create the [OcptScheduleNoteFieldState] holding the state of the schedule note field.
  @override
  State<OcptScheduleNoteField> createState() => OcptScheduleNoteFieldState();
}

/// The state of [OcptScheduleNoteField]: owns the controller the class doc comment explains.
class OcptScheduleNoteFieldState extends State<OcptScheduleNoteField> {
  /// {@macro open_cine_prod_tools.fieldTextEditingController}
  late final TextEditingController _controller = TextEditingController(text: widget.value);

  /// The [OcptScheduleNoteField.ownerId] the controller was last synced against.
  late String _trackedOwnerId = widget.ownerId;

  /// Show the new note when the owner or its value differs from the text in the field.
  @override
  void didUpdateWidget(covariant OcptScheduleNoteField oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.ownerId != _trackedOwnerId) {
      _controller.text = widget.value;
      _trackedOwnerId = widget.ownerId;
    } else {
      ocptShowExternalText(_controller, widget.value);
    }
  }

  /// Build the schedule note field as a [TextField].
  @override
  Widget build(BuildContext context) {
    final onChanged = widget.onChanged;
    if (onChanged == null) {
      return SelectableText(
        widget.value.isEmpty ? "—" : widget.value,
        style: Theme.of(context).textTheme.bodySmall,
      );
    }

    return OcptConflictFieldTint(
      tableName: widget.conflict.$1,
      rowId: widget.ownerId,
      columnName: widget.conflict.$2,
      child: TextField(
        controller: _controller,
        onChanged: onChanged,
        maxLines: null,
        minLines: 2,
        style: Theme.of(context).textTheme.bodySmall,
        decoration: const InputDecoration(isDense: true),
      ),
    );
  }

  /// Dispose [_controller].
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
