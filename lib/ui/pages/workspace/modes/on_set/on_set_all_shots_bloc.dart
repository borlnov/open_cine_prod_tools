// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_all_shots_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_all_shots_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

/// The bloc of the "All shots" sheet of the on-set mode: the list of every shot of the project, to
/// look at another one than the shot shown.
///
/// It writes nothing. It remembers the sheet the list was opened from (the text, the continuity
/// view, the takes), what the list is narrowed to, and, when a shot is chosen, asks the mode to
/// look at it and to open the sheet the person came from again, which then speaks of that shot.
class OcptOnSetAllShotsBloc
    extends AbsOcptViewBloc<OcptOnSetAllShotsState, OcptOnSetState, OcptOnSetBloc> {
  /// Class constructor, taking the mode bloc this view belongs to.
  OcptOnSetAllShotsBloc({required super.modeBloc}) : super(const OcptOnSetAllShotsState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptOnSetAllShotsOpenedEvent>(_onOpened);
    on<OcptOnSetAllShotsClosedEvent>(_onClosed);
    on<OcptOnSetAllShotsQueryChangedEvent>(_onQueryChanged);
    on<OcptOnSetAllShotsShotOnlyToggledEvent>(_onShotOnlyToggled);
    on<OcptOnSetAllShotsSequenceChosenEvent>(_onSequenceChosen);
    on<OcptOnSetAllShotsShotSelectedEvent>(_onShotSelected);
  }

  /// Open the list over the sheet that is open now.
  Future<void> _onOpened(
    OcptOnSetAllShotsOpenedEvent event,
    Emitter<OcptOnSetAllShotsState> emitter,
  ) async {
    final panel = modeBloc.state.panel;
    if (panel == OcptOnSetPanel.allShots) {
      return;
    }

    // A sheet that holds an object of its own (a take, a note, a photo) would come back blank, so
    // only the sheets that hold none are returned to.
    final returnPanel = _isReturnable(panel) ? panel : OcptOnSetPanel.none;
    emitter(state.copyWithOpened(returnPanel: returnPanel));
    addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.allShots));
  }

  /// Close the list and show the sheet it was opened from again.
  Future<void> _onClosed(
    OcptOnSetAllShotsClosedEvent event,
    Emitter<OcptOnSetAllShotsState> emitter,
  ) async {
    _goBack();
  }

  /// Keep the text typed.
  Future<void> _onQueryChanged(
    OcptOnSetAllShotsQueryChangedEvent event,
    Emitter<OcptOnSetAllShotsState> emitter,
  ) async {
    emitter(state.copyWithQuery(query: event.query));
  }

  /// Switch the "Shot only" chip.
  Future<void> _onShotOnlyToggled(
    OcptOnSetAllShotsShotOnlyToggledEvent event,
    Emitter<OcptOnSetAllShotsState> emitter,
  ) async {
    emitter(state.copyWithShotOnlyToggled());
  }

  /// Narrow the list to the sequence the event names, or to all of them.
  Future<void> _onSequenceChosen(
    OcptOnSetAllShotsSequenceChosenEvent event,
    Emitter<OcptOnSetAllShotsState> emitter,
  ) async {
    emitter(state.copyWithSequence(sceneId: event.sceneId));
  }

  /// Look at the shot the event names, then show the sheet the list was opened from again.
  Future<void> _onShotSelected(
    OcptOnSetAllShotsShotSelectedEvent event,
    Emitter<OcptOnSetAllShotsState> emitter,
  ) async {
    if (modeBloc.state.plan?.shotsById.containsKey(event.shotId) != true) {
      return;
    }

    addToMode(OcptOnSetShotConsultedEvent(shotId: event.shotId));
    _goBack();
  }

  /// Show the sheet the list was opened from, or no sheet when it was opened from none. A shot just
  /// chosen has already closed the list, so the sheet it came from opens in its place.
  void _goBack() {
    if (state.returnPanel == OcptOnSetPanel.none) {
      addToMode(const OcptOnSetPanelClosedEvent());
    } else {
      addToMode(OcptOnSetPanelToggledEvent(panel: state.returnPanel));
    }
  }

  /// Tell whether the sheet [panel] can be shown again, which it can when it holds no object of its
  /// own.
  bool _isReturnable(OcptOnSetPanel panel) => switch (panel) {
    OcptOnSetPanel.day ||
    OcptOnSetPanel.nextUp ||
    OcptOnSetPanel.takes ||
    OcptOnSetPanel.legend ||
    OcptOnSetPanel.text ||
    OcptOnSetPanel.continuity => true,
    _ => false,
  };
}
