// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_mode_help_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_bar_style.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_shapes.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_key_cap.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The width the drawing is laid out at.
const double _width = 420;

/// The width of the names of the rows.
const double _labelWidth = 170;

/// The height of a row.
const double _rowHeight = 32;

/// The drawing of the second page of the production help: a milestone and three tasks as bars over
/// a shooting day and the line of today, one of them selected, with the grips a finger drags or the
/// keys that move it.
class OcptProductionHelpTimelineDrawing extends StatelessWidget {
  /// Class constructor
  const OcptProductionHelpTimelineDrawing({super.key});

  /// Build the rows over the days, shrunk to fit a narrow room.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final scheme = Theme.of(context).colorScheme;
    final warning = ocptWarningColor(context);
    final isTouch = ocptProductionHelpIsTouch(context);
    const barsWidth = _width - _labelWidth;
    final rows = [
      (
        name: tr.productionHelpSampleTaskPermit,
        status: OcptTaskStatus.done,
        left: 8.0,
        width: 60.0,
      ),
      (
        name: tr.productionHelpSampleTaskCamera,
        status: OcptTaskStatus.inProgress,
        left: 70.0,
        width: 90.0,
      ),
      (name: tr.productionHelpSampleTaskCafe, status: OcptTaskStatus.toDo, left: 20.0, width: 70.0),
    ];

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: _width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            Stack(
              children: [
                Positioned(
                  left: _labelWidth + 180,
                  width: 36,
                  top: 0,
                  bottom: 0,
                  child: ColoredBox(color: warning.withValues(alpha: 0.16)),
                ),
                Positioned(
                  left: _labelWidth + 60,
                  width: 2,
                  top: 0,
                  bottom: 0,
                  child: ColoredBox(color: scheme.primary),
                ),
                Column(
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          width: _labelWidth,
                          height: _rowHeight,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              tr.productionHelpSampleMilestone,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                        const SizedBox(width: 190),
                        const SizedBox.square(
                          dimension: 13,
                          child: OcptProductionTimelineDiamond(isHighlighted: false),
                        ),
                      ],
                    ),
                    for (final (index, row) in rows.indexed)
                      Row(
                        children: [
                          SizedBox(
                            width: _labelWidth,
                            child: Padding(
                              padding: const EdgeInsets.only(left: 12, right: 8),
                              child: Text(
                                row.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: barsWidth,
                            height: _rowHeight,
                            child: Stack(
                              children: [
                                Positioned(
                                  left: row.left,
                                  width: row.width,
                                  top: 7,
                                  bottom: 7,
                                  child: OcptProductionTimelineBarShape(
                                    style: OcptProductionTimelineBarStyle.of(
                                      context,
                                      status: row.status,
                                      isLate: false,
                                      isAfterMilestone: false,
                                    ),
                                    isHighlighted: index == 1,
                                  ),
                                ),
                                if (isTouch && index == 1) ...[
                                  Positioned(
                                    left: row.left - 12,
                                    width: 8,
                                    top: 0,
                                    bottom: 0,
                                    child: const OcptProductionTimelineGrip(
                                      alignment: Alignment.center,
                                      inset: 0,
                                    ),
                                  ),
                                  Positioned(
                                    left: row.left + row.width + 4,
                                    width: 8,
                                    top: 0,
                                    bottom: 0,
                                    child: const OcptProductionTimelineGrip(
                                      alignment: Alignment.center,
                                      inset: 0,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
            if (!isTouch)
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 8,
                children: [
                  OcptModeHelpKeyCap(label: "←"),
                  OcptModeHelpKeyCap(label: "→"),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
