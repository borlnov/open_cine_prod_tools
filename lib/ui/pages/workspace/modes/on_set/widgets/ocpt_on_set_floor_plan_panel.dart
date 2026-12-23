// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_floor_plan.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';

/// The floor plan of the shot shown, in full, which can be panned and zoomed to read it.
///
/// It only reads: nothing of the plan can be edited from the set. A shot whose sequence has no
/// plan any more leaves the sheet empty under its header.
class OcptOnSetFloorPlanPanel extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetFloorPlanPanel({super.key, required this.state});

  /// Build the sheet as a [Column]: the header, then the plan.
  @override
  Widget build(BuildContext context) {
    final shot = state.shownShot;
    final sheet = shot == null ? null : state.floorPlanSheetOf(shot.id);

    return Column(
      children: [
        OcptOnSetSheetHeader(
          title: Tr.of(context).onSetFloorPlanTitle(sheet?.setName ?? ''),
          onClosed: () => context.read<OcptOnSetBloc>().add(const OcptOnSetPanelClosedEvent()),
        ),
        if (sheet != null)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: InteractiveViewer(maxScale: 6, child: OcptOnSetFloorPlan(sheet: sheet)),
            ),
          ),
      ],
    );
  }
}
