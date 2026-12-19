// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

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
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_draft_guard.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_overlays.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_panel_content.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_exits.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_frame.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_area.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_text_panel.dart';

/// The day of the phone and of the portrait layouts: the area above the bottom bar, then the bar.
///
/// On a phone a sheet opens over the shot area as a bottom sheet (`OcptOnSetSheetFrame`): a scrim
/// over the area, whose banner stays in view, and the bar stays usable under it. In the portrait
/// layout the shot area keeps the whole width and a sheet opens as a drawer under the banner, over
/// the right [OcptOnSetDrawer.widthFactor] of the area at most, with no scrim, so the shot body
/// stays whole and usable beside it. The viewers cover the area in both.
class OcptOnSetBarredDay extends StatefulWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// The state of the takes view.
  final OcptOnSetTakesState takesState;

  /// Whether a sheet opens as a drawer beside the shot area instead of over it.
  final bool isPortrait;

  /// Class constructor
  const OcptOnSetBarredDay({
    super.key,
    required this.state,
    required this.takesState,
    required this.isPortrait,
  });

  /// Create the state holding the key of the banner.
  @override
  State<OcptOnSetBarredDay> createState() => _OcptOnSetBarredDayState();
}

/// The state of [OcptOnSetBarredDay]: the key of the banner, which the sheet stops under.
class _OcptOnSetBarredDayState extends State<OcptOnSetBarredDay> {
  /// The key of the head of the shot area.
  final GlobalKey _bannerKey = GlobalKey();

  /// Build the area, then the bar under it.
  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final takesState = widget.takesState;
    final modeBloc = context.read<OcptOnSetBloc>();
    void close() => modeBloc.add(const OcptOnSetPanelClosedEvent());
    final gesture = ocptOnSetCentralGestureOf(context, state, takesState);
    final panel = state.panel;
    final hasDrawer =
        widget.isPortrait && !ocptOnSetPanelIsViewer(panel) && panel != OcptOnSetPanel.none;
    final isCovered =
        ocptOnSetPanelIsViewer(panel) || (!widget.isPortrait && panel != OcptOnSetPanel.none);
    OcptOnSetShotArea shotAreaFor(double width) => OcptOnSetShotArea(
      state: state,
      takesState: takesState,
      shot: state.shownShot,
      liveShot: state.liveShot,
      isReadOnly: state.isReadOnly,
      bannerKey: _bannerKey,
      bodyEndInset: hasDrawer ? ocptOnSetDrawerWidthOf(width) : 0,
    );

    final Widget area = LayoutBuilder(
      builder: (context, constraints) => Stack(
        children: [
          // What a sheet covers is neither read nor reached by the keyboard under it.
          Positioned.fill(
            child: ExcludeSemantics(
              excluding: isCovered,
              child: ExcludeFocus(excluding: isCovered, child: shotAreaFor(constraints.maxWidth)),
            ),
          ),
          if (ocptOnSetPanelIsViewer(panel))
            Positioned.fill(
              child: Material(
                color: Theme.of(context).colorScheme.surface,
                child: OcptOnSetClosableSheet(
                  panel: panel,
                  onClosedFallback: close,
                  child: OcptOnSetPanelContent(state: state),
                ),
              ),
            )
          else if (panel != OcptOnSetPanel.none)
            Positioned.fill(
              child: widget.isPortrait
                  ? OcptOnSetDrawer(
                      bannerKey: _bannerKey,
                      onClosedFallback: close,
                      panel: panel,
                      child: OcptOnSetPanelContent(state: state),
                    )
                  : OcptOnSetSheetFrame(
                      key: const ValueKey('on-set-sheet'),
                      isShort: panel == OcptOnSetPanel.text,
                      bannerKey: _bannerKey,
                      onClosedFallback: close,
                      panel: panel,
                      child: panel == OcptOnSetPanel.text
                          ? OcptOnSetTextPanel(state: state)
                          : OcptOnSetPanelContent(state: state),
                    ),
            ),
        ],
      ),
    );

    final isContinuityOpen = panel == OcptOnSetPanel.continuity || panel == OcptOnSetPanel.note;

    return Column(
      children: [
        Expanded(child: area),
        OcptOnSetBottomBar(
          gestureLabel: gesture?.label,
          gestureIcon: gesture?.icon,
          onGestureRequested: gesture?.onPressed,
          isTakesOpen: panel == OcptOnSetPanel.takes,
          onTakesRequested: () => unawaited(
            ocptOnSetLeaveAfterAsking(
              context,
              state,
              () => modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.takes)),
            ),
          ),
          isTextOpen: panel == OcptOnSetPanel.text,
          onTextRequested: () => unawaited(
            ocptOnSetLeaveAfterAsking(
              context,
              state,
              () => modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.text)),
            ),
          ),
          isContinuityOpen: isContinuityOpen,
          onContinuityRequested: () => unawaited(
            ocptOnSetLeaveAfterAsking(
              context,
              state,
              () => context.read<OcptOnSetNotesBloc>().add(
                isContinuityOpen
                    ? const OcptOnSetNotesClosedEvent()
                    : const OcptOnSetNotesOpenedEvent(),
              ),
            ),
          ),
          isNextUpOpen: panel == OcptOnSetPanel.nextUp,
          onNextUpRequested: () => unawaited(
            ocptOnSetLeaveAfterAsking(
              context,
              state,
              () => modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.nextUp)),
            ),
          ),
        ),
      ],
    );
  }
}
