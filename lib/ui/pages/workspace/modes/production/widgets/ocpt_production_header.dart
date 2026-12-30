// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_person_filter.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_scale.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_zoom.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_new_menu.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_person_filter_field.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_view_switch.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_view_switch_segment.dart';

/// The header of the production mode: the view switch, the zoom and `Today` for the timeline, the
/// person filter, and `New`.
class OcptProductionHeader extends StatelessWidget {
  /// The central view shown.
  final OcptProductionView view;

  /// How wide a day of the timeline is, in logical pixels.
  final double dayWidth;

  /// Whose tasks are shown.
  final OcptProductionPersonFilter filter;

  /// The people who take a task on.
  final List<OcptPerson> assignees;

  /// Called with the view picked.
  final ValueChanged<OcptProductionView> onViewSelected;

  /// Called with the width of a day picked.
  final ValueChanged<double> onDayWidthSelected;

  /// Called when `Today` is pressed.
  final VoidCallback onTodayRequested;

  /// Called with the filter picked.
  final ValueChanged<OcptProductionPersonFilter> onFilterSelected;

  /// Asks for a new task, or null to withhold `New`.
  final VoidCallback? onTaskCreationRequested;

  /// Asks for a new milestone, or null to withhold `New`.
  final VoidCallback? onMilestoneCreationRequested;

  /// Whether `New` is left to the floating button.
  final bool isCompact;

  /// Class constructor
  const OcptProductionHeader({
    super.key,
    required this.view,
    required this.dayWidth,
    required this.filter,
    required this.assignees,
    required this.onViewSelected,
    required this.onDayWidthSelected,
    required this.onTodayRequested,
    required this.onFilterSelected,
    required this.onTaskCreationRequested,
    required this.onMilestoneCreationRequested,
    required this.isCompact,
  });

  /// Build the header as a [Row].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final onTask = onTaskCreationRequested;
    final onMilestone = onMilestoneCreationRequested;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              // A switch whose labels do not fit a line of their own is scaled down to it.
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: OcptViewSwitch<OcptProductionView>(
                    segments: [
                      OcptViewSwitchSegment(
                        value: OcptProductionView.timeline,
                        label: tr.productionViewTimeline,
                      ),
                      OcptViewSwitchSegment(
                        value: OcptProductionView.board,
                        label: tr.productionViewBoard,
                      ),
                    ],
                    value: view,
                    onChanged: onViewSelected,
                  ),
                ),
                if (view == OcptProductionView.timeline) ...[
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: [
                        // Neither is highlighted at a width that is not theirs.
                        OcptViewSwitch<OcptProductionZoom?>(
                          segments: [
                            OcptViewSwitchSegment(
                              value: OcptProductionZoom.weeks,
                              label: tr.productionZoomWeeks,
                            ),
                            OcptViewSwitchSegment(
                              value: OcptProductionZoom.months,
                              label: tr.productionZoomMonths,
                            ),
                          ],
                          value: OcptProductionZoom.values
                              .where((zoom) => zoom.dayWidth == dayWidth)
                              .firstOrNull,
                          onChanged: (zoom) => onDayWidthSelected(zoom!.dayWidth),
                        ),
                        // A pinch zooms on a phone.
                        if (!ocptIsPhoneWidth(MediaQuery.sizeOf(context).width)) ...[
                          _ZoomButton(
                            icon: Icons.remove,
                            tooltip: tr.productionZoomOutAction,
                            onPressed: dayWidth <= ocptProductionMinDayWidth
                                ? null
                                : () => onDayWidthSelected(dayWidth / ocptProductionZoomStep),
                          ),
                          _ZoomButton(
                            icon: Icons.add,
                            tooltip: tr.productionZoomInAction,
                            onPressed: dayWidth >= ocptProductionMaxDayWidth
                                ? null
                                : () => onDayWidthSelected(dayWidth * ocptProductionZoomStep),
                          ),
                        ],
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: onTodayRequested,
                    child: Text(tr.productionTodayAction),
                  ),
                ],
                OcptProductionPersonFilterField(
                  filter: filter,
                  assignees: assignees,
                  onSelected: onFilterSelected,
                ),
              ],
            ),
          ),
          if (!isCompact && onTask != null && onMilestone != null) ...[
            const SizedBox(width: 12),
            MenuAnchor(
              menuChildren: ocptProductionNewMenuEntries(
                tr,
                onTaskCreationRequested: onTask,
                onMilestoneCreationRequested: onMilestone,
              ),
              builder: (context, controller, _) => FilledButton.icon(
                onPressed: () => controller.isOpen ? controller.close() : controller.open(),
                icon: const Icon(Icons.add, size: 16),
                label: Text(tr.productionNewAction),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A button zooming the timeline by one step.
class _ZoomButton extends StatelessWidget {
  /// Its icon.
  final IconData icon;

  /// Its tooltip.
  final String tooltip;

  /// Called when it is pressed, or null at the limit.
  final VoidCallback? onPressed;

  /// Class constructor
  const _ZoomButton({required this.icon, required this.tooltip, required this.onPressed});

  /// Build the button as an [IconButton].
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Icon(icon, size: 16),
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
    visualDensity: VisualDensity.compact,
  );
}
