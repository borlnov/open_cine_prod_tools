// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_conflict_group.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict_card.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_resolved_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_texts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_wired_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_journal_group.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_resolved_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_texts_cache.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_wired_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_view_switch.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_view_switch_segment.dart';

/// The `Conflicts` tab every mode's right dock hosts: the open conflicts of the mode (or of every
/// mode, through the scope toggle), each as a card with its actions, the conflicts decided in the
/// last thirty days in a collapsed section underneath, and the values that were overwritten
/// automatically in another one, with a way to take each back.
///
/// The one panel and the one bloc (`OcptConflictsBloc`) are shared by the six modes; [mode] says
/// which one hosts it. [onGoToRequested] is that mode's way of scrolling to a passage of the
/// screenplay, [onGoToObjectRequested] its way of selecting an object a conflict is about; a
/// conflict of another mode is reached by switching to it. A conflict about an object that no mode
/// edits is listed under the scope of every mode only.
///
/// The list is lazy: what it holds is flattened once per state of the conflicts and per opening of
/// a section, and a card is built only when it scrolls into view.
class OcptConflictsPanel extends StatefulWidget {
  /// The mode whose dock hosts this panel.
  final OcptWorkspaceMode mode;

  /// Called with a card of [mode] to bring its passage into view, or null when the mode has no
  /// such way.
  final ValueChanged<OcptConflictGroup>? onGoToRequested;

  /// Called with an object of [mode] to select it, or null when the mode has no such way yet: the
  /// panel then asks the workspace to switch to the mode, which opens on its own default.
  final ValueChanged<OcptConflictGoToRequest>? onGoToObjectRequested;

  /// Class constructor
  const OcptConflictsPanel({
    super.key,
    required this.mode,
    this.onGoToRequested,
    this.onGoToObjectRequested,
  });

  /// Create the [_OcptConflictsPanelState] holding the open sections and what was flattened.
  @override
  State<OcptConflictsPanel> createState() => _OcptConflictsPanelState();
}

/// A line of the flattened list of the panel.
sealed class _OcptPanelItem {
  /// Class constructor
  const _OcptPanelItem();
}

/// The scope toggle.
class _OcptScopeItem extends _OcptPanelItem {
  /// Class constructor
  const _OcptScopeItem();
}

/// The text saying there is nothing to decide.
class _OcptEmptyItem extends _OcptPanelItem {
  /// Class constructor
  const _OcptEmptyItem();
}

/// An open card about a passage of the screenplay.
class _OcptGroupItem extends _OcptPanelItem {
  /// The card.
  final OcptConflictGroup group;

  /// Class constructor
  const _OcptGroupItem(this.group);
}

/// An open card about a value or an object.
class _OcptFieldItem extends _OcptPanelItem {
  /// The card.
  final OcptFieldConflictCard card;

  /// Class constructor
  const _OcptFieldItem(this.card);
}

/// The heading of a collapsible section.
class _OcptSectionItem extends _OcptPanelItem {
  /// Whether this is the journal rather than the decided conflicts.
  final bool isJournal;

  /// How many entries the section holds.
  final int count;

  /// Whether the section is open.
  final bool isOpen;

  /// Class constructor
  const _OcptSectionItem({required this.isJournal, required this.count, required this.isOpen});
}

/// A decided card about a passage of the screenplay.
class _OcptResolvedGroupItem extends _OcptPanelItem {
  /// The card.
  final OcptConflictGroup group;

  /// Class constructor
  const _OcptResolvedGroupItem(this.group);
}

/// A decided card about a value or an object.
class _OcptResolvedFieldItem extends _OcptPanelItem {
  /// The card.
  final OcptFieldConflictCard card;

  /// Class constructor
  const _OcptResolvedFieldItem(this.card);
}

/// The entries of the journal about one object.
class _OcptJournalItem extends _OcptPanelItem {
  /// The entries, the newest first.
  final List<OcptFieldConflict> entries;

  /// Class constructor
  const _OcptJournalItem(this.entries);
}

/// The state of [OcptConflictsPanel].
class _OcptConflictsPanelState extends State<OcptConflictsPanel> {
  /// What the cards say, read once per state of the conflicts.
  final OcptConflictTextsCache _texts = OcptConflictTextsCache();

  /// Whether the section of the decided conflicts is open.
  bool _isResolvedOpen = false;

  /// Whether the journal section is open.
  bool _isJournalOpen = false;

  /// The state the flattened list was worked out from.
  OcptConflictsState? _flattenedFrom;

  /// The sections that were open when the list was flattened: resolved, then journal.
  (bool, bool)? _flattenedOpen;

  /// The flattened list.
  List<_OcptPanelItem> _items = const [];

  /// Build the conflicts panel as a lazy list.
  @override
  Widget build(BuildContext context) => OcptConflictsBuilder(
    builder: (context, state) {
      final tr = Tr.of(context);
      final items = _itemsOf(state);
      final texts = _texts.of(tr, state, Localizations.localeOf(context).toString());

      return ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: items.length,
        itemBuilder: (context, index) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _OcptPanelRow(
            item: items[index],
            state: state,
            texts: texts,
            mode: widget.mode,
            onGoToRequested: widget.onGoToRequested,
            onGoToObjectRequested: widget.onGoToObjectRequested,
            onSectionToggled: _toggleSection,
          ),
        ),
      );
    },
  );

  /// Open or close the section of the journal (when [isJournal]) or of the decided conflicts.
  void _toggleSection(bool isJournal) {
    setState(() {
      if (isJournal) {
        _isJournalOpen = !_isJournalOpen;
      } else {
        _isResolvedOpen = !_isResolvedOpen;
      }
    });
    if (isJournal) {
      // The places of the entries are read when the section opens, and not before.
      ocptAddConflictsEvent(context, OcptConflictsJournalToggledEvent(isExpanded: _isJournalOpen));
    }
  }

  /// Get the flattened list of [state], worked out again only when the state or an open section
  /// changed.
  List<_OcptPanelItem> _itemsOf(OcptConflictsState state) {
    final open = (_isResolvedOpen, _isJournalOpen);
    if (identical(_flattenedFrom, state) && _flattenedOpen == open) {
      return _items;
    }

    final mode = widget.mode;
    bool isShown(OcptWorkspaceMode? cardMode) => state.isAllModes || cardMode == mode;
    final openGroups = state.openGroups.where((group) => isShown(group.mode));
    final openFields = state.openFieldCards.where((card) => isShown(card.mode));
    final resolved = <(int, _OcptPanelItem)>[
      for (final group in state.resolvedGroups)
        if (isShown(group.mode)) (group.lastDecision!.decidedAtMs, _OcptResolvedGroupItem(group)),
      for (final card in state.resolvedFieldCards)
        if (isShown(card.mode)) (card.lastDecision!.decidedAtMs, _OcptResolvedFieldItem(card)),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    final journal = <String, List<OcptFieldConflict>>{};
    for (final entry in state.journal) {
      if (isShown(entry.mode)) {
        journal.putIfAbsent(ocptPlaceKey(entry.tableName, entry.rowId), () => []).add(entry);
      }
    }

    final items = <_OcptPanelItem>[
      const _OcptScopeItem(),
      if (openGroups.isEmpty && openFields.isEmpty) const _OcptEmptyItem(),
      for (final group in openGroups) _OcptGroupItem(group),
      for (final card in openFields) _OcptFieldItem(card),
      if (resolved.isNotEmpty) ...[
        _OcptSectionItem(isJournal: false, count: resolved.length, isOpen: _isResolvedOpen),
        if (_isResolvedOpen)
          for (final (_, item) in resolved) item,
      ],
      if (journal.isNotEmpty) ...[
        _OcptSectionItem(
          isJournal: true,
          count: journal.values.fold(0, (sum, entries) => sum + entries.length),
          isOpen: _isJournalOpen,
        ),
        if (_isJournalOpen)
          for (final entries in journal.values) _OcptJournalItem(entries),
      ],
    ];
    _flattenedFrom = state;
    _flattenedOpen = open;

    return _items = items;
  }
}

/// A line of the flattened list of the panel, built when it scrolls into view.
class _OcptPanelRow extends StatelessWidget {
  /// The line to show.
  final _OcptPanelItem item;

  /// The conflicts the line is read from.
  final OcptConflictsState state;

  /// The words of the cards, read from [state].
  final OcptConflictFieldTexts texts;

  /// The mode whose dock hosts the panel.
  final OcptWorkspaceMode mode;

  /// Called with a card of [mode] to bring its passage into view, or null.
  final ValueChanged<OcptConflictGroup>? onGoToRequested;

  /// Called with an object of [mode] to select it, or null.
  final ValueChanged<OcptConflictGoToRequest>? onGoToObjectRequested;

  /// Called to open or close the section of the journal (when true) or of the decided conflicts.
  final ValueChanged<bool> onSectionToggled;

  /// Class constructor
  const _OcptPanelRow({
    required this.item,
    required this.state,
    required this.texts,
    required this.mode,
    required this.onGoToRequested,
    required this.onGoToObjectRequested,
    required this.onSectionToggled,
  });

  /// Build the line as the widget its item stands for.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    String deviceLabel(String deviceId) => ocptConflictDeviceLabel(tr, state, deviceId);

    return switch (item) {
      _OcptScopeItem() => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: OcptViewSwitch<bool>(
          segments: [
            OcptViewSwitchSegment(
              value: false,
              label: tr.conflictsScopeThisMode(state.openCountOf(mode)),
            ),
            OcptViewSwitchSegment(value: true, label: tr.conflictsScopeAllModes(state.openCount)),
          ],
          value: state.isAllModes,
          onChanged: (isAllModes) => ocptAddConflictsEvent(
            context,
            OcptConflictsScopeSelectedEvent(isAllModes: isAllModes),
          ),
        ),
      ),
      _OcptEmptyItem() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          tr.conflictsEmpty,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ),
      _OcptGroupItem(:final group) => OcptConflictWiredCard(
        group: group,
        state: state,
        onGoToRequested: _goToFor(context, group),
      ),
      _OcptFieldItem(:final card) => OcptConflictFieldWiredCard(
        card: card,
        state: state,
        texts: texts,
        onGoToRequested: (request) => _goToObject(context, request),
      ),
      _OcptSectionItem(:final isJournal, :final count, :final isOpen) => InkWell(
        onTap: () => onSectionToggled(isJournal),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  isJournal ? tr.conflictJournalSection(count) : tr.conflictResolvedSection(count),
                  style: theme.textTheme.labelMedium,
                ),
              ),
              Icon(isOpen ? Icons.expand_less : Icons.expand_more, size: 18),
            ],
          ),
        ),
      ),
      _OcptResolvedGroupItem(:final group) => OcptConflictResolvedCard(
        group: group,
        deviceLabel: deviceLabel,
        locationLabel: ocptConflictLocationLabel(tr, group),
      ),
      _OcptResolvedFieldItem(:final card) => OcptConflictFieldResolvedCard(
        card: card,
        deviceLabel: deviceLabel,
        valueText: (value) => texts.value(card.tableName, card.columnName, value),
        placeLabel: texts.placeLabel(card.tableName, card.rowId, card.columnName),
      ),
      _OcptJournalItem(:final entries) => OcptConflictJournalGroup(
        objectLabel: texts.placeLabel(entries.first.tableName, entries.first.rowId),
        lines: [
          for (final entry in entries)
            OcptConflictJournalLine(
              entry: entry,
              field: texts.fieldLabel(entry.tableName, entry.columnName),
              sentence: tr.conflictJournalEntryLine(
                texts.value(entry.tableName, entry.columnName, entry.winnerValue),
                deviceLabel(entry.winnerDeviceId),
                texts.value(entry.tableName, entry.columnName, entry.loserValue),
              ),
            ),
        ],
        onTakeBackRequested: state.isReadOnly
            ? null
            : (entry) =>
                  ocptAddConflictsEvent(context, OcptConflictsTakeBackRequestedEvent(entry: entry)),
      ),
    };
  }

  /// Get what the "go to the passage" action of [group] does, or null when it has none: the mode's
  /// own handler for a conflict of this mode in the episode on screen, a switch to the mode and the
  /// episode that own it otherwise, which lands on the passage once it is loaded.
  VoidCallback? _goToFor(BuildContext context, OcptConflictGroup group) {
    final groupMode = group.mode;
    if (groupMode == null) {
      return null;
    }

    final selectedEpisodeId = ocptSelectedEpisodeId(context);
    final isOtherEpisode =
        selectedEpisodeId != null &&
        group.screenplayId.isNotEmpty &&
        group.screenplayId != selectedEpisodeId;
    if (groupMode == mode && !isOtherEpisode) {
      final handler = onGoToRequested;

      return handler == null ? null : () => handler(group);
    }

    return () => ocptRequestMode(
      context,
      groupMode,
      episodeId: isOtherEpisode ? group.screenplayId : null,
      revealRequest: groupMode == OcptWorkspaceMode.screenplay
          ? OcptScreenplayRevealRequest(conflictId: group.id)
          : null,
    );
  }

  /// Bring the object [request] names into view: through the handler of this mode when it is the
  /// object's own, or by switching to the mode the object is edited in.
  void _goToObject(BuildContext context, OcptConflictGoToRequest request) {
    final requestMode = request.mode;
    if (requestMode == null) {
      return;
    }

    final requestEpisodeId = request.episodeId;
    final selectedEpisodeId = ocptSelectedEpisodeId(context);
    final switchedEpisodeId =
        requestEpisodeId != null &&
            selectedEpisodeId != null &&
            requestEpisodeId != selectedEpisodeId
        ? requestEpisodeId
        : null;
    final handler = onGoToObjectRequested;
    if (requestMode == mode && handler != null && switchedEpisodeId == null) {
      handler(request);

      return;
    }

    // An object of another episode is reached through the workspace, which selects the episode
    // first, even from the mode that edits it.
    ocptRequestMode(
      context,
      requestMode,
      episodeId: switchedEpisodeId,
      revealRequest: OcptObjectRevealRequest(request: request),
    );
  }
}
