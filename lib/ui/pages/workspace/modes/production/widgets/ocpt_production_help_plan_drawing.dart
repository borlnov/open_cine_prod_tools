// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_board_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_help_sample.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_popup.dart';

/// The width the drawing is laid out at.
const double _width = 340;

/// The drawing of the first page of the production help: the new button (the floating one where the
/// room is short) with its two entries, and a task under its milestone.
class OcptProductionHelpPlanDrawing extends StatelessWidget {
  /// Class constructor
  const OcptProductionHelpPlanDrawing({super.key});

  /// Build the button and its menu over a card, shrunk to fit a narrow room.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: _width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: ocptIsCompactWidth(MediaQuery.sizeOf(context).width)
                  ? FloatingActionButton(
                      heroTag: null,
                      onPressed: () {},
                      tooltip: tr.productionNewAction,
                      child: const Icon(Icons.add),
                    )
                  : FilledButton.icon(
                      onPressed: () {},
                      icon: const Icon(Icons.add, size: 16),
                      label: Text(tr.productionNewAction),
                    ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: OcptModeHelpPopup(
                children: [
                  PopupMenuItem<void>(
                    child: Row(
                      spacing: 8,
                      children: [
                        const Icon(Icons.task_alt, size: 16),
                        Text(tr.productionNewTaskAction),
                      ],
                    ),
                  ),
                  PopupMenuItem<void>(
                    child: Row(
                      spacing: 8,
                      children: [
                        const Icon(Icons.diamond_outlined, size: 16),
                        Text(tr.productionNewMilestoneAction),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            OcptProductionBoardCard(
              task: ocptProductionHelpTask(
                title: tr.productionHelpSampleTaskPermit,
                status: OcptTaskStatus.inProgress,
                deadline: DateTime(2026, 9, 21),
              ),
              milestone: ocptProductionHelpMilestone(tr),
              people: const [],
              today: ocptProductionHelpToday,
              isSelected: true,
              hasMenu: false,
              onTap: null,
            ),
          ],
        ),
      ),
    );
  }
}
