// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_bottom_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_central_gesture.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_overlays.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_panel_content.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_area.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_text_panel.dart';

/// The day of the phone and of the portrait layouts: the area above the bottom bar, then the bar.
///
/// On a phone a sheet replaces the shot area (the short text sheet is stacked over it). In the
/// portrait layout the shot area keeps the whole width and a sheet opens as a drawer over its
/// right [OcptOnSetDrawer.widthFactor], except the viewers, which cover the area.
class OcptOnSetBarredDay extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// The state of the takes view.
  final OcptOnSetTakesState takesState;

  /// Whether a sheet opens as a drawer beside the shot area instead of replacing it.
  final bool isPortrait;

  /// Class constructor
  const OcptOnSetBarredDay({
    super.key,
    required this.state,
    required this.takesState,
    required this.isPortrait,
  });

  /// Build the area, then the bar under it.
  @override
  Widget build(BuildContext context) {
    final modeBloc = context.read<OcptOnSetBloc>();
    final gesture = ocptOnSetCentralGestureOf(context, state, takesState);
    final panel = state.panel;
    final shotArea = OcptOnSetShotArea(
      state: state,
      takesState: takesState,
      shot: state.shownShot,
      liveShot: state.liveShot,
      isReadOnly: state.isReadOnly,
    );

    final Widget area;
    if (isPortrait) {
      area = Stack(
        children: [
          Positioned.fill(child: shotArea),
          if (ocptOnSetPanelIsViewer(panel))
            Positioned.fill(
              child: Material(
                color: Theme.of(context).colorScheme.surface,
                child: OcptOnSetPanelContent(state: state),
              ),
            )
          else if (panel != OcptOnSetPanel.none)
            Positioned.fill(
              child: OcptOnSetDrawer(child: OcptOnSetPanelContent(state: state)),
            ),
        ],
      );
    } else {
      area = switch (panel) {
        OcptOnSetPanel.none => shotArea,
        OcptOnSetPanel.text => Stack(
          children: [
            Positioned.fill(child: shotArea),
            OcptOnSetTextPanel(state: state),
          ],
        ),
        _ => OcptOnSetPanelContent(state: state),
      };
    }

    final isContinuityOpen = panel == OcptOnSetPanel.continuity || panel == OcptOnSetPanel.note;

    return Column(
      children: [
        Expanded(child: area),
        OcptOnSetBottomBar(
          gestureLabel: gesture?.label,
          gestureIcon: gesture?.icon,
          onGestureRequested: gesture?.onPressed,
          isTakesOpen: panel == OcptOnSetPanel.takes,
          onTakesRequested: () =>
              modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.takes)),
          isTextOpen: panel == OcptOnSetPanel.text,
          onTextRequested: () =>
              modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.text)),
          isContinuityOpen: isContinuityOpen,
          onContinuityRequested: () => context.read<OcptOnSetNotesBloc>().add(
            isContinuityOpen
                ? const OcptOnSetNotesClosedEvent()
                : const OcptOnSetNotesOpenedEvent(),
          ),
          isNextUpOpen: panel == OcptOnSetPanel.nextUp,
          onNextUpRequested: () =>
              modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.nextUp)),
        ),
      ],
    );
  }
}
