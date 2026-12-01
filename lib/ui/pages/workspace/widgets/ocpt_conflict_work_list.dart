// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// The work another person did inside an object that was deleted meanwhile, as a card of an edit
/// that met a delete tells it: one sentence in words (`Léa was adding or changing 2 shots and 1 set
/// in it`), which opens on the places of what was added, the first of them, with how many more
/// there are.
class OcptConflictWorkList extends StatefulWidget {
  /// The sentence saying what was done, by whom, and how much of each kind.
  final String summary;

  /// Where the first rows of the work are, one place each.
  final List<String> places;

  /// How many rows of the work [places] leaves out.
  final int moreCount;

  /// Class constructor
  const OcptConflictWorkList({
    super.key,
    required this.summary,
    required this.places,
    this.moreCount = 0,
  });

  /// Create the [_OcptConflictWorkListState] holding whether the places are shown.
  @override
  State<OcptConflictWorkList> createState() => _OcptConflictWorkListState();
}

/// The state of [OcptConflictWorkList].
class _OcptConflictWorkListState extends State<OcptConflictWorkList> {
  /// Whether the places are shown.
  bool _isOpen = false;

  /// Build the sentence, its toggle and, when open, the places.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.summary, style: theme.textTheme.bodySmall),
        if (widget.places.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _isOpen = !_isOpen),
              child: Text(_isOpen ? tr.conflictWorkHideWhere : tr.conflictWorkShowWhere),
            ),
          ),
        if (_isOpen) ...[
          for (final place in widget.places)
            Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 2),
              child: Text(
                place,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (widget.moreCount > 0)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(
                tr.conflictWorkMore(widget.moreCount),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ],
    );
  }
}
