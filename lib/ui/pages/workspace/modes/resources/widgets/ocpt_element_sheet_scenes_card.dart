// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_scene_element_link.dart';
import 'package:open_cine_prod_tools/models/ocpt_scene_ref.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_sheet_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_tint.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_flusher_scope.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_decimal_input.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_resources_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_text_controller_sync.dart';

/// How long a row waits after the last keystroke before reporting what was typed into it.
const Duration _localFieldDebounce = Duration(milliseconds: 600);

/// The width of a row's per-scene quantity field: a quantity is a number, never a sentence.
const double _quantityFieldWidth = 96;

/// "Scenes needing it": one row per `scene_elements` link — the scene it names, how many of the
/// element that scene needs, whatever that scene has to say about it, and the control unlinking it
/// — over the picker adding another.
///
/// A row rather than a chip, unlike a set's own scenes: a link carries a quantity and a note of its
/// own, and "2 verres, dont un cassé" is a fact about scene 12 rather than about the glasses. The
/// element's own quantity stays what the catalogue says in general; the row overrides it for that
/// scene alone, and an empty row simply doesn't override anything.
///
/// The picker offers every scene the element is not already linked to, in the screenplay's own
/// order, with no suggestion of its own: a heading names a place, which is what a *set* is matched
/// against — nothing in `INT. CUISINE - NUIT` says a bicycle is needed there.
class OcptElementSheetScenesCard extends StatelessWidget {
  /// The links of the element this card belongs to, in the screenplay's own scene order.
  final List<OcptSceneElementLink> sceneLinks;

  /// Every scene of the project's screenplay, in source order.
  final List<OcptSceneRef> scenes;

  /// Called with a scene's id when the picker adds it, or null while it may not be used.
  final ValueChanged<String>? onSceneAssigned;

  /// Called with a link's id and its two fields once a local edit is ready to be written, or null
  /// while the sheet may not be written to.
  final void Function(
    String id, {
    String? quantity,
    String? notes,
    required Map<String, Object?> bases,
  })?
  onLinkUpdated;

  /// Called with a link's id when its remove control is clicked, or null while it may not be used.
  final ValueChanged<String>? onLinkRemoved;

  /// Class constructor
  const OcptElementSheetScenesCard({
    super.key,
    required this.sceneLinks,
    required this.scenes,
    required this.onSceneAssigned,
    required this.onLinkUpdated,
    required this.onLinkRemoved,
  });

  /// Build the element sheet scenes card as an [OcptResourcesSheetCard].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final sceneById = {for (final scene in scenes) scene.id: scene};

    return OcptResourcesSheetCard(
      title: tr.resourcesElementScenesCardTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sceneLinks.isEmpty)
            Text(
              tr.resourcesElementNoSceneHint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            ),
          for (final link in sceneLinks)
            if (sceneById[link.sceneId] case final scene?) ...[
              _OcptSceneLinkRow(
                key: ValueKey(link.id),
                link: link,
                scene: scene,
                onUpdated: onLinkUpdated == null
                    ? null
                    : ({quantity, notes, required bases}) =>
                          onLinkUpdated!(link.id, quantity: quantity, notes: notes, bases: bases),
                onRemoved: onLinkRemoved == null ? null : () => onLinkRemoved!(link.id),
              ),
              const SizedBox(height: 8),
            ],
          if (onSceneAssigned != null)
            _ScenePicker(sceneLinks: sceneLinks, scenes: scenes, onSceneAssigned: onSceneAssigned!),
        ],
      ),
    );
  }
}

/// The `Scene` picker: every scene this element is not already needed in, in the screenplay's
/// own order. Renders nothing at all once there is none left to offer.
class _ScenePicker extends StatelessWidget {
  /// The links of the element the picker belongs to.
  final List<OcptSceneElementLink> sceneLinks;

  /// Every scene of the project's screenplay, in source order.
  final List<OcptSceneRef> scenes;

  /// Called with a scene's id when the picker adds it.
  final ValueChanged<String> onSceneAssigned;

  /// Class constructor
  const _ScenePicker({
    required this.sceneLinks,
    required this.scenes,
    required this.onSceneAssigned,
  });

  /// Build the scene picker as an [Align].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final linkedSceneIds = {for (final link in sceneLinks) link.sceneId};
    final offered = [
      for (final scene in scenes)
        if (!linkedSceneIds.contains(scene.id)) scene,
    ];

    if (offered.isEmpty) {
      return const SizedBox.shrink();
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: PopupMenuButton<String>(
        tooltip: "",
        onSelected: onSceneAssigned,
        itemBuilder: (context) => [
          for (final scene in offered)
            PopupMenuItem<String>(value: scene.id, child: Text(ocptSceneRefLabel(scene))),
        ],
        child: Chip(
          avatar: const Icon(Icons.add, size: 14),
          label: Text(tr.resourcesAddSceneToElementAction),
        ),
      ),
    );
  }
}

/// One row of [OcptElementSheetScenesCard]: the scene, its own quantity and note, and the control
/// unlinking it.
class _OcptSceneLinkRow extends StatefulWidget {
  /// The link this row shows.
  final OcptSceneElementLink link;

  /// The scene the link names.
  final OcptSceneRef scene;

  /// Called with the fields the person changed (the other is null), and the columns the row started
  /// from by Dart column name, once a local edit is ready to be written, or null while the sheet
  /// may not be written to.
  final void Function({String? quantity, String? notes, required Map<String, Object?> bases})?
  onUpdated;

  /// Called when the row's remove control is clicked, or null while it may not be used.
  final VoidCallback? onRemoved;

  /// Class constructor
  const _OcptSceneLinkRow({
    super.key,
    required this.link,
    required this.scene,
    required this.onUpdated,
    required this.onRemoved,
  });

  /// Create the [_OcptSceneLinkRowState] holding the state of the scene link row.
  @override
  State<_OcptSceneLinkRow> createState() => _OcptSceneLinkRowState();
}

/// The state of [_OcptSceneLinkRow]: the row's own two controllers, and the debounce that turns
/// typing into an [_OcptSceneLinkRow.onUpdated] call.
///
/// The same discipline `OcptPersonSheetUnavailabilitiesCard`'s own row follows, and for the same
/// reason: these two fields belong to the link rather than to the element, so they are debounced
/// here and reported together instead of riding the bloc's own field-edit map. A fresh instance is
/// created for every distinct link id (the card keys each row by it), so switching to another
/// element disposes these rows and, with them, flushes whatever was still pending — see [dispose].
class _OcptSceneLinkRowState extends State<_OcptSceneLinkRow> {
  /// The per-scene quantity field's own controller.
  late final TextEditingController _quantityController = TextEditingController(
    text: widget.link.quantity,
  );

  /// The per-scene notes field's own controller.
  late final TextEditingController _notesController = TextEditingController(
    text: widget.link.notes,
  );

  /// The two fields' own focus node, flushing a pending edit the moment the row loses focus.
  final FocusNode _focusNode = FocusNode();

  /// The running local debounce timer, if any.
  Timer? _debounce;

  /// Whether a local edit is waiting to be flushed.
  bool _isDirty = false;

  /// The columns the edit started from: what the row showed before the person typed, a field kept
  /// as it was when the other one began to be typed in.
  late Map<String, Object?> _bases;

  /// The quantity the row last adopted from what is stored or reported itself, whichever came
  /// last: what a typed-back quantity is compared with, since the stored one only follows a report
  /// once the mode has reloaded.
  late String _reportedQuantity = widget.link.quantity;

  /// The notes the row last adopted from what is stored or reported itself, see
  /// [_reportedQuantity].
  late String _reportedNotes = widget.link.notes;

  /// Unregister the handover of the pending edit to the conflicts' flush, or null when none.
  VoidCallback? _unregisterHandover;

  /// Register [_flushOnFocusLost] as a listener of [_focusNode], and the handover of a pending
  /// edit.
  @override
  void initState() {
    super.initState();
    _bases = _basesOf(widget.link);
    _focusNode.addListener(_flushOnFocusLost);
    _unregisterHandover = ocptRegisterEditHandover(context, _flushIfDirty);
  }

  /// Show a field's new value when it changed elsewhere (a decision about a conflict, a change
  /// another device sent) and the person has not edited that field: a field typed in keeps its
  /// text, the other one adopts the value.
  @override
  void didUpdateWidget(covariant _OcptSceneLinkRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final link = widget.link;
    if (link.quantity != oldWidget.link.quantity) {
      _reportedQuantity = link.quantity;
    }
    if (link.notes != oldWidget.link.notes) {
      _reportedNotes = link.notes;
    }
    if (link.quantity != oldWidget.link.quantity &&
        _quantityController.text == oldWidget.link.quantity) {
      ocptShowExternalText(_quantityController, link.quantity);
    }
    if (link.notes != oldWidget.link.notes && _notesController.text == oldWidget.link.notes) {
      ocptShowExternalText(_notesController, link.notes);
    }
    // A field the person has not typed in starts from what the project holds now.
    _bases = {
      ..._basesOf(link),
      if (_isDirty && _quantityController.text != link.quantity) 'quantity': _bases['quantity'],
      if (_isDirty && _notesController.text != link.notes) 'notes': _bases['notes'],
    };
  }

  /// Build the scene link row as a [Focus].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final onRemoved = widget.onRemoved;
    final isReadOnly = widget.onUpdated == null;

    // A [Focus] around the whole row rather than a node on each field: `hasFocus` is true while any
    // descendant holds the primary focus, so the listener fires once, when the caret leaves the row
    // altogether — moving from the quantity to the note is not a moment to write.
    return Focus(
      focusNode: _focusNode,
      skipTraversal: true,
      canRequestFocus: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusLarge),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    ocptSceneRefLabel(widget.scene),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                if (onRemoved != null)
                  IconButton(
                    icon: const Icon(Icons.close, size: 16),
                    tooltip: tr.resourcesRemoveSceneFromElementTooltip,
                    onPressed: onRemoved,
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _quantityFieldWidth,
                  child: _RowField(
                    tableName: 'scene_elements',
                    rowId: widget.link.id,
                    columnName: 'quantity',
                    controller: _quantityController,
                    onChanged: _onFieldChanged,
                    label: tr.resourcesSceneElementQuantityLabel,
                    isReadOnly: isReadOnly,
                    isDecimal: true,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _RowField(
                    tableName: 'scene_elements',
                    rowId: widget.link.id,
                    columnName: 'notes',
                    controller: _notesController,
                    onChanged: _onFieldChanged,
                    label: tr.resourcesSceneElementNotesLabel,
                    isReadOnly: isReadOnly,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Flush a pending edit the moment the row loses focus.
  void _flushOnFocusLost() {
    if (!_focusNode.hasFocus) {
      _flushIfDirty();
    }
  }

  /// Record that one of the two fields changed and (re)starts the debounce.
  void _onFieldChanged(String text) {
    _isDirty = true;
    _debounce?.cancel();
    _debounce = Timer(_localFieldDebounce, _flushIfDirty);
  }

  /// Report the row's current fields, if a local edit is actually waiting.
  void _flushIfDirty() {
    _debounce?.cancel();
    if (!_isDirty) {
      return;
    }
    _isDirty = false;
    final quantity = _quantityController.text;
    final notes = _notesController.text;
    final reportedQuantity = _reportedQuantity;
    final reportedNotes = _reportedNotes;
    if (quantity == reportedQuantity && notes == reportedNotes) {
      // Typed back to what the row last held or reported: nothing changed, nothing is written.
      return;
    }
    _reportedQuantity = quantity;
    _reportedNotes = notes;
    widget.onUpdated?.call(
      quantity: quantity == reportedQuantity ? null : quantity,
      notes: notes == reportedNotes ? null : notes,
      bases: _bases,
    );
  }

  /// Get the columns of [link] an edit of it starts from.
  static Map<String, Object?> _basesOf(OcptSceneElementLink link) => {
    'quantity': link.quantity,
    'notes': link.notes,
  };

  /// Flush the pending edit, cancel [_debounce], then dispose [_focusNode], [_quantityController]
  /// and [_notesController].
  @override
  void dispose() {
    _unregisterHandover?.call();
    _flushIfDirty();
    _debounce?.cancel();
    _focusNode.dispose();
    _quantityController.dispose();
    _notesController.dispose();
    super.dispose();
  }
}

/// One of the row's two fields: an uppercase, muted label over a themed text field, the same
/// chrome `OcptResourcesSheetField` gives every other field of the mode — written here rather
/// than reused because these two are driven by the row's own controllers and debounce, not by the
/// bloc's pending-edit map.
class _RowField extends StatelessWidget {
  /// The SQL name of the table of the row the field is a column of.
  final String tableName;

  /// The id of the row the field is a column of.
  final String rowId;

  /// The column, spelt as a stamp spells it: what tints the field while a conflict is open.
  final String columnName;

  /// The controller driving the field.
  final TextEditingController controller;

  /// The field's label, shown uppercase above it.
  final String label;

  /// Whether the field may not be written to.
  final bool isReadOnly;

  /// Whether the field takes a decimal number.
  final bool isDecimal;

  /// Called with the field's text on every keystroke.
  final ValueChanged<String> onChanged;

  /// Class constructor
  const _RowField({
    required this.tableName,
    required this.rowId,
    required this.columnName,
    required this.controller,
    required this.label,
    required this.isReadOnly,
    required this.onChanged,
    this.isDecimal = false,
  });

  /// Build the row field as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        OcptConflictFieldTint(
          tableName: tableName,
          rowId: rowId,
          columnName: columnName,
          child: TextField(
            controller: controller,
            readOnly: isReadOnly,
            onChanged: isReadOnly ? null : onChanged,
            inputFormatters: isDecimal ? ocptDecimalInputFormatters : null,
            keyboardType: isDecimal ? ocptDecimalKeyboardType : null,
            style: theme.textTheme.bodySmall,
            decoration: const InputDecoration(isDense: true),
          ),
        ),
      ],
    );
  }
}
