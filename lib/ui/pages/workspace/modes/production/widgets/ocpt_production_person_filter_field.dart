// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_person_filter.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';

/// The width of the person filter, at which a long name is cut.
const double _ocptProductionFilterWidth = 200;

/// The drop-down choosing whose tasks are shown: everyone, nobody's, or one of the people who take
/// a task on.
class OcptProductionPersonFilterField extends StatelessWidget {
  /// The filter in place.
  final OcptProductionPersonFilter filter;

  /// The people who take a task on.
  final List<OcptPerson> assignees;

  /// Called with the filter picked.
  final ValueChanged<OcptProductionPersonFilter> onSelected;

  /// Class constructor
  const OcptProductionPersonFilterField({
    super.key,
    required this.filter,
    required this.assignees,
    required this.onSelected,
  });

  /// Build the person filter as a [DropdownButton].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final entries = <OcptProductionPersonFilter, String>{
      const OcptProductionEveryoneFilter(): tr.productionFilterEveryone,
      const OcptProductionUnassignedFilter(): tr.productionFilterUnassigned,
      for (final person in assignees)
        OcptProductionAssigneeFilter(person.id): ocptProductionPersonLabel(tr, person),
    };

    return Tooltip(
      message: tr.productionFilterTooltip,
      child: SizedBox(
        width: _ocptProductionFilterWidth,
        child: DropdownButton<OcptProductionPersonFilter>(
          isExpanded: true,
          isDense: true,
          value: entries.containsKey(filter) ? filter : null,
          items: [
            for (final entry in entries.entries)
              DropdownMenuItem(
                value: entry.key,
                child: Text(entry.value, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (value) {
            if (value != null) {
              onSelected(value);
            }
          },
        ),
      ),
    );
  }
}
