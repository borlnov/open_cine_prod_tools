// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_crew_position_search.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_person_avatar.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_dialog.dart';

/// The tallest the list of the dialog is drawn before it scrolls.
const double _ocptPersonPickerMaxListHeight = 360;

/// The dialog picking a person of the Resources to take a task on, searched by name or by
/// position. It answers the id of the person picked, or null when dismissed.
class OcptProductionPersonPickerDialog extends StatefulWidget {
  /// The people offered, in the order they are listed.
  final List<OcptPerson> people;

  /// Whether the Resources hold nobody, rather than nobody left to take the task on.
  final bool isResourcesEmpty;

  /// Class constructor
  const OcptProductionPersonPickerDialog({
    super.key,
    required this.people,
    required this.isResourcesEmpty,
  });

  /// Create the state holding the search.
  @override
  State<OcptProductionPersonPickerDialog> createState() => _OcptProductionPersonPickerDialogState();

  /// Show the dialog over [people] and return the id picked, or null.
  static Future<String?> show(
    BuildContext context, {
    required List<OcptPerson> people,
    required bool isResourcesEmpty,
  }) => ocptShowPopupDialog<String>(
    context,
    builder: (context) =>
        OcptProductionPersonPickerDialog(people: people, isResourcesEmpty: isResourcesEmpty),
  );
}

/// The state of [OcptProductionPersonPickerDialog]: owns the search.
class _OcptProductionPersonPickerDialogState extends State<OcptProductionPersonPickerDialog> {
  /// What is typed in the search field.
  String _query = "";

  /// Build the dialog.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final matches = [
      for (final person in widget.people)
        if (_isMatch(tr, person)) person,
    ];

    return OcptPopupDialog(
      title: Text(tr.productionPersonPickerTitle),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              autofocus: true,
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search, size: 18),
                hintText: tr.productionPersonPickerSearchHint,
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: _ocptPersonPickerMaxListHeight),
                child: matches.isEmpty
                    ? Text(
                        _emptyMessage(tr),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: matches.length,
                        itemBuilder: (context, index) => _PersonRow(person: matches[index]),
                      ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => globalGetIt().get<OcptRouterManager>().pop(),
          child: Text(tr.productionPersonPickerCloseAction),
        ),
      ],
    );
  }

  /// Get what the empty list says: that the Resources hold nobody, that everybody is taking the
  /// task on already, or that the search matches nobody.
  String _emptyMessage(Tr tr) {
    if (widget.isResourcesEmpty) {
      return tr.productionPersonPickerNobody;
    }

    return widget.people.isEmpty
        ? tr.productionPersonPickerEveryoneAssigned
        : tr.productionPersonPickerNoResult;
  }

  /// Tell whether the name or a position of [person] matches the search.
  bool _isMatch(Tr tr, OcptPerson person) => [
    ocptProductionPersonLabel(tr, person),
    ...ocptProductionPersonPositions(tr, person).split(", "),
  ].any((label) => ocptCrewPositionSearchMatches(query: _query, label: label));
}

/// One person offered, with their positions.
class _PersonRow extends StatelessWidget {
  /// The person of the row.
  final OcptPerson person;

  /// Class constructor
  const _PersonRow({required this.person});

  /// Build the row, which pops the dialog with the person's id.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final positions = ocptProductionPersonPositions(tr, person);

    return InkWell(
      onTap: () => globalGetIt().get<OcptRouterManager>().pop<String>(person.id),
      mouseCursor: ocpt_theme.ocptClickableCursor,
      borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusSmall),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            OcptPersonAvatar(person: person, radius: 14),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ocptProductionPersonLabel(tr, person),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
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
          ],
        ),
      ),
    );
  }
}
