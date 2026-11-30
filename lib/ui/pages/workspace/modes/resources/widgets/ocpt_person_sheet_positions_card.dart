// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_person_position.dart';
import 'package:open_cine_prod_tools/types/ocpt_crew_department.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_sheet_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_tint.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_flusher_scope.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_resources_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_text_controller_sync.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_crew_position_picker_dialog.dart';

/// How long a position row waits after the last keystroke in its label field before dispatching
/// the update — this card's own local debounce, distinct from
/// `OcptResourcesPeopleState.pendingFieldEdits` (which only covers a person's own columns, not this
/// sub-list).
const Duration _localFieldDebounce = Duration(milliseconds: 500);

/// The width of a position row's department column: the mock-up's own figure, kept as a literal
/// since no component theme states it.
const double _departmentColumnWidth = 132;

/// "Functions on the film": one row per [OcptPersonPosition] — a position picked from
/// `ocptCrewPositions` (grouped by [OcptCrewDepartment]) or a free label, editable in place — plus
/// the `+ Add a function` action.
///
/// A row says only **that** this person holds the function — **when** is the schedule mode's own
/// answer, on its own surfaces: the schedule's slot crew picker reads these very rows to pre-fill
/// a convocation's position (`lib/models/rules/ocpt_crew_position_prefill.dart`), which is the join
/// between the two tables (see `OcptPersonPositionsTable`'s own doc comment). A scope field here
/// would only be a second copy of that one truth.
///
/// Roles (the cast, reconciled from the screenplay) have their own sheet: this card only ever
/// shows crew position assignments, never a role row.
class OcptPersonSheetPositionsCard extends StatelessWidget {
  /// The person these positions belong to.
  final String personId;

  /// The person's crew position assignments, in display order.
  final List<OcptPersonPosition> positions;

  /// Called with a position's id and its two fields once a local edit is ready to be written, or
  /// null while the sheet may not be written to (a project version being previewed read-only): no
  /// row is then editable and the `+ Add a function` action disappears.
  final void Function(
    String id, {
    required String positionId,
    required String customLabel,
    required Map<String, Object?> bases,
  })?
  onUpdated;

  /// Called with a position's id when its row's remove button is clicked, or null while it may not
  /// be removed.
  final ValueChanged<String>? onRemoved;

  /// Called when `+ Add a function` is clicked, appending a new, blank assignment, or null while
  /// none may be added.
  final VoidCallback? onAdded;

  /// Class constructor
  const OcptPersonSheetPositionsCard({
    super.key,
    required this.personId,
    required this.positions,
    required this.onUpdated,
    required this.onRemoved,
    required this.onAdded,
  });

  /// Build the person sheet positions card as an [OcptResourcesSheetCard].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return OcptResourcesSheetCard(
      title: tr.resourcesPositionsTitle,
      hint: tr.resourcesPositionsHint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (positions.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                tr.resourcesPositionsEmptyHint,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            )
          else
            for (final position in positions)
              _OcptPersonPositionRow(
                key: ValueKey(position.id),
                position: position,
                onUpdated: onUpdated == null
                    ? null
                    : ({required positionId, required customLabel, required bases}) => onUpdated!(
                        position.id,
                        positionId: positionId,
                        customLabel: customLabel,
                        bases: bases,
                      ),
                onRemoved: onRemoved == null ? null : () => onRemoved!(position.id),
              ),
          if (onAdded != null)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(onPressed: onAdded, child: Text(tr.resourcesAddPositionAction)),
            ),
        ],
      ),
    );
  }
}

/// One row of [OcptPersonSheetPositionsCard]: the department (derived, read-only) and the position
/// label (free text, with an `OcptCrewPositionPickerDialog` shortcut into `ocptCrewPositions`), a
/// local label edit debounced by [_localFieldDebounce] before being reported.
class _OcptPersonPositionRow extends StatefulWidget {
  /// The position assignment this row shows.
  final OcptPersonPosition position;

  /// Called with the row's two current fields once ready to write, or null while read-only.
  final void Function({
    required String positionId,
    required String customLabel,
    required Map<String, Object?> bases,
  })?
  onUpdated;

  /// Called when this row's remove button is clicked, or null while it may not be removed.
  final VoidCallback? onRemoved;

  /// Class constructor
  const _OcptPersonPositionRow({
    super.key,
    required this.position,
    required this.onUpdated,
    required this.onRemoved,
  });

  /// Create the [_OcptPersonPositionRowState] holding the state of the person position row.
  @override
  State<_OcptPersonPositionRow> createState() => _OcptPersonPositionRowState();
}

/// The state of [_OcptPersonPositionRow]: the row's own local copies of its two fields, and the
/// debounce that turns typing into an [OcptPersonSheetPositionsCard.onUpdated] call.
///
/// A fresh instance of this state is created for every distinct position id (the card keys each
/// row by it), so switching to another person — a completely different set of ids — disposes
/// these rows and, with them, flushes whatever edit was still pending: see [dispose].
class _OcptPersonPositionRowState extends State<_OcptPersonPositionRow> {
  /// The catalogue id currently held locally, empty while this is a free-label assignment.
  late String _positionId = widget.position.positionId;

  /// The columns the row last adopted from what is stored, which its next report says it started
  /// from.
  late Map<String, Object?> _bases;

  /// The catalogue id and the free label the row last adopted from what is stored or reported
  /// itself, whichever came last: what a typed-back value is compared with, since the stored one
  /// only follows a report once the mode has reloaded.
  late (String, String) _lastReported = (widget.position.positionId, widget.position.customLabel);

  /// The label field's own controller, seeded from the catalogue's resolved label or the free
  /// label, whichever `widget.position` holds at construction time.
  late final TextEditingController _labelController = TextEditingController(
    text: widget.position.positionId.isNotEmpty
        ? ocptCrewPositionLabel(Tr.of(context), widget.position.positionId)
        : widget.position.customLabel,
  );

  /// The label field's own focus node, flushing a pending edit the moment it loses focus.
  final FocusNode _labelFocusNode = FocusNode();

  /// The running local debounce timer, if any.
  Timer? _debounce;

  /// Whether a local edit is waiting to be flushed.
  bool _isDirty = false;

  /// Unregister the handover of the pending edit to the conflicts' flush, or null when none.
  VoidCallback? _unregisterHandover;

  /// Register [_flushOnFocusLost] as a listener of [_labelFocusNode], and the handover of a
  /// pending edit.
  @override
  void initState() {
    super.initState();
    _bases = _basesOf(widget.position);
    _labelFocusNode.addListener(_flushOnFocusLost);
    _unregisterHandover = ocptRegisterEditHandover(context, _flushIfDirty);
  }

  /// Show the position the row now holds when it changed elsewhere (a decision about a conflict, a
  /// change another device sent) and no edit of the row is waiting to be written.
  ///
  /// The catalogue id and the free label are one value, adopted together.
  @override
  void didUpdateWidget(covariant _OcptPersonPositionRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final position = widget.position;
    if (_isDirty ||
        (position.positionId == oldWidget.position.positionId &&
            position.customLabel == oldWidget.position.customLabel)) {
      return;
    }

    _positionId = position.positionId;
    _lastReported = (position.positionId, position.customLabel);
    _bases = _basesOf(position);
    ocptShowExternalText(
      _labelController,
      position.positionId.isNotEmpty
          ? ocptCrewPositionLabel(Tr.of(context), position.positionId)
          : position.customLabel,
    );
  }

  /// Build the person position row as a [Container].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final isReadOnly = widget.onUpdated == null;
    final department = ocptCrewPositionDepartmentOf(_positionId);

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusMedium),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          SizedBox(
            width: _departmentColumnWidth,
            child: Text(
              department != null
                  ? ocptCrewDepartmentLabel(tr, department)
                  : ocptResourcesEmptyValue,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: OcptConflictFieldTint(
                    tableName: 'person_positions',
                    rowId: widget.position.id,
                    columnName: widget.position.positionId.isNotEmpty
                        ? 'positionId'
                        : 'customLabel',
                    child: TextField(
                      controller: _labelController,
                      focusNode: _labelFocusNode,
                      readOnly: isReadOnly,
                      onChanged: isReadOnly ? null : _onLabelChanged,
                      style: theme.textTheme.bodySmall,
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: tr.resourcesPositionLabelHint,
                      ),
                    ),
                  ),
                ),
                if (!isReadOnly)
                  IconButton(
                    tooltip: "",
                    icon: const Icon(Icons.arrow_drop_down, size: 18),
                    onPressed: () => _openPicker(context),
                  ),
              ],
            ),
          ),
          if (widget.onRemoved != null)
            IconButton(
              icon: const Icon(Icons.close, size: 16),
              tooltip: tr.resourcesRemovePositionTooltip,
              onPressed: widget.onRemoved,
            ),
        ],
      ),
    );
  }

  /// Flush a pending edit the moment the label field loses focus, so a click elsewhere in the
  /// sheet never silently drops it.
  void _flushOnFocusLost() {
    if (!_labelFocusNode.hasFocus) {
      _flushIfDirty();
    }
  }

  /// Record that the label field now holds a free label (typing always leaves the catalogue,
  /// even if a catalogue entry was picked moments ago) and (re)starts the debounce.
  void _onLabelChanged(String text) {
    _positionId = "";
    _isDirty = true;
    _restartDebounce();
  }

  /// (Re)start the local debounce, cancelling whatever was still running.
  void _restartDebounce() {
    _debounce?.cancel();
    _debounce = Timer(_localFieldDebounce, _flushIfDirty);
  }

  /// Report the row's two current fields, if a local edit is actually waiting; a no-op otherwise,
  /// so a focus change with nothing typed never triggers a redundant write.
  void _flushIfDirty() {
    _debounce?.cancel();
    if (!_isDirty) {
      return;
    }
    _isDirty = false;
    final customLabel = _positionId.isEmpty ? _labelController.text : "";
    if ((_positionId, customLabel) == _lastReported) {
      // Typed back to what the row last held or reported: nothing changed, so nothing is written.
      return;
    }
    _lastReported = (_positionId, customLabel);
    widget.onUpdated?.call(positionId: _positionId, customLabel: customLabel, bases: _bases);
  }

  /// Pick catalogue position [positionId] from the row's menu: written immediately, since picking
  /// an entry is a single discrete action rather than typing.
  void _pickCatalogPosition(String positionId) {
    _debounce?.cancel();
    _isDirty = false;
    setState(() {
      _positionId = positionId;
      _labelController.text = ocptCrewPositionLabel(Tr.of(context), positionId);
    });
    _lastReported = (positionId, "");
    widget.onUpdated?.call(positionId: positionId, customLabel: "", bases: _bases);
  }

  /// Switch this row to a free label, keeping whatever text the label field already shows:
  /// written immediately, since picking the menu's "Custom label…" entry is itself a single
  /// discrete action.
  void _pickCustomLabel() {
    _debounce?.cancel();
    _isDirty = false;
    setState(() => _positionId = "");
    _lastReported = ("", _labelController.text);
    widget.onUpdated?.call(positionId: "", customLabel: _labelController.text, bases: _bases);
  }

  /// Open the shared [OcptCrewPositionPickerDialog] over the whole catalogue, with its "Custom
  /// label…" entry offered: a catalogue pick calls [_pickCatalogPosition], the custom entry calls
  /// [_pickCustomLabel]. A dismissed dialog (or one closed once this state no longer `mounted`
  /// holds) leaves the row untouched.
  Future<void> _openPicker(BuildContext context) async {
    final result = await OcptCrewPositionPickerDialog.show(context, allowCustomLabel: true);
    if (!mounted || result == null) {
      return;
    }
    if (result.isCustom) {
      _pickCustomLabel();
    } else {
      _pickCatalogPosition(result.position!.positionId);
    }
  }

  /// Get the columns [position] holds, as the project's rows give them.
  static Map<String, Object?> _basesOf(OcptPersonPosition position) => {
    'positionId': position.positionId,
    'customLabel': position.customLabel,
  };

  /// Flush the pending edit, cancel [_debounce], then dispose [_labelFocusNode] and
  /// [_labelController].
  @override
  void dispose() {
    _unregisterHandover?.call();
    _flushIfDirty();
    _debounce?.cancel();
    _labelFocusNode.dispose();
    _labelController.dispose();
    super.dispose();
  }
}
