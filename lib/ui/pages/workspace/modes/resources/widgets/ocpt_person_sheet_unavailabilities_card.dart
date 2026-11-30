// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_person_unavailability.dart';
import 'package:open_cine_prod_tools/types/ocpt_day_part_slot.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_date_range_control.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_day_part_slot_selector.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_sheet_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_time_window_control.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_tint.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_flusher_scope.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_text_controller_sync.dart';

/// How long an unavailability row waits after the last keystroke in its reason field before
/// dispatching the update — this card's own local debounce, mirroring
/// `OcptPersonSheetPositionsCard`'s own.
const Duration _localFieldDebounce = Duration(milliseconds: 500);

/// The number of lines a reason field is tall before it grows with what is typed into it.
const int _reasonMinLines = 2;

/// "Unavailabilities": one row per [OcptPersonUnavailability] — the date range it spans, the
/// [OcptDayPartSlot] it takes of each of those days (with an explicit window when that slot
/// is [OcptDayPartSlot.custom]) and its free-text reason, each editable in place, plus a
/// remove control — and the `+ Add an unavailability` action, which opens the platform date picker
/// directly (a new unavailability always starts as one full day with no reason, all of it then
/// editable on the row it creates).
///
/// **Two windows in one day are two rows**: this is a set of constraints rather than a calendar
/// with one entry per date, so nothing here has to be merged or de-duplicated. Each row therefore
/// carries its own `+` control, which adds a second row over the very same dates already set to
/// [OcptDayPartSlot.custom] — going back through the date picker to re-enter a date the
/// sheet is already showing would be the same answer, typed twice.
class OcptPersonSheetUnavailabilitiesCard extends StatelessWidget {
  /// The person's unavailabilities, in start-date order.
  final List<OcptPersonUnavailability> unavailabilities;

  /// Called with an unavailability's id and its fields once a local edit or a discrete change is
  /// ready to be written, or null while the sheet may not be written to.
  final void Function(
    String id, {
    required DateTime startDate,
    required DateTime endDate,
    required OcptDayPartSlot slot,
    required int? startMinute,
    required int? endMinute,
    required String reason,
    required Map<String, Object?> bases,
  })?
  onUpdated;

  /// Called with an unavailability's id when its row's remove button is clicked, or null while it
  /// may not be removed.
  final ValueChanged<String>? onRemoved;

  /// Called with a new unavailability's whole shape, or null while none may be added.
  ///
  /// Two affordances report through it: `+ Add an unavailability`, which opens the date picker and
  /// reports one full day, and a row's own `+`, which reports a second slot over that row's dates.
  final void Function({
    required DateTime startDate,
    required DateTime endDate,
    required OcptDayPartSlot slot,
    required int? startMinute,
    required int? endMinute,
  })?
  onAdded;

  /// Class constructor
  const OcptPersonSheetUnavailabilitiesCard({
    super.key,
    required this.unavailabilities,
    required this.onUpdated,
    required this.onRemoved,
    required this.onAdded,
  });

  /// Build the person sheet unavailabilities card as an [OcptResourcesSheetCard].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final onAdded = this.onAdded;

    return OcptResourcesSheetCard(
      title: tr.resourcesUnavailabilitiesTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (unavailabilities.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                tr.resourcesUnavailabilitiesEmptyHint,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            )
          else
            for (final unavailability in unavailabilities)
              _OcptUnavailabilityRow(
                key: ValueKey(unavailability.id),
                unavailability: unavailability,
                onUpdated: onUpdated == null
                    ? null
                    : ({
                        required startDate,
                        required endDate,
                        required slot,
                        required startMinute,
                        required endMinute,
                        required reason,
                        required bases,
                      }) => onUpdated!(
                        unavailability.id,
                        startDate: startDate,
                        endDate: endDate,
                        slot: slot,
                        startMinute: startMinute,
                        endMinute: endMinute,
                        reason: reason,
                        bases: bases,
                      ),
                onRemoved: onRemoved == null ? null : () => onRemoved!(unavailability.id),
                onSlotAdded: onAdded == null
                    ? null
                    : (startDate, endDate) => onAdded(
                        startDate: startDate,
                        endDate: endDate,
                        slot: OcptDayPartSlot.custom,
                        startMinute: ocptDefaultWindowStartMinute,
                        endMinute: ocptDefaultWindowEndMinute,
                      ),
              ),
          if (onAdded != null)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => _handleAddRequested(context, onAdded),
                child: Text(tr.resourcesAddUnavailabilityAction),
              ),
            ),
        ],
      ),
    );
  }

  /// Open the platform date picker, reporting the pick to [onAdded] as one full day; does nothing
  /// if it is dismissed with no pick.
  Future<void> _handleAddRequested(
    BuildContext context,
    void Function({
      required DateTime startDate,
      required DateTime endDate,
      required OcptDayPartSlot slot,
      required int? startMinute,
      required int? endMinute,
    })
    onAdded,
  ) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(1900),
      lastDate: DateTime(now.year + 5),
    );

    if (picked != null) {
      onAdded(
        startDate: picked,
        endDate: picked,
        slot: OcptDayPartSlot.fullDay,
        startMinute: null,
        endMinute: null,
      );
    }
  }
}

/// One row of [OcptPersonSheetUnavailabilitiesCard]: the date range and the slot (all discrete,
/// written immediately) over the reason (free multi-line text, debounced locally by
/// [_localFieldDebounce]).
class _OcptUnavailabilityRow extends StatefulWidget {
  /// The unavailability this row shows.
  final OcptPersonUnavailability unavailability;

  /// Called with the row's current fields once ready to write, or null while read-only.
  final void Function({
    required DateTime startDate,
    required DateTime endDate,
    required OcptDayPartSlot slot,
    required int? startMinute,
    required int? endMinute,
    required String reason,
    required Map<String, Object?> bases,
  })?
  onUpdated;

  /// Called when this row's remove button is clicked, or null while it may not be removed.
  final VoidCallback? onRemoved;

  /// Called with this row's current dates when its `+` is clicked, adding a second slot over them,
  /// or null while none may be added.
  final void Function(DateTime startDate, DateTime endDate)? onSlotAdded;

  /// Class constructor
  const _OcptUnavailabilityRow({
    super.key,
    required this.unavailability,
    required this.onUpdated,
    required this.onRemoved,
    required this.onSlotAdded,
  });

  /// Create the [_OcptUnavailabilityRowState] holding the state of the unavailability row.
  @override
  State<_OcptUnavailabilityRow> createState() => _OcptUnavailabilityRowState();
}

/// The state of [_OcptUnavailabilityRow]: the row's own local copies of its fields, and the
/// debounce that turns typing the reason into an [OcptPersonSheetUnavailabilitiesCard.onUpdated]
/// call.
///
/// A fresh instance of this state is created for every distinct unavailability id (the card keys
/// each row by it), so switching to another person disposes these rows and, with them, flushes
/// whatever reason edit was still pending: see [dispose].
class _OcptUnavailabilityRowState extends State<_OcptUnavailabilityRow> {
  /// The first covered date, held locally.
  late DateTime _startDate = widget.unavailability.startDate;

  /// The last covered date, held locally.
  late DateTime _endDate = widget.unavailability.endDate;

  /// The slot taken of each covered day, held locally.
  late OcptDayPartSlot _slot = widget.unavailability.slot;

  /// The window's start in minutes from midnight, null unless [_slot] is
  /// [OcptDayPartSlot.custom].
  late int? _startMinute = widget.unavailability.startMinute;

  /// The window's end in minutes from midnight, null unless [_slot] is
  /// [OcptDayPartSlot.custom].
  late int? _endMinute = widget.unavailability.endMinute;

  /// The columns the row last adopted from what is stored, which its next report says it started
  /// from (the reason stays the one the person saw while a reason is being typed).
  late Map<String, Object?> _bases;

  /// The reason field's own controller.
  late final TextEditingController _reasonController = TextEditingController(
    text: widget.unavailability.reason,
  );

  /// The reason field's own focus node, flushing a pending edit the moment it loses focus.
  final FocusNode _reasonFocusNode = FocusNode();

  /// The running local debounce timer, if any.
  Timer? _debounce;

  /// Whether a local reason edit is waiting to be flushed.
  bool _isDirty = false;

  /// Unregister the handover of the pending edit to the conflicts' flush, or null when none.
  VoidCallback? _unregisterHandover;

  /// Register [_flushOnFocusLost] as a listener of [_reasonFocusNode].
  @override
  void initState() {
    super.initState();
    _bases = _basesOf(widget.unavailability);
    _reasonFocusNode.addListener(_flushOnFocusLost);
    _unregisterHandover = ocptRegisterEditHandover(context, _flushIfDirty);
  }

  /// Show what the row now holds when it changed elsewhere (a decision about a conflict, a change
  /// another device sent) and no edit of this row is waiting to be written.
  @override
  void didUpdateWidget(covariant _OcptUnavailabilityRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final unavailability = widget.unavailability;
    if (unavailability == oldWidget.unavailability) {
      return;
    }

    // The reason being typed keeps its text; every other column, which nobody edits by typing,
    // adopts what is stored now.
    _startDate = unavailability.startDate;
    _endDate = unavailability.endDate;
    _slot = unavailability.slot;
    _startMinute = unavailability.startMinute;
    _endMinute = unavailability.endMinute;
    _bases = {..._basesOf(unavailability), if (_isDirty) 'reason': _bases['reason']};
    if (!_isDirty) {
      ocptShowExternalText(_reasonController, unavailability.reason);
    }
  }

  /// Build the unavailability row as a [Container].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final isReadOnly = widget.onUpdated == null;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusMedium),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: OcptDateRangeControl(
                  startDate: _startDate,
                  endDate: _endDate,
                  onStartPressed: isReadOnly ? null : () => _pickDate(isStart: true),
                  onEndPressed: isReadOnly ? null : () => _pickDate(isStart: false),
                ),
              ),
              if (widget.onSlotAdded != null)
                IconButton(
                  icon: const Icon(Icons.add, size: 16),
                  tooltip: tr.resourcesAddUnavailabilitySlotTooltip,
                  onPressed: () => widget.onSlotAdded!(_startDate, _endDate),
                ),
              if (widget.onRemoved != null)
                IconButton(
                  icon: const Icon(Icons.close, size: 16),
                  tooltip: tr.resourcesRemoveUnavailabilityTooltip,
                  onPressed: widget.onRemoved,
                ),
            ],
          ),
          const SizedBox(height: 6),
          OcptDayPartSlotSelector(value: _slot, onChanged: isReadOnly ? null : _setSlot),
          if (_slot == OcptDayPartSlot.custom) ...[
            const SizedBox(height: 6),
            OcptTimeWindowControl(
              startMinute: _startMinute,
              endMinute: _endMinute,
              onStartPressed: isReadOnly ? null : () => _pickTime(isStart: true),
              onEndPressed: isReadOnly ? null : () => _pickTime(isStart: false),
            ),
          ],
          const SizedBox(height: 8),
          OcptConflictFieldLabel(
            tableName: 'person_unavailabilities',
            rowId: widget.unavailability.id,
            columnName: 'reason',
            text: tr.resourcesUnavailabilityReasonLabel.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          OcptConflictFieldTint(
            tableName: 'person_unavailabilities',
            rowId: widget.unavailability.id,
            columnName: 'reason',
            child: TextField(
              controller: _reasonController,
              focusNode: _reasonFocusNode,
              readOnly: isReadOnly,
              onChanged: isReadOnly ? null : _onReasonChanged,
              minLines: _reasonMinLines,
              maxLines: null,
              style: theme.textTheme.bodySmall,
              decoration: InputDecoration(
                isDense: true,
                hintText: tr.resourcesUnavailabilityReasonHint,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Flush a pending reason edit the moment the field loses focus.
  void _flushOnFocusLost() {
    if (!_reasonFocusNode.hasFocus) {
      _flushIfDirty();
    }
  }

  /// Record that the reason field changed and (re)starts the debounce.
  void _onReasonChanged(String text) {
    _isDirty = true;
    _debounce?.cancel();
    _debounce = Timer(_localFieldDebounce, _flushIfDirty);
  }

  /// Report the row's current fields, if a local reason edit is actually waiting.
  void _flushIfDirty() {
    _debounce?.cancel();
    if (!_isDirty) {
      return;
    }
    _isDirty = false;
    _report();
  }

  /// Report the row's current fields, whatever the debounce was doing: what every discrete change
  /// (a date, the slot, a window bound) calls, so it never waits out the reason's own debounce.
  void _report() {
    _debounce?.cancel();
    _isDirty = false;
    widget.onUpdated?.call(
      startDate: _startDate,
      endDate: _endDate,
      slot: _slot,
      startMinute: _startMinute,
      endMinute: _endMinute,
      reason: _reasonController.text,
      bases: _bases,
    );
  }

  /// Pick a new first or last date for this range, written immediately.
  ///
  /// The two ends are kept in order rather than the pick refused: moving the start past the end
  /// drags the end with it, and picking an end before the start pulls the start back — a date
  /// picker slip should not need an error message to recover from.
  Future<void> _pickDate({required bool isStart}) async {
    final anchor = isStart ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: anchor,
      firstDate: DateTime(1900),
      lastDate: DateTime(anchor.year + 5),
    );
    if (picked == null) {
      return;
    }

    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate.isBefore(picked)) {
          _endDate = picked;
        }
      } else {
        _endDate = picked;
        if (picked.isBefore(_startDate)) {
          _startDate = picked;
        }
      }
    });
    _report();
  }

  /// Set this unavailability's slot, written immediately.
  ///
  /// Switching to [OcptDayPartSlot.custom] seeds a plausible working-day window when the
  /// row has none yet; switching away from it drops the window, since the three other slots say
  /// everything themselves and a leftover pair of minutes would only ever come back wrong.
  void _setSlot(OcptDayPartSlot slot) {
    if (slot == _slot) {
      return;
    }

    setState(() {
      _slot = slot;
      if (slot == OcptDayPartSlot.custom) {
        _startMinute ??= ocptDefaultWindowStartMinute;
        _endMinute ??= ocptDefaultWindowEndMinute;
      } else {
        _startMinute = null;
        _endMinute = null;
      }
    });
    _report();
  }

  /// Pick one bound of the custom window, written immediately. The end is pushed to the start
  /// when a pick would invert them, for the same reason [_pickDate] keeps the two dates in order.
  Future<void> _pickTime({required bool isStart}) async {
    final currentMinute =
        (isStart ? _startMinute : _endMinute) ??
        (isStart ? ocptDefaultWindowStartMinute : ocptDefaultWindowEndMinute);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: currentMinute ~/ 60, minute: currentMinute % 60),
    );
    if (picked == null) {
      return;
    }

    final pickedMinute = picked.hour * 60 + picked.minute;
    setState(() {
      if (isStart) {
        _startMinute = pickedMinute;
        if ((_endMinute ?? ocptDefaultWindowEndMinute) < pickedMinute) {
          _endMinute = pickedMinute;
        }
      } else {
        _endMinute = pickedMinute;
        if (pickedMinute < (_startMinute ?? ocptDefaultWindowStartMinute)) {
          _startMinute = pickedMinute;
        }
      }
    });
    _report();
  }

  /// Get the columns [unavailability] holds, as the project's rows give them.
  static Map<String, Object?> _basesOf(OcptPersonUnavailability unavailability) => {
    'startDate': unavailability.startDate.millisecondsSinceEpoch,
    'endDate': unavailability.endDate.millisecondsSinceEpoch,
    'slot': unavailability.slot,
    'startMinute': unavailability.startMinute,
    'endMinute': unavailability.endMinute,
    'reason': unavailability.reason,
  };

  /// Flush the pending edit, cancel [_debounce], then dispose [_reasonFocusNode] and
  /// [_reasonController].
  @override
  void dispose() {
    _unregisterHandover?.call();
    _flushIfDirty();
    _debounce?.cancel();
    _reasonFocusNode.dispose();
    _reasonController.dispose();
    super.dispose();
  }
}
