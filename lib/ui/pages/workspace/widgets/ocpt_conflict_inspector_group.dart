// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_wired_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_texts_cache.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The group a mode puts at the top of its inspector, or of a sheet, while the selected object has
/// open conflicts: an amber outlined box titled with their count, holding the same card as the
/// `Conflicts` tab for each, without the place (the object is right there).
///
/// It is **an ordinary child of the scrolling content** it is given: never pinned above an
/// `Expanded`, so it scrolls away with what it belongs to. It builds nothing when the object has
/// no open conflict. [columnName] narrows it to the conflicts about one column of the object.
/// With a [mode] it also holds the conflicts about what the object contains that the mode edits (a
/// shot's storyboard panels, a person's positions): the ones about an object that was deleted stay
/// in the `Conflicts` tab, where it can be restored.
class OcptConflictInspectorGroup extends StatefulWidget {
  /// The SQL name of the table of the object.
  final String tableName;

  /// The id of the object.
  final String rowId;

  /// The column, spelt as a stamp spells it, to look at, or null for the whole object.
  final String? columnName;

  /// The mode whose conflicts about what the object contains are held too, or null for the
  /// object's own alone.
  final OcptWorkspaceMode? mode;

  /// The empty space around the box, applied only while it is shown.
  final EdgeInsets outerPadding;

  /// Class constructor
  const OcptConflictInspectorGroup({
    super.key,
    required this.tableName,
    required this.rowId,
    this.columnName,
    this.mode,
    this.outerPadding = EdgeInsets.zero,
  });

  /// Create the [_OcptConflictInspectorGroupState] caching what the cards say.
  @override
  State<OcptConflictInspectorGroup> createState() => _OcptConflictInspectorGroupState();
}

/// The state of [OcptConflictInspectorGroup].
class _OcptConflictInspectorGroupState extends State<OcptConflictInspectorGroup> {
  /// What the cards say, read once per state of the conflicts.
  final OcptConflictTextsCache _texts = OcptConflictTextsCache();

  /// Build the group as a [Container] holding the cards, or nothing.
  @override
  Widget build(BuildContext context) => OcptConflictsBuilder(
    builder: (context, state) {
      final mode = widget.mode;
      final cards = mode == null || widget.columnName != null
          ? state.openFor(widget.tableName, widget.rowId, widget.columnName)
          : [
              for (final card in state.openWithin(widget.tableName, widget.rowId, mode: mode))
                // A deletion stays in the tab, where the object can be restored; an edit that met
                // a delete of an object that is live now (somebody brought it back) is here.
                if (!card.isEditVersusDelete || !card.head.isRowDeleted) card,
            ];
      if (cards.isEmpty) {
        return const SizedBox.shrink();
      }

      final tr = Tr.of(context);
      final theme = Theme.of(context);
      final texts = _texts.of(tr, state, Localizations.localeOf(context).toString());

      return Padding(
        padding: widget.outerPadding,
        child: SizedBox(
          width: double.infinity,
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              border: Border.all(color: ocptWarningColor(context)),
              borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusSmall),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  cards.any(
                        (card) => card.tableName != widget.tableName || card.rowId != widget.rowId,
                      )
                      ? tr.conflictInspectorGroupContainedTitle(cards.length)
                      : tr.conflictInspectorGroupObjectTitle(cards.length),
                  style: theme.textTheme.labelMedium?.copyWith(color: ocptWarningColor(context)),
                ),
                for (final card in cards) ...[
                  const SizedBox(height: 8),
                  OcptConflictFieldWiredCard(
                    card: card,
                    state: state,
                    texts: texts,
                    showsLocation: card.tableName != widget.tableName || card.rowId != widget.rowId,
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}
