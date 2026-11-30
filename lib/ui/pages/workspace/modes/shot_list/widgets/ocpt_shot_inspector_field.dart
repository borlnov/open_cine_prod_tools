// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_tint.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_text_controller_sync.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The number of lines a [OcptShotInspectorField.multiline] field is tall before it grows with
/// what is typed into it.
const int _multilineMinLines = 4;

/// One editable field row of the shot inspector: an uppercase, `onSurfaceVariant` label over a
/// themed text field, following the same visual idiom as the screenplay editor's own read-only
/// dock fields (a rounded, filled box) without being the same widget — the two production modes
/// stay independent of one another.
///
/// A field with a non-empty [suggestions] list shows an autocomplete overlay that
/// filters as the user types: a convenience over the project's own vocabulary, never a closed
/// list — typing a brand-new value always stays possible. A [multiline] field keeps its
/// suggestions, since the fields written as several lines (Framing & composition, Camera move,
/// Sound) are exactly the ones whose first words are worth reusing across a project. Built on
/// [RawAutocomplete] with an explicit [TextEditingController]/[FocusNode] of this widget's own
/// (rather than letting [RawAutocomplete] create its own internal ones, which would fight the
/// caret on every rebuild), so keeps the caret and the autocomplete overlay perfectly in step with
/// the shot list bloc's own debounce.
///
/// A field whose value has a grammar of its own (the estimated duration's `mm:ss`) additionally
/// gets [inputFormatters] keeping the characters that grammar has no room for out, a [hintText]
/// stating it while the field is empty, and an [errorText] its caller computes from what was
/// typed: this widget stays a plain text box and never reads a value it is bound to.
///
/// [value] is the field's current authoritative value — a pending edit still sitting in the
/// bloc's debounce, or the shot's own stored value otherwise. The internal controller is only
/// ever reset to it when [shotId] changes (the inspector now shows a different shot) or when
/// [value] genuinely differs from what the controller already holds (an edit landed, or a reload
/// changed the underlying data): a rebuild that changes for an unrelated reason (another field's
/// pending edit, a dock resize) never touches the controller, so the caret never jumps mid-typing.
class OcptShotInspectorField extends StatefulWidget {
  /// The id of the shot this field belongs to, used only to detect a shot switch (see the class
  /// doc comment).
  final String shotId;

  /// The field's label, upper-cased for display. An empty label renders no label row at all: the
  /// Director's notes and Location scouting sections use their own section title as the field's
  /// label and would otherwise show it twice.
  final String label;

  /// The field's current authoritative value, raw (not formatted for read-only display): an
  /// empty string for a missing value, never `ocptShotListEmptyValue`.
  final String value;

  /// The project-wide suggestions to filter as the user types, or null/empty for a field with
  /// none: only the free-text fields the service has a `distinct` query for ever get one.
  final List<String>? suggestions;

  /// Whether this field is written as several lines (Framing & composition, Camera move, Sound,
  /// Director's notes, Location scouting) instead of being a single line.
  final bool multiline;

  /// The greyed placeholder shown while the field is empty, or null for a field whose label says
  /// everything there is to say: the estimated duration's `mm:ss` is the only one so far.
  final String? hintText;

  /// The error shown under the field, or null while what it holds is fine. Computed by the caller
  /// (which is the one that knows how to read the field's own grammar) rather than by this widget,
  /// which stays a plain text box whatever it is bound to.
  final String? errorText;

  /// The formatters restricting what the field accepts, or null for a field taking any text at
  /// all: the estimated duration allows nothing but digits and its `:` separator, so a wrong
  /// character can never even be typed and [errorText] is only ever about the shape of what was.
  final List<TextInputFormatter>? inputFormatters;

  /// The width of the text box itself, or null for one filling the dock's width as every field
  /// does by default: a field whose values are only ever a couple of characters long (the shot
  /// size's abbreviation) says so by being that wide. The label above it keeps the full width
  /// whatever this holds, so a narrow box never wraps its own label.
  final double? fieldWidth;

  /// Called with the field's raw text on every keystroke, and when a suggestion is picked, or null
  /// while the field may not be written to (a project version being previewed read-only): it then
  /// reads its value out — selectable, so it can still be copied — with no autocomplete overlay of
  /// its own, since there is nothing left to complete.
  final ValueChanged<String>? onChanged;

  /// The SQL name of the table of the row the field is a column of (its id is [shotId]), or null
  /// for a field no conflict can be about: with [conflictColumnName], what tints the field while
  /// one is open.
  final String? conflictTableName;

  /// The column of the field, spelt as a stamp spells it, or null.
  final String? conflictColumnName;

  /// Class constructor
  const OcptShotInspectorField({
    super.key,
    required this.shotId,
    required this.label,
    required this.value,
    this.suggestions,
    this.multiline = false,
    this.hintText,
    this.errorText,
    this.inputFormatters,
    this.fieldWidth,
    required this.onChanged,
    this.conflictTableName,
    this.conflictColumnName,
  });

  /// Create the [_OcptShotInspectorFieldState] holding the state of the shot inspector field.
  @override
  State<OcptShotInspectorField> createState() => _OcptShotInspectorFieldState();
}

/// The state of [OcptShotInspectorField]: owns the controller and focus node the class doc
/// comment explains the reasoning for.
class _OcptShotInspectorFieldState extends State<OcptShotInspectorField> {
  /// {@macro open_cine_prod_tools.fieldTextEditingController}
  late final TextEditingController _controller = TextEditingController(text: widget.value);

  /// The field's own focus node, so [RawAutocomplete] never has to create (and therefore churn) one
  /// of its own across rebuilds.
  late final FocusNode _focusNode = FocusNode();

  /// The [OcptShotInspectorField.shotId] the controller was last synced against, so a shot switch
  /// is detected even when the two shots happen to share the same field value.
  late String _trackedShotId = widget.shotId;

  /// Show the new value when the shot or its value differs from the text in the field.
  @override
  void didUpdateWidget(covariant OcptShotInspectorField oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.shotId != _trackedShotId) {
      _controller.text = widget.value;
      _trackedShotId = widget.shotId;
    } else {
      // A value changed elsewhere (a decision, a merge) lands without moving the caret.
      ocptShowExternalText(_controller, widget.value);
    }
  }

  /// Build the shot inspector field as a [Padding].
  @override
  Widget build(BuildContext context) {
    final tableName = widget.conflictTableName;
    final columnName = widget.conflictColumnName;
    if (tableName == null || columnName == null) {
      return _buildField(context, isInConflict: false);
    }

    return OcptConflictsBuilder(
      builder: (context, state) => _buildField(
        context,
        isInConflict: state.openFor(tableName, widget.shotId, columnName).isNotEmpty,
      ),
    );
  }

  /// Build the field as a [Padding], tinted when [isInConflict].
  Widget _buildField(BuildContext context, {required bool isInConflict}) {
    final warning = ocptWarningColor(context);
    final theme = isInConflict
        ? ocptConflictTintedTheme(Theme.of(context), warning)
        : Theme.of(context);
    final label = widget.label;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label.isNotEmpty) ...[
            Text(
              label.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: isInConflict ? warning : theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
          ],
          Theme(
            data: theme,
            child: _OcptShotInspectorFieldInput(
              field: widget,
              controller: _controller,
              focusNode: _focusNode,
            ),
          ),
        ],
      ),
    );
  }

  /// Dispose [_controller] and [_focusNode].
  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }
}

/// The input of an [OcptShotInspectorField], kept to its [OcptShotInspectorField.fieldWidth] and
/// aligned to the left of the panel when the caller asked for a narrow box, left to fill the dock's
/// width otherwise.
///
/// It is given the controller and the focus node by the field's state, which owns them: this
/// widget rebuilding never touches either.
class _OcptShotInspectorFieldInput extends StatelessWidget {
  /// The field whose input this draws.
  final OcptShotInspectorField field;

  /// The field's own text editing controller.
  final TextEditingController controller;

  /// The field's own focus node.
  final FocusNode focusNode;

  /// Class constructor
  const _OcptShotInspectorFieldInput({
    required this.field,
    required this.controller,
    required this.focusNode,
  });

  /// Build the shot inspector field input as an [Align].
  @override
  Widget build(BuildContext context) {
    final fieldWidth = field.fieldWidth;
    final input = _OcptShotInspectorFieldSuggesting(
      field: field,
      controller: controller,
      focusNode: focusNode,
    );
    if (fieldWidth == null) {
      return input;
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(width: fieldWidth, child: input),
    );
  }
}

/// The field itself: a plain [TextField] when there is nothing to suggest (or nothing to type at
/// all), or one bound through [RawAutocomplete] otherwise.
class _OcptShotInspectorFieldSuggesting extends StatelessWidget {
  /// The field whose input this draws.
  final OcptShotInspectorField field;

  /// The field's own text editing controller.
  final TextEditingController controller;

  /// The field's own focus node.
  final FocusNode focusNode;

  /// Class constructor
  const _OcptShotInspectorFieldSuggesting({
    required this.field,
    required this.controller,
    required this.focusNode,
  });

  /// Build the shot inspector field suggesting as a [RawAutocomplete].
  @override
  Widget build(BuildContext context) {
    final suggestions = field.suggestions;
    final onChanged = field.onChanged;
    if (onChanged == null || suggestions == null || suggestions.isEmpty) {
      return _OcptShotInspectorFieldText(
        field: field,
        controller: controller,
        focusNode: focusNode,
      );
    }

    return RawAutocomplete<String>(
      textEditingController: controller,
      focusNode: focusNode,
      optionsBuilder: (textEditingValue) {
        final query = textEditingValue.text.trim().toLowerCase();
        if (query.isEmpty) {
          return const Iterable<String>.empty();
        }
        return suggestions.where((option) => option.toLowerCase().contains(query));
      },
      onSelected: onChanged,
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) =>
          _OcptShotInspectorFieldText(field: field, controller: controller, focusNode: focusNode),
      optionsViewBuilder: (context, onSelected, options) =>
          _OcptShotInspectorFieldOptions(options: options, onSelected: onSelected),
    );
  }
}

/// The text field itself, given the controller and focus node to bind it to: the field's own ones
/// when there is nothing to suggest, the very same ones handed back by [RawAutocomplete] otherwise
/// (it is given them, see [OcptShotInspectorField]'s class doc comment).
///
/// A [OcptShotInspectorField.multiline] field grows from [_multilineMinLines] lines upwards
/// instead of scrolling a single line sideways, which is what makes the fields written as a
/// sentence readable in a dock this narrow.
class _OcptShotInspectorFieldText extends StatelessWidget {
  /// The field whose text field this draws.
  final OcptShotInspectorField field;

  /// The controller to bind the text field to.
  final TextEditingController controller;

  /// The focus node to bind the text field to.
  final FocusNode focusNode;

  /// Class constructor
  const _OcptShotInspectorFieldText({
    required this.field,
    required this.controller,
    required this.focusNode,
  });

  /// Build the shot inspector field text as a [TextField].
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    focusNode: focusNode,
    readOnly: field.onChanged == null,
    onChanged: field.onChanged,
    maxLines: field.multiline ? null : 1,
    minLines: field.multiline ? _multilineMinLines : 1,
    style: Theme.of(context).textTheme.bodySmall,
    inputFormatters: field.inputFormatters,
    decoration: InputDecoration(
      isDense: true,
      hintText: field.hintText,
      errorText: field.errorText,
    ),
  );
}

/// The autocomplete overlay [OcptShotInspectorField] shows under a field while it has suggestions
/// worth showing: a themed surface matching the app's popup menus, rather than
/// [RawAutocomplete]'s own unstyled default.
class _OcptShotInspectorFieldOptions extends StatelessWidget {
  /// The suggestions currently matching what was typed, in the order [RawAutocomplete] resolved
  /// them.
  final Iterable<String> options;

  /// Called with the option picked.
  final ValueChanged<String> onSelected;

  /// Class constructor
  const _OcptShotInspectorFieldOptions({required this.options, required this.onSelected});

  /// Build the shot inspector field options as an [Align].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final optionList = options.toList();

    return Align(
      alignment: Alignment.topLeft,
      child: Material(
        elevation: 3,
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusMedium),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280, maxHeight: 220),
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 6),
            shrinkWrap: true,
            itemCount: optionList.length,
            itemBuilder: (context, index) {
              final option = optionList[index];

              return InkWell(
                onTap: () => onSelected(option),
                mouseCursor: ocpt_theme.ocptClickableCursor,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Text(option, style: theme.textTheme.bodySmall),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
