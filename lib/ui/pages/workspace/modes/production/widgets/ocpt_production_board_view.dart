// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_rows.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';

/// The board view of the production mode, so far its tasks as one list under a heading per status.
class OcptProductionBoardView extends StatelessWidget {
  /// The mode's state.
  final OcptProductionState state;

  /// Called with the id of the task tapped.
  final ValueChanged<String> onTaskSelected;

  /// Class constructor
  const OcptProductionBoardView({super.key, required this.state, required this.onTaskSelected});

  /// Build the board as a [ListView].
  @override
  Widget build(BuildContext context) {
    final board = ocptProductionBoard(plan: state.plan, filter: state.filter);
    final tr = Tr.of(context);

    return ListView(
      children: [
        for (final column in board.entries) ...[
          ListTile(
            dense: true,
            title: Text(
              ocptTaskStatusLabel(tr, column.key),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          for (final task in column.value)
            ListTile(
              dense: true,
              title: Text(
                ocptTaskTitleLabel(tr, task),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => onTaskSelected(task.id),
            ),
        ],
      ],
    );
  }
}
