// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict.dart';

/// One entry of the journal of what was overwritten automatically, as the group shows it: what
/// names the field, the line saying who overwrote what, and the way to take the value back.
class OcptConflictJournalLine {
  /// The entry.
  final OcptFieldConflict entry;

  /// The word for the field (`Lens`).
  final String field;

  /// What the entry says: `50 mm (Julie) replaced 35 mm`.
  final String sentence;

  /// Class constructor
  const OcptConflictJournalLine({required this.entry, required this.field, required this.sentence});
}

/// The entries of the journal about one object: a line each when there is one, or a header telling
/// how many fields were overwritten that opens them, so that a sync that overwrote dozens of values
/// of one object (a version restore) is one line of the journal rather than dozens.
///
/// An action is **withheld, not disabled**, when its callback is null: a read-only preview passes
/// none.
class OcptConflictJournalGroup extends StatefulWidget {
  /// What names the object (`Shot list › Scene 12 › Shot 12/1`).
  final String objectLabel;

  /// The entries about the object.
  final List<OcptConflictJournalLine> lines;

  /// Called with an entry to take its value back, or null to withhold the action.
  final ValueChanged<OcptFieldConflict>? onTakeBackRequested;

  /// Class constructor
  const OcptConflictJournalGroup({
    super.key,
    required this.objectLabel,
    required this.lines,
    this.onTakeBackRequested,
  });

  /// Create the [_OcptConflictJournalGroupState] holding whether the group is open.
  @override
  State<OcptConflictJournalGroup> createState() => _OcptConflictJournalGroupState();
}

/// The state of [OcptConflictJournalGroup].
class _OcptConflictJournalGroupState extends State<OcptConflictJournalGroup> {
  /// Whether the lines of a group of several are shown.
  bool _isOpen = false;

  /// Build the group as a [Card].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final lines = widget.lines;
    final isSingle = lines.length == 1;
    final title = isSingle
        ? '${widget.objectLabel} · ${lines.single.field}'
        : tr.conflictJournalGroupTitle(widget.objectLabel, lines.length);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: isSingle ? null : () => setState(() => _isOpen = !_isOpen),
              child: Row(
                children: [
                  Expanded(child: Text(title, style: theme.textTheme.labelSmall)),
                  if (!isSingle) Icon(_isOpen ? Icons.expand_less : Icons.expand_more, size: 18),
                ],
              ),
            ),
            if (isSingle || _isOpen)
              for (final line in lines)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          isSingle ? line.sentence : '${line.field} · ${line.sentence}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      if (widget.onTakeBackRequested != null)
                        TextButton(
                          onPressed: () => widget.onTakeBackRequested!(line.entry),
                          child: Text(tr.conflictActionTakeBack),
                        ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
