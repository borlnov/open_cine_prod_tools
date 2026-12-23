// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_all_shots_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_card_tracking_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_cards_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_continuity_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_day_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_devices_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_floor_plan_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_legend_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_new_shot_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_note_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_notes_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_photo_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_photo_source_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_photo_viewer_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_sheet_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sound_only_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_storyboard_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_takes_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_text_panel.dart';

/// Tell whether [panel] is one of the full-area viewers (a photo, a floor plan, a storyboard),
/// which stay over the whole area of the mode in every layout.
bool ocptOnSetPanelIsViewer(OcptOnSetPanel panel) => switch (panel) {
  OcptOnSetPanel.photoViewer || OcptOnSetPanel.floorPlan || OcptOnSetPanel.storyboard => true,
  _ => false,
};

/// Tell whether [panel] has a column of its own in the wide layout (the text, the continuity, the
/// takes and what is next up), where it never opens over the others.
bool ocptOnSetPanelHasColumn(OcptOnSetPanel panel) => switch (panel) {
  OcptOnSetPanel.text ||
  OcptOnSetPanel.continuity ||
  OcptOnSetPanel.takes ||
  OcptOnSetPanel.nextUp => true,
  _ => false,
};

/// The content of the sheet [OcptOnSetState.panel] names, wired to the mode: what a sheet shows,
/// whichever way the layout opens it (replacing the shot area, as a drawer, as a window).
///
/// It is nothing for [OcptOnSetPanel.none]. The text is the docked panel that fills the height it
/// is given; the phone layout stacks the short text sheet itself.
class OcptOnSetPanelContent extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetPanelContent({super.key, required this.state});

  /// Build the sheet of the open panel.
  @override
  Widget build(BuildContext context) {
    final modeBloc = context.read<OcptOnSetBloc>();

    return switch (state.panel) {
      OcptOnSetPanel.none => const SizedBox.shrink(),
      OcptOnSetPanel.day => OcptOnSetDaySheet(
        days: state.days,
        selectedDayId: state.selectedDayId,
        role: state.role,
        textSize: state.textSize,
        onDaySelected: (dayId) => modeBloc.add(OcptOnSetDaySelectedEvent(dayId: dayId)),
        onRoleSelected: (role) => modeBloc.add(OcptOnSetRoleSelectedEvent(role: role)),
        onTextSizeSelected: (size) => modeBloc.add(OcptOnSetTextSizeSelectedEvent(textSize: size)),
        isTrackingCards: state.tracksMediaOffload,
        isCardTrackingAfterRoles:
            state.role == OcptOnSetRole.cinematographer || state.role == OcptOnSetRole.sound,
        onCardTrackingRequested: () =>
            modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.cardTracking)),
        onClosed: () => modeBloc.add(const OcptOnSetPanelClosedEvent()),
      ),
      OcptOnSetPanel.nextUp => OcptOnSetNextUpPanel(state: state),
      OcptOnSetPanel.takes => OcptOnSetTakesPanel(state: state),
      OcptOnSetPanel.legend => OcptOnSetLegendSheet(
        onClosed: () => modeBloc.add(const OcptOnSetPanelClosedEvent()),
      ),
      OcptOnSetPanel.devices => OcptOnSetDevicesPanel(state: state),
      OcptOnSetPanel.soundOnlyKinds ||
      OcptOnSetPanel.soundOnly => OcptOnSetSoundOnlyPanel(state: state),
      OcptOnSetPanel.notes => OcptOnSetNotesPanel(state: state),
      OcptOnSetPanel.newShot => OcptOnSetNewShotPanel(state: state),
      OcptOnSetPanel.shotSheet => OcptOnSetShotSheetPanel(state: state),
      OcptOnSetPanel.text => OcptOnSetTextPanel(state: state, isDocked: true),
      OcptOnSetPanel.continuity => OcptOnSetContinuityPanel(state: state),
      OcptOnSetPanel.note => OcptOnSetNotePanel(state: state),
      OcptOnSetPanel.photoSource => OcptOnSetPhotoSourceSheet(
        onSourceSelected: (source) => context.read<OcptOnSetPhotosBloc>().add(
          OcptOnSetPhotoSourceChosenEvent(source: source),
        ),
        onClosed: () =>
            context.read<OcptOnSetPhotosBloc>().add(const OcptOnSetPhotoSourceClosedEvent()),
      ),
      OcptOnSetPanel.photo => OcptOnSetPhotoPanel(state: state),
      OcptOnSetPanel.photoViewer => OcptOnSetPhotoViewerPanel(state: state),
      OcptOnSetPanel.allShots => OcptOnSetAllShotsPanel(state: state),
      OcptOnSetPanel.floorPlan => OcptOnSetFloorPlanPanel(state: state),
      OcptOnSetPanel.storyboard => OcptOnSetStoryboardPanel(state: state),
      OcptOnSetPanel.cardTracking => OcptOnSetCardTrackingPanel(state: state),
      OcptOnSetPanel.cards => OcptOnSetCardsPanel(state: state),
    };
  }
}
