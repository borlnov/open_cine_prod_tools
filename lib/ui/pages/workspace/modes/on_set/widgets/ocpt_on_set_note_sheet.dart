// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_continuity_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';

/// The sheet writing a continuity note, or editing one.
///
/// Two segments say what the note is about (the shot shown, the whole sequence), eight buttons
/// choose its topic, chips name the character it is about, and the field types it, proposing the
/// texts of earlier notes. A new note is written by "Save"; a note being edited is written as it
/// changes, so the button is only "Done", and the sheet may offer to delete it. The sheet only
/// asks: it writes nothing, and every callback is the bloc's.
class OcptOnSetNoteSheet extends StatefulWidget {
  /// The title of the sheet.
  final String title;

  /// The words of the segment naming the shot shown (`This shot (2/3)`), or null when the note
  /// cannot be about a shot, which leaves the sequence as the only choice.
  final String? shotSegmentLabel;

  /// Whether the note is about the whole sequence.
  final bool isWholeSequence;

  /// The topic of the note.
  final OcptOnSetTopic topic;

  /// The characters of the sequence the note can name.
  final List<OcptOnSetContinuityChip> characters;

  /// The id of the character the note names, or null.
  final String? roleId;

  /// The text the field starts with.
  final String initialBody;

  /// Whether the sheet edits a note that exists, which is written as it changes.
  final bool isEditing;

  /// Get the texts of earlier notes that the typed text proposes.
  final List<String> Function(String query) proposalsFor;

  /// Called with whether the note is about the whole sequence.
  final ValueChanged<bool> onScopeChanged;

  /// Called with the topic chosen.
  final ValueChanged<OcptOnSetTopic> onTopicChanged;

  /// Called with the id of the character chosen, or null for none.
  final ValueChanged<String?> onRoleChanged;

  /// Called with the text as it is typed.
  final ValueChanged<String> onBodyChanged;

  /// Called to write the new note, or to finish editing one.
  final VoidCallback onSaved;

  /// Called to ask whether the note is to be deleted, or null to withhold the button.
  final VoidCallback? onDeleteRequested;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetNoteSheet({
    super.key,
    required this.title,
    required this.shotSegmentLabel,
    required this.isWholeSequence,
    required this.topic,
    required this.characters,
    required this.roleId,
    required this.initialBody,
    required this.isEditing,
    required this.proposalsFor,
    required this.onScopeChanged,
    required this.onTopicChanged,
    required this.onRoleChanged,
    required this.onBodyChanged,
    required this.onSaved,
    required this.onDeleteRequested,
    required this.onClosed,
  });

  /// Create the state holding the field's controller.
  @override
  State<OcptOnSetNoteSheet> createState() => _OcptOnSetNoteSheetState();
}

/// The state of [OcptOnSetNoteSheet]: the controller of the field typing the note, seeded once.
class _OcptOnSetNoteSheetState extends State<OcptOnSetNoteSheet> {
  /// The controller of the field.
  late final TextEditingController _controller = TextEditingController(text: widget.initialBody);

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final theme = Theme.of(context);
    final widget = this.widget;
    final typed = _controller.text;
    final proposals = typed.trim().isEmpty ? const <String>[] : widget.proposalsFor(typed);
    final isSavable = widget.isEditing || typed.trim().isNotEmpty;

    return Column(
      children: [
        OcptOnSetSheetHeader(title: widget.title, onClosed: widget.onClosed),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              if (widget.shotSegmentLabel != null)
                SizedBox(
                  height: metrics.small,
                  child: SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(widget.shotSegmentLabel!, maxLines: 1),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text(tr.onSetNoteScopeSequence, maxLines: 1),
                      ),
                    ],
                    selected: {widget.isWholeSequence},
                    onSelectionChanged: (selection) => widget.onScopeChanged(selection.first),
                  ),
                ),
              SizedBox(height: metrics.gap),
              Wrap(
                spacing: metrics.gap,
                runSpacing: metrics.gap,
                children: [
                  for (final topic in OcptOnSetTopic.values)
                    _OcptOnSetTopicButton(
                      topic: topic,
                      isSelected: topic == widget.topic,
                      onPressed: () => widget.onTopicChanged(topic),
                    ),
                ],
              ),
              if (widget.characters.isNotEmpty) ...[
                SizedBox(height: metrics.gap),
                Wrap(
                  spacing: metrics.gap,
                  runSpacing: metrics.gap,
                  children: [
                    for (final character in widget.characters)
                      SizedBox(
                        height: metrics.small,
                        child: ChoiceChip(
                          visualDensity: ocptOnSetSmallDensity(metrics),
                          label: Text(character.name, maxLines: 1),
                          selected: widget.roleId == character.roleId,
                          showCheckmark: false,
                          onSelected: (isSelected) =>
                              widget.onRoleChanged(isSelected ? character.roleId : null),
                        ),
                      ),
                  ],
                ),
              ],
              SizedBox(height: metrics.gap),
              TextField(
                controller: _controller,
                minLines: 2,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(hintText: tr.onSetNoteBodyHint),
                onChanged: (text) {
                  setState(() {});
                  widget.onBodyChanged(text);
                },
              ),
              for (final proposal in proposals)
                SizedBox(
                  height: metrics.medium,
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.history, color: theme.colorScheme.onSurfaceVariant),
                    title: Text(proposal, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () {
                      _controller.value = TextEditingValue(
                        text: proposal,
                        selection: TextSelection.collapsed(offset: proposal.length),
                      );
                      setState(() {});
                      widget.onBodyChanged(proposal);
                    },
                  ),
                ),
              SizedBox(height: metrics.gap),
            ],
          ),
        ),
        SizedBox(
          height: metrics.large + 2 * metrics.gap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: metrics.gap),
            child: Row(
              spacing: metrics.gap,
              children: [
                if (widget.onDeleteRequested != null)
                  SizedBox(
                    height: metrics.medium,
                    child: OutlinedButton(
                      onPressed: widget.onDeleteRequested,
                      child: Text(tr.onSetNoteDelete, maxLines: 1),
                    ),
                  ),
                Expanded(
                  child: FilledButton(
                    style: ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context)),
                    onPressed: isSavable ? widget.onSaved : null,
                    child: Text(
                      widget.isEditing ? tr.onSetNoteDone : tr.onSetNoteSave,
                      style: ocptOnSetBoldLabel,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Release the controller.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

/// A topic of the note: a button [OcptOnSetMetrics.large] high, half the width of the sheet.
class _OcptOnSetTopicButton extends StatelessWidget {
  /// The topic.
  final OcptOnSetTopic topic;

  /// Whether it is the topic of the note.
  final bool isSelected;

  /// Called when the button is pressed.
  final VoidCallback onPressed;

  /// Class constructor
  const _OcptOnSetTopicButton({
    required this.topic,
    required this.isSelected,
    required this.onPressed,
  });

  /// Build the button, half the width of the sheet less the space between two.
  @override
  Widget build(BuildContext context) {
    final metrics = OcptOnSetMetrics.of(context);
    final theme = Theme.of(context);
    final label = Text(
      ocptOnSetTopicLabel(Tr.of(context), topic),
      maxLines: 2,
      textAlign: TextAlign.center,
    );
    final width = (MediaQuery.sizeOf(context).width.clamp(0, 480) - 24 - metrics.gap) / 2;

    return SizedBox(
      width: width,
      height: metrics.large,
      child: isSelected
          ? FilledButton(
              style: ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context)),
              onPressed: onPressed,
              child: label,
            )
          : OutlinedButton(
              style: ocptOnSetLargeButtonStyle(
                metrics,
                OcptOnSetTypography.of(context),
              ).copyWith(foregroundColor: WidgetStatePropertyAll(theme.colorScheme.onSurface)),
              onPressed: onPressed,
              child: label,
            ),
    );
  }
}
