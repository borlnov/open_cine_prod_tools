// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_bar_style.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_timeline_shapes.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// What the colours of the production's timeline mean.
class OcptProductionTimelineLegend extends StatelessWidget {
  /// Class constructor
  const OcptProductionTimelineLegend({super.key});

  /// Build the legend as a [Wrap].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final warning = ocptWarningColor(context);

    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      width: double.infinity,
      child: Wrap(
        spacing: 14,
        runSpacing: 4,
        children: [
          for (final status in OcptTaskStatus.values)
            _LegendEntry(
              label: ocptTaskStatusLabel(tr, status),
              swatch: OcptProductionTimelineBarShape(
                style: OcptProductionTimelineBarStyle.of(
                  context,
                  status: status,
                  isLate: false,
                  isAfterMilestone: false,
                ),
                isHighlighted: false,
              ),
            ),
          _LegendEntry(
            label: tr.productionTimelineLegendLate,
            swatch: OcptProductionTimelineBarShape(
              style: OcptProductionTimelineBarStyle.of(
                context,
                status: OcptTaskStatus.toDo,
                isLate: true,
                isAfterMilestone: false,
              ),
              isHighlighted: false,
            ),
          ),
          _LegendEntry(
            label: tr.productionTimelineAfterMilestonePill,
            swatch: OcptProductionTimelineBarShape(
              style: OcptProductionTimelineBarStyle.of(
                context,
                status: OcptTaskStatus.toDo,
                isLate: false,
                isAfterMilestone: true,
              ),
              isHighlighted: false,
            ),
          ),
          _LegendEntry(
            label: tr.productionTimelineLegendShooting,
            swatch: DecoratedBox(
              decoration: BoxDecoration(
                color: warning.withValues(alpha: 0.16),
                border: Border.all(color: warning),
              ),
            ),
          ),
          _LegendEntry(
            label: tr.productionTodayAction,
            swatch: Center(
              child: SizedBox(
                width: 2,
                height: 10,
                child: ColoredBox(color: theme.colorScheme.primary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One swatch of the legend and its words.
class _LegendEntry extends StatelessWidget {
  /// The words.
  final String label;

  /// What is drawn before them.
  final Widget swatch;

  /// Class constructor
  const _LegendEntry({required this.label, required this.swatch});

  /// Build the entry as a [Row].
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(width: 18, height: 10, child: swatch),
      const SizedBox(width: 6),
      Flexible(child: Text(label, style: Theme.of(context).textTheme.labelSmall)),
    ],
  );
}
