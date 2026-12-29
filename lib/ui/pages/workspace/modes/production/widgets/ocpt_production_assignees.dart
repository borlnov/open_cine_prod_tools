// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_person_picker_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_person_avatar.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';

/// The people taking a task on: a row each, and the button adding one.
class OcptProductionAssignees extends StatelessWidget {
  /// Every live person of the address book.
  final List<OcptPerson> people;

  /// The ids of those taking the task on.
  final List<String> assigneeIds;

  /// Called with the id of the person picked, or null to withhold the button.
  final ValueChanged<String>? onAssigned;

  /// Called with the id of the person removed, or null to withhold the crosses.
  final ValueChanged<String>? onUnassigned;

  /// Class constructor
  const OcptProductionAssignees({
    super.key,
    required this.people,
    required this.assigneeIds,
    required this.onAssigned,
    required this.onUnassigned,
  });

  /// Build the people as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final onAssigned = this.onAssigned;
    final sorted = [...people]
      ..sort((a, b) => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()));
    final taking = [
      for (final person in sorted)
        if (assigneeIds.contains(person.id)) person,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final person in taking) _AssigneeRow(person: person, onUnassigned: onUnassigned),
        if (taking.isEmpty && onAssigned == null)
          Text(tr.productionFilterUnassigned, style: theme.textTheme.bodySmall),
        if (onAssigned != null)
          TextButton.icon(
            onPressed: () => unawaited(
              _pick(context, onAssigned, [
                for (final person in sorted)
                  if (!assigneeIds.contains(person.id)) person,
              ]),
            ),
            icon: const Icon(Icons.add, size: 16),
            label: Text(tr.productionAddPersonAction),
          ),
      ],
    );
  }

  /// Ask who, among [offered], takes the task on, and report it to [onAssigned].
  Future<void> _pick(
    BuildContext context,
    ValueChanged<String> onAssigned,
    List<OcptPerson> offered,
  ) async {
    final personId = await OcptProductionPersonPickerDialog.show(
      context,
      people: offered,
      isResourcesEmpty: people.isEmpty,
    );
    if (personId != null) {
      onAssigned(personId);
    }
  }
}

/// One person taking the task on.
class _AssigneeRow extends StatelessWidget {
  /// The person of the row.
  final OcptPerson person;

  /// Called with the person's id to take them off, or null to withhold the cross.
  final ValueChanged<String>? onUnassigned;

  /// Class constructor
  const _AssigneeRow({required this.person, required this.onUnassigned});

  /// Build the row.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final name = ocptProductionPersonLabel(tr, person);
    final positions = ocptProductionPersonPositions(tr, person);
    final onUnassigned = this.onUnassigned;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          OcptPersonAvatar(person: person, radius: 14),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
                if (positions.isNotEmpty)
                  Text(
                    positions,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (onUnassigned != null)
            IconButton(
              onPressed: () => onUnassigned(person.id),
              tooltip: tr.productionRemoveAssigneeTooltip(name),
              icon: const Icon(Icons.close, size: 16),
            ),
        ],
      ),
    );
  }
}
