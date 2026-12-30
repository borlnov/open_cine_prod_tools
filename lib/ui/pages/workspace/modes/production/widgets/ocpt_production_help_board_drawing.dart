// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_board_card.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_help_sample.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';

/// The width the drawing is laid out at: three columns side by side.
const double _width = 540;

/// The drawing of the third page of the production help: the three columns of the board, a card in
/// each, and the two documents the mode exports.
class OcptProductionHelpBoardDrawing extends StatelessWidget {
  /// Class constructor
  const OcptProductionHelpBoardDrawing({super.key});

  /// Build the columns over the documents, shrunk to fit a narrow room.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final milestone = ocptProductionHelpMilestone(tr);
    final titles = {
      OcptTaskStatus.toDo: tr.productionHelpSampleTaskCafe,
      OcptTaskStatus.inProgress: tr.productionHelpSampleTaskCamera,
      OcptTaskStatus.done: tr.productionHelpSampleTaskPermit,
    };

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: _width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                for (final status in OcptTaskStatus.values)
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerLow,
                        border: Border.all(color: theme.colorScheme.outlineVariant),
                        borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusLarge),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 6,
                          children: [
                            Text(
                              ocptTaskStatusLabel(tr, status),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall,
                            ),
                            OcptProductionBoardCard(
                              task: ocptProductionHelpTask(
                                title: titles[status]!,
                                status: status,
                                deadline: DateTime(2026, 9, 21),
                              ),
                              milestone: milestone,
                              people: const [],
                              today: ocptProductionHelpToday,
                              isSelected: false,
                              hasMenu: false,
                              onTap: null,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                for (final (icon, label) in [
                  (Icons.picture_as_pdf_outlined, tr.productionExportTimelineTitle),
                  (Icons.table_chart_outlined, tr.productionExportWorkbookTitle),
                ])
                  OutlinedButton.icon(
                    onPressed: () {},
                    icon: Icon(icon, size: 16),
                    label: Text(label),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
