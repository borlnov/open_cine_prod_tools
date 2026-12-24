// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_tint.dart';

/// The hour the time picker opens on while no time is said.
const TimeOfDay _defaultReturnTime = TimeOfDay(hour: 18, minute: 0);

/// When a rented or borrowed element goes back: a box for the day, a box for the time once a day is
/// said, and a cross that clears both.
///
/// While the sheet may not be written to, the boxes read the values out and react to nothing, and
/// the cross is withheld.
class OcptElementSheetReturnField extends StatelessWidget {
  /// The id of the element the return belongs to.
  final String elementId;

  /// The day the element goes back, or null while none is said.
  final DateTime? date;

  /// The time it goes back, in minutes since midnight, or null.
  final int? minute;

  /// Called with the day and the time the element now goes back, or null while they may not be
  /// changed.
  final void Function(DateTime? date, int? minute)? onChanged;

  /// Class constructor
  const OcptElementSheetReturnField({
    super.key,
    required this.elementId,
    required this.date,
    required this.minute,
    required this.onChanged,
  });

  /// Build the return field as a [Row].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final onChanged = this.onChanged;
    final date = this.date;
    final minute = this.minute;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          flex: 3,
          child: _Box(
            elementId: elementId,
            columnName: 'returnDate',
            label: tr.resourcesElementReturnDateLabel,
            text: date == null
                ? ""
                : DateFormat.yMMMd(Localizations.localeOf(context).toString()).format(date),
            icon: Icons.calendar_today_outlined,
            onTap: onChanged == null ? null : () => _pickDate(context, onChanged),
          ),
        ),
        if (date != null) ...[
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: _Box(
              elementId: elementId,
              columnName: 'returnMinute',
              label: tr.resourcesElementReturnTimeLabel,
              text: minute == null
                  ? ""
                  : MaterialLocalizations.of(context)
                        .formatTimeOfDay(TimeOfDay(hour: minute ~/ 60, minute: minute % 60)),
              icon: Icons.schedule,
              onTap: onChanged == null ? null : () => _pickTime(context, date, onChanged),
            ),
          ),
          if (onChanged != null)
            IconButton(
              icon: const Icon(Icons.clear, size: 14),
              tooltip: tr.resourcesElementClearReturnAction,
              onPressed: () => onChanged(null, null),
            ),
        ],
      ],
    );
  }

  /// Open the platform date picker, keeping the time already said. Does nothing when it is
  /// dismissed with no pick.
  Future<void> _pickDate(
    BuildContext context,
    void Function(DateTime? date, int? minute) onChanged,
  ) async {
    final now = DateTime.now();
    final initialDate = date ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(1900),
      lastDate: DateTime(max(now.year, initialDate.year) + 5),
    );

    if (picked != null) {
      onChanged(picked, minute);
    }
  }

  /// Open the platform time picker for the day [day]. Does nothing when it is dismissed with no
  /// pick.
  Future<void> _pickTime(
    BuildContext context,
    DateTime day,
    void Function(DateTime? date, int? minute) onChanged,
  ) async {
    final current = minute;
    final picked = await showTimePicker(
      context: context,
      initialTime: current == null
          ? _defaultReturnTime
          : TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );

    if (picked != null) {
      onChanged(day, picked.hour * 60 + picked.minute);
    }
  }
}

/// One box of the return field: its label over the value it holds.
class _Box extends StatelessWidget {
  /// The id of the element the value belongs to.
  final String elementId;

  /// The column the box holds, spelt as a stamp spells it.
  final String columnName;

  /// The words above the box.
  final String label;

  /// The value read out, empty while none is said.
  final String text;

  /// The icon saying what the box picks.
  final IconData icon;

  /// Called when the box is clicked, or null while it may not be changed.
  final VoidCallback? onTap;

  /// Class constructor
  const _Box({
    required this.elementId,
    required this.columnName,
    required this.label,
    required this.text,
    required this.icon,
    required this.onTap,
  });

  /// Build the box as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OcptConflictFieldLabel(
          tableName: 'elements',
          rowId: elementId,
          columnName: columnName,
          text: label.toUpperCase(),
          style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        OcptConflictFieldTint(
          tableName: 'elements',
          rowId: elementId,
          columnName: columnName,
          child: InkWell(
            onTap: onTap,
            mouseCursor: onTap == null ? MouseCursor.defer : ocpt_theme.ocptClickableCursor,
            borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusSmall),
            child: Builder(
              builder: (context) => InputDecorator(
                decoration: InputDecoration(
                  isDense: true,
                  suffixIcon: onTap == null ? null : Icon(icon, size: 14),
                ),
                child: Text(text, maxLines: 1, style: theme.textTheme.bodySmall),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
