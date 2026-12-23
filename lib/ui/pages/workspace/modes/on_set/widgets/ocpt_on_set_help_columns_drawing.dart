// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_surfaces.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_side_segment.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_central_gesture.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_head.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_help_next_up.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_help_shot_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_segment_label.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_wide_day.dart';

/// The drawing of the third page of the help of the on-set mode on the wide layout, which has no
/// bottom bar: `Next up` as the column on the left, the banner of the centre with the big central
/// button of the role beside it, and the three segments `Text`, `Continuity` and `Takes` of the
/// column on the right.
class OcptOnSetHelpColumnsDrawing extends StatelessWidget {
  /// The big button of the role.
  final OcptOnSetCentralGesture gesture;

  /// Class constructor
  const OcptOnSetHelpColumnsDrawing({super.key, required this.gesture});

  /// Build the columns.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const OcptOnSetHelpNextUp(isColumn: true, hasDivider: false),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: Theme.of(context).colorScheme.onSetHairline),
                  ),
                ),
                child: OcptOnSetHead(
                  gesture: OcptOnSetHeadGesture(gesture: gesture),
                  isConsulted: false,
                  banner: OcptOnSetShotBanner(
                    hasOwnStrip: false,
                    shot: ocptOnSetHelpSampleShot(tr.onSetHelpSampleShotSize),
                    isConsulted: false,
                  ),
                ),
              ),
            ),
          ],
        ),
        Padding(
          padding: EdgeInsets.all(metrics.gap * 1.5),
          child: SegmentedButton<OcptOnSetSideSegment>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: OcptOnSetSideSegment.text,
                label: OcptOnSetSegmentLabel(tr.onSetTextAccess),
              ),
              ButtonSegment(
                value: OcptOnSetSideSegment.continuity,
                label: OcptOnSetSegmentLabel(tr.onSetContinuityAccess),
              ),
              ButtonSegment(
                value: OcptOnSetSideSegment.takes,
                label: OcptOnSetSegmentLabel(tr.onSetTakesAccess),
              ),
            ],
            selected: const {OcptOnSetSideSegment.takes},
            onSelectionChanged: (_) {},
          ),
        ),
      ],
    );
  }
}
