// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_floor_plan.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_role_parts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_storyboard_strip.dart';

/// The body of a role that reads the pictures of a shot, its storyboard strip and its floor plan,
/// between the blocks it has of its own.
///
/// It is one column, [before], the pictures then [after]. A wide body from [splitFrom] on whose
/// shot has a floor plan is split in two halves instead, [before] and [after] on the left and the
/// pictures on the right. Without a floor plan it stays one column, since half of it would be left
/// all but empty. A shot with no panel and no floor plan, or no shot, leaves no room empty.
class OcptOnSetPicturesBody extends StatelessWidget {
  /// The height of the floor plan, in logical pixels.
  static const double floorPlanHeight = 200;

  /// The height of the floor plan when the body is [isWide] and the pictures have the room, in
  /// logical pixels.
  static const double wideFloorPlanHeight = 360;

  /// The width of the body from which a wide one is split in two halves around a floor plan, in
  /// logical pixels: under it, each half would be narrower than a phone.
  static const double splitFrom = 720;

  /// The mode's state.
  final OcptOnSetState state;

  /// The shot whose pictures are shown, or null while there is none.
  final OcptShot? shot;

  /// Whether the body is the centre of the wide layout, whose floor plan is larger.
  final bool isWide;

  /// The blocks above the pictures, from top to bottom.
  final List<Widget> before;

  /// The blocks under the pictures, from top to bottom.
  final List<Widget> after;

  /// Class constructor
  const OcptOnSetPicturesBody({
    super.key,
    required this.state,
    required this.shot,
    required this.isWide,
    this.before = const [],
    this.after = const [],
  });

  /// Build the body as one scrolling [OcptOnSetRoleColumn], or two side by side.
  @override
  Widget build(BuildContext context) {
    final current = shot;
    final sheet = current == null ? null : state.floorPlanSheetOf(current.id);
    final modeBloc = context.read<OcptOnSetBloc>();
    final pictures = <Widget>[
      if (current != null && state.storyboardPanelsByShotId.containsKey(current.id))
        OcptOnSetStoryboardStrip(state: state, shot: current),
      if (sheet != null)
        SizedBox(
          height: isWide ? wideFloorPlanHeight : floorPlanHeight,
          child: OcptOnSetFloorPlan(
            sheet: sheet,
            onTapped: () =>
                modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.floorPlan)),
          ),
        ),
    ];

    final column = OcptOnSetRoleColumn(children: [...before, ...pictures, ...after]);
    if (!isWide || sheet == null) {
      return column;
    }

    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < splitFrom
          ? column
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: OcptOnSetRoleColumn(children: [...before, ...after])),
                Expanded(child: OcptOnSetRoleColumn(children: pictures)),
              ],
            ),
    );
  }
}
