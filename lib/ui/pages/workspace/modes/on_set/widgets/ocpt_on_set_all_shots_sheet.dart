// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';

/// One shot of the "All shots" sheet: its id, its code, what kind of shot it is with its
/// description, where it stands, and whether it is the shot shown.
typedef OcptOnSetAllShotsRow = ({
  String shotId,
  String code,
  String description,
  String status,
  bool isShown,
});

/// The shots of one sequence, under its heading.
typedef OcptOnSetAllShotsSection = ({String heading, List<OcptOnSetAllShotsRow> rows});

/// A sequence the list can be narrowed to: its id and the words of its heading.
typedef OcptOnSetAllShotsSequence = ({String sceneId, String heading});

/// The full-height sheet listing every shot of the project, to look at another one.
///
/// A search field, two chips ("Shot only", on by default, and "Sequence ▾"), then the shots
/// grouped by sequence, one line each. Touching a shot asks to look at it. The sheet reads and
/// writes nothing: the search, the chips and the choice are the bloc's.
class OcptOnSetAllShotsSheet extends StatefulWidget {
  /// The text the search field starts with.
  final String initialQuery;

  /// Whether only the shots already shot are listed.
  final bool isShotOnly;

  /// The sequences the list can be narrowed to, in order.
  final List<OcptOnSetAllShotsSequence> sequences;

  /// The id of the sequence the list is narrowed to, or null for all.
  final String? selectedSceneId;

  /// The shots that match, grouped by sequence.
  final List<OcptOnSetAllShotsSection> sections;

  /// Called with the text typed.
  final ValueChanged<String> onQueryChanged;

  /// Called to switch the "Shot only" chip.
  final VoidCallback onShotOnlyToggled;

  /// Called with the id of the sequence chosen, or null for all.
  final ValueChanged<String?> onSequenceChosen;

  /// Called with the id of the shot touched.
  final ValueChanged<String> onShotSelected;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetAllShotsSheet({
    super.key,
    required this.initialQuery,
    required this.isShotOnly,
    required this.sequences,
    required this.selectedSceneId,
    required this.sections,
    required this.onQueryChanged,
    required this.onShotOnlyToggled,
    required this.onSequenceChosen,
    required this.onShotSelected,
    required this.onClosed,
  });

  /// Create the state holding the field's controller.
  @override
  State<OcptOnSetAllShotsSheet> createState() => _OcptOnSetAllShotsSheetState();
}

/// The state of [OcptOnSetAllShotsSheet]: the controller of the search field, seeded once.
class _OcptOnSetAllShotsSheetState extends State<OcptOnSetAllShotsSheet> {
  /// The sentinel the sequence menu answers for "all sequences", since a menu cannot answer null.
  static const _allSequences = "";

  /// The controller of the search field.
  late final TextEditingController _controller = TextEditingController(text: widget.initialQuery);

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final theme = Theme.of(context);
    final widget = this.widget;
    final chosen = [
      for (final sequence in widget.sequences)
        if (sequence.sceneId == widget.selectedSceneId) sequence,
    ];

    return Column(
      children: [
        OcptOnSetSheetHeader(title: tr.onSetAllShotsTitle, onClosed: widget.onClosed),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SizedBox(
            height: metrics.medium,
            child: TextField(
              controller: _controller,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: tr.onSetAllShotsSearchHint,
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: widget.onQueryChanged,
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: metrics.gap),
          child: Row(
            spacing: metrics.gap,
            children: [
              SizedBox(
                height: metrics.small,
                child: FilterChip(
                  visualDensity: ocptOnSetSmallDensity(metrics),
                  label: Text(tr.onSetAllShotsShotOnly, maxLines: 1),
                  selected: widget.isShotOnly,
                  onSelected: (_) => widget.onShotOnlyToggled(),
                ),
              ),
              Flexible(
                child: SizedBox(
                  height: metrics.small,
                  child: PopupMenuButton<String>(
                    tooltip: tr.onSetAllShotsSequenceChip,
                    onSelected: (value) =>
                        widget.onSequenceChosen(value == _allSequences ? null : value),
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: _allSequences,
                        child: Text(tr.onSetAllShotsAllSequences),
                      ),
                      for (final sequence in widget.sequences)
                        PopupMenuItem(value: sequence.sceneId, child: Text(sequence.heading)),
                    ],
                    child: Chip(
                      visualDensity: ocptOnSetSmallDensity(metrics),
                      label: Text(
                        chosen.isEmpty ? tr.onSetAllShotsSequenceChip : chosen.first.heading,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      avatar: const Icon(Icons.arrow_drop_down),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: widget.sections.isEmpty
              ? Center(
                  child: Text(
                    tr.onSetAllShotsEmpty,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView(
                  children: [
                    for (final section in widget.sections) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Text(section.heading, style: theme.textTheme.titleSmall),
                      ),
                      for (final row in section.rows)
                        _OcptOnSetAllShotsLine(row: row, onTapped: widget.onShotSelected),
                    ],
                  ],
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

/// One shot of the list, [OcptOnSetMetrics.medium] high: its code, its description and its status.
class _OcptOnSetAllShotsLine extends StatelessWidget {
  /// The shot.
  final OcptOnSetAllShotsRow row;

  /// Called with the id of the shot when the line is tapped.
  final ValueChanged<String> onTapped;

  /// Class constructor
  const _OcptOnSetAllShotsLine({required this.row, required this.onTapped});

  /// Build the line as a [ListTile] inside a [SizedBox] of one control height.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final typography = OcptOnSetTypography.of(context);

    return SizedBox(
      height: OcptOnSetMetrics.of(context).medium,
      child: ListTile(
        selected: row.isShown,
        onTap: () => onTapped(row.shotId),
        title: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: row.code, style: typography.listCode),
              if (row.description.isNotEmpty)
                TextSpan(
                  text: " · ${row.description}",
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Text(row.status),
      ),
    );
  }
}
