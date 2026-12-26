// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_centre_view.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_view_switch.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_view_switch_segment.dart';

/// The drawing of the help page on the board and the floor plans: the switch of the centre view,
/// and what each of its two last buttons shows.
class OcptShotListHelpViewsDrawing extends StatelessWidget {
  /// Class constructor
  const OcptShotListHelpViewsDrawing({super.key});

  /// Build the switch over the two pictures as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The segments cannot wrap: they are scaled down where a phone is too narrow for them.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: OcptViewSwitch<OcptShotListCentreView>(
            value: OcptShotListCentreView.board,
            onChanged: (_) {},
            segments: [
              OcptViewSwitchSegment(
                value: OcptShotListCentreView.table,
                label: tr.shotListBoardTableSegmentLabel,
              ),
              OcptViewSwitchSegment(
                value: OcptShotListCentreView.board,
                label: tr.shotListBoardBoardSegmentLabel,
              ),
              OcptViewSwitchSegment(
                value: OcptShotListCentreView.floorPlans,
                label: tr.shotListFloorPlanSegmentLabel,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        const Row(
          children: [
            Expanded(
              child: _Picture(
                icons: [Icons.image_outlined, Icons.image_outlined, Icons.image_outlined],
              ),
            ),
            SizedBox(width: 10),
            Expanded(child: _Picture(icons: [Icons.videocam_outlined, Icons.person_outline])),
          ],
        ),
      ],
    );
  }
}

/// A framed picture holding a few icons in a row.
class _Picture extends StatelessWidget {
  /// The icons the picture holds.
  final List<IconData> icons;

  /// Class constructor
  const _Picture({required this.icons});

  /// Build the picture as an outlined, rounded box.
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [for (final icon in icons) Icon(icon, color: scheme.onSurfaceVariant)],
        ),
      ),
    );
  }
}
