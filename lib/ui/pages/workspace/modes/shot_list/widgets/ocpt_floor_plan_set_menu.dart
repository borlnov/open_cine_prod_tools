// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/models/ocpt_floor_plan_set.dart';

/// The set whose plan is read: its name alone while the sequence has one set, a menu of the sets
/// once it has several.
class OcptFloorPlanSetMenu extends StatelessWidget {
  /// The sets of the selected sequence.
  final List<OcptFloorPlanSet> sets;

  /// The set shown, one of [sets].
  final OcptFloorPlanSet selectedSet;

  /// Called with the id of the set picked in the menu.
  final ValueChanged<String> onSetSelected;

  /// Class constructor
  const OcptFloorPlanSetMenu({
    super.key,
    required this.sets,
    required this.selectedSet,
    required this.onSetSelected,
  });

  /// Build the name, or the button opening the menu.
  @override
  Widget build(BuildContext context) {
    final name = Text(
      selectedSet.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.titleSmall,
    );
    if (sets.length < 2) {
      return name;
    }

    return PopupMenuButton<String>(
      tooltip: "",
      initialValue: selectedSet.id,
      onSelected: onSetSelected,
      itemBuilder: (context) => [
        for (final set in sets) PopupMenuItem<String>(value: set.id, child: Text(set.name)),
      ],
      borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusMedium),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: name),
            const Icon(Icons.arrow_drop_down, size: 20),
          ],
        ),
      ),
    );
  }
}
