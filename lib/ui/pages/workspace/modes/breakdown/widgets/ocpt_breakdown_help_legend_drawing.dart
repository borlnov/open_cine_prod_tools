// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_breakdown_palette.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_breakdown_legend.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_centre_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_target_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_category_legend.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_view_switch.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_view_switch_segment.dart';

/// The width of the drawn legend, in logical pixels.
const double _ocptBreakdownHelpLegendWidth = 210;

/// The categories the drawn legend lists, with how many elements each holds.
const List<(OcptElementCategory, int)> _ocptBreakdownHelpLegendRows = [
  (OcptElementCategory.prop, 3),
  (OcptElementCategory.costume, 2),
  (OcptElementCategory.vehicle, 1),
];

/// The drawing of the help page on the legend and the recap: the legend with one category hidden,
/// and the switch of the centre on its recap.
class OcptBreakdownHelpLegendDrawing extends StatelessWidget {
  /// Class constructor
  const OcptBreakdownHelpLegendDrawing({super.key});

  /// Build the legend and the switch as a [Wrap], so that they sit side by side where there is
  /// room.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 24,
      runSpacing: 12,
      children: [
        Container(
          width: _ocptBreakdownHelpLegendWidth,
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(6),
          ),
          child: OcptBreakdownCategoryLegend(
            entries: [
              for (final (category, count) in _ocptBreakdownHelpLegendRows)
                OcptBreakdownLegendEntry(
                  kind: OcptBreakdownTargetKind.element,
                  category: category,
                  color: ocptBreakdownColorOf(
                    kind: OcptBreakdownTargetKind.element,
                    category: category,
                  ),
                  count: count,
                ),
            ],
            hiddenKeys: const {(OcptBreakdownTargetKind.element, OcptElementCategory.costume)},
            onEntryToggled: (key) {},
            onShowAllRequested: () {},
          ),
        ),
        // Scaled down on a window too narrow for its two labels side by side.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: OcptViewSwitch<OcptBreakdownCentreView>(
            value: OcptBreakdownCentreView.recap,
            onChanged: (view) {},
            segments: [
              OcptViewSwitchSegment(
                value: OcptBreakdownCentreView.script,
                label: tr.breakdownHeaderScriptSegmentLabel,
              ),
              OcptViewSwitchSegment(
                value: OcptBreakdownCentreView.recap,
                label: tr.breakdownHeaderRecapSegmentLabel,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
