// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// One row an alert is about, as its card shows it: where it stands, who created it, the few
/// values that tell it from the others, and the way to bring it into view.
class OcptConsistencyCardRow {
  /// Where the row stands (`Resources › People › Anne Dupont`).
  final String place;

  /// Who created the row (`Added by Julie`), or null when nobody knows.
  final String? addedBy;

  /// The values that tell the row from the others, or null when it shows none.
  final String? details;

  /// Called to bring the row into view, or null when it has none.
  final VoidCallback? onViewRequested;

  /// Class constructor
  const OcptConsistencyCardRow({
    required this.place,
    this.addedBy,
    this.details,
    this.onViewRequested,
  });
}

/// The head of a consistency card: a neutral dot, then [text], which is the headline or the
/// sentence of the alert. The dot is neutral on purpose: an alert is not a conflict, which is
/// amber, and is never counted with one.
class OcptConsistencyCardHeadline extends StatelessWidget {
  /// What the alert says.
  final String text;

  /// Class constructor
  const OcptConsistencyCardHeadline({super.key, required this.text});

  /// Build the headline as a [Row].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurfaceVariant,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: theme.textTheme.labelMedium)),
      ],
    );
  }
}

/// The card of an alert about objects made twice: what the alert is (several objects seem to be
/// the same one), each row with its place, who created it and what tells it apart, a `View` for
/// each, and the two things a person may do: say it is no duplicate, which applies to everyone,
/// and, for roles only, merge them.
///
/// An action is **withheld, not disabled**, when its callback is null: a read-only preview passes
/// none for the two that write. The widget only asks, through its callbacks; the page owns the
/// confirmation of a merge.
class OcptConsistencyDuplicateCard extends StatelessWidget {
  /// The headline: `2 people seem to be the same person`.
  final String title;

  /// The rows the alert is about.
  final List<OcptConsistencyCardRow> rows;

  /// Called to merge the roles into one, or null to withhold the action.
  final VoidCallback? onMergeRequested;

  /// Called to say the rows are no duplicate, or null to withhold the action.
  final VoidCallback? onDismissRequested;

  /// Class constructor
  const OcptConsistencyDuplicateCard({
    super.key,
    required this.title,
    required this.rows,
    this.onMergeRequested,
    this.onDismissRequested,
  });

  /// Build the duplicate card as a [Card].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OcptConsistencyCardHeadline(text: title),
            const SizedBox(height: 8),
            for (final row in rows) OcptConsistencyCardRowTile(row: row),
            if (onMergeRequested != null || onDismissRequested != null) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (onMergeRequested != null)
                    FilledButton(
                      onPressed: onMergeRequested,
                      child: Text(tr.consistencyActionMerge),
                    ),
                  if (onDismissRequested != null)
                    OutlinedButton(
                      onPressed: onDismissRequested,
                      child: Text(tr.consistencyActionDismiss),
                    ),
                ],
              ),
            ],
            if (onDismissRequested != null) ...[
              const SizedBox(height: 6),
              Text(
                tr.consistencyDismissHint,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The card of an alert about a contradiction a merge left: one sentence in plain words naming the
/// values, and a `View` for the row it is about.
class OcptConsistencyContradictionCard extends StatelessWidget {
  /// What is contradictory, in one sentence.
  final String sentence;

  /// The row the alert is about.
  final OcptConsistencyCardRow row;

  /// Class constructor
  const OcptConsistencyContradictionCard({super.key, required this.sentence, required this.row});

  /// Build the contradiction card as a [Card].
  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OcptConsistencyCardHeadline(text: sentence),
          const SizedBox(height: 4),
          OcptConsistencyCardRowTile(row: row, showsPlace: false),
        ],
      ),
    ),
  );
}

/// One row of a consistency card: its place, its meta line and its `View`.
class OcptConsistencyCardRowTile extends StatelessWidget {
  /// The row to show.
  final OcptConsistencyCardRow row;

  /// Whether the place is written, rather than only the way to view the row: a contradiction says
  /// its place in its sentence.
  final bool showsPlace;

  /// Class constructor
  const OcptConsistencyCardRowTile({super.key, required this.row, this.showsPlace = true});

  /// Build the row as a [Row].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final meta = [?row.addedBy, ?row.details].join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showsPlace) Text(row.place, style: theme.textTheme.bodySmall),
                if (meta.isNotEmpty)
                  Text(
                    meta,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (row.onViewRequested != null)
            TextButton(onPressed: row.onViewRequested, child: Text(tr.consistencyActionView)),
        ],
      ),
    );
  }
}
