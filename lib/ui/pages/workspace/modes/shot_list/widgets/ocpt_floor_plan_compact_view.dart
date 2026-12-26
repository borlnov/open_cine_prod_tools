// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot_sequence.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_floor_plan_sets_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_canvas_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_focus_strip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_reading_canvas.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_set_menu.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_view_options_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_viewport_controller.dart';

/// The floor plans of a narrow window: the set's name or menu, `View` and `Recentre`, the plan of
/// the selected set and one chip per shot.
///
/// It only reads: no tool, no set tab, no gallery. What is hidden on the plan is the floor plan
/// sets bloc's, the same as on a wide window. A sequence with no linked set says so.
class OcptFloorPlanCompactView extends StatefulWidget {
  /// The mode's state, which the sets and the selection are read from.
  final OcptShotListState state;

  /// The selected sequence.
  final OcptShotSequence sequence;

  /// Class constructor
  const OcptFloorPlanCompactView({super.key, required this.state, required this.sequence});

  /// Create the [_OcptFloorPlanCompactViewState] holding the state of the view.
  @override
  State<OcptFloorPlanCompactView> createState() => _OcptFloorPlanCompactViewState();
}

/// The state of [OcptFloorPlanCompactView]: owns the viewport of the plan.
class _OcptFloorPlanCompactViewState extends State<OcptFloorPlanCompactView> {
  /// The zoom, pan and field-of-view preference of the plan, which only this view holds.
  final OcptFloorPlanViewportController _viewport = OcptFloorPlanViewportController(zoom: 1);

  /// Whether this view left the tree, which the view options it opened close on. Never disposed:
  /// the popup still listens to it while it closes.
  final ValueNotifier<bool> _isGone = ValueNotifier(false);

  /// The number of times `Recentre` was pressed.
  int _recentreEpoch = 0;

  /// Build the plan under its buttons and over the chips, or the hint of a sequence with no set.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final state = widget.state;
    final sets = state.setsOfSelectedSequence;
    final selectedSet = state.selectedSet;

    if (selectedSet == null) {
      return Center(child: Text(tr.shotListFloorPlanCompactEmptyHint, textAlign: TextAlign.center));
    }

    final bloc = context.read<OcptShotListBloc>();
    final setsState = context.watch<OcptShotListFloorPlanSetsBloc>().state;
    final shots = widget.sequence.imageShots;
    final previousShotId = state.previousShotOfSelectedShot?.id;
    final nextShotId = state.nextShotOfSelectedShot?.id;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: OcptFloorPlanSetMenu(
                  sets: sets,
                  selectedSet: selectedSet,
                  onSetSelected: (setId) => bloc.add(OcptShotListSetSelectedEvent(setId: setId)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () => OcptFloorPlanViewOptionsDialog.show(
                context,
                viewport: _viewport,
                isOwnerGone: _isGone,
                onShowFieldOfViewToggled: _toggleFieldOfView,
              ),
              child: Text(tr.shotListFloorPlanPaletteViewGroupTitle),
            ),
            IconButton(
              tooltip: tr.shotListFloorPlanRecenterAction,
              onPressed: () => setState(() => _recentreEpoch++),
              icon: const Icon(Icons.center_focus_strong_outlined),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              border: Border.all(color: theme.colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusMedium),
            ),
            child: OcptFloorPlanReadingCanvas(
              floorPlanSet: selectedSet,
              focusSceneId: state.selectedSequenceId ?? '',
              focusShotId: state.floorPlanFocusShotId,
              shotRankByShotId: state.floorPlanShotRankByShotId,
              previousShotId: previousShotId,
              nextShotId: nextShotId,
              isOnionSkinPreviousShown: setsState.isFloorPlanOnionSkinPreviousShown,
              isOnionSkinNextShown: setsState.isFloorPlanOnionSkinNextShown,
              onionSkinOpacity: setsState.floorPlanOnionSkinOpacity,
              hiddenLayers: setsState.floorPlanHiddenLayers,
              hiddenCameraSymbolIds: setsState.floorPlanHiddenCameraSymbolIds,
              isUnderlayHidden: setsState.isFloorPlanUnderlayHidden,
              viewportController: _viewport,
              recentreEpoch: _recentreEpoch,
            ),
          ),
        ),
        OcptFloorPlanFocusStrip(
          shots: shots,
          hasCameraOnSetOf: ocptFloorPlanCameraPresenceOf(shots: shots, floorPlanSet: selectedSet),
          selectedShotId: state.floorPlanFocusShotId,
          previousShotId: previousShotId,
          nextShotId: nextShotId,
          isWalkHintShown: false,
          // The inspector is a sheet over the plan here: picking a shot leaves it as it is.
          onShotChipSelected: (shotId) =>
              bloc.add(OcptShotListShotSelectedEvent(shotId: shotId, isInspectorOpened: false)),
        ),
      ],
    );
  }

  /// Show or hide the field of view of the cameras. The view options close a frame after this view
  /// left the tree, hence the guard.
  void _toggleFieldOfView() {
    if (!mounted) {
      return;
    }
    _viewport.setShowFieldOfView(value: !_viewport.showFieldOfView);
  }

  /// Close the view options, then dispose [_viewport].
  @override
  void dispose() {
    _isGone.value = true;
    _viewport.dispose();
    super.dispose();
  }
}
