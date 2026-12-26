// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_floor_plan_sets_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_canvas_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_view_options.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_viewport_controller.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_dialog.dart';

/// The view options of a narrow window's floor plan, as a popup which follows what it changes and
/// closes once the view which opened it is gone. The metrics are not offered, and the underlay
/// cannot be removed.
class OcptFloorPlanViewOptionsDialog extends StatefulWidget {
  /// The viewport of the plan, which holds the field-of-view preference.
  final OcptFloorPlanViewportController viewport;

  /// Called when the field-of-view toggle is clicked.
  final VoidCallback onShowFieldOfViewToggled;

  /// Whether the view which opened the popup left the tree.
  final ValueListenable<bool> isOwnerGone;

  /// Class constructor
  const OcptFloorPlanViewOptionsDialog({
    super.key,
    required this.isOwnerGone,
    required this.viewport,
    required this.onShowFieldOfViewToggled,
  });

  /// Create the [_OcptFloorPlanViewOptionsDialogState] holding the state of the popup.
  @override
  State<OcptFloorPlanViewOptionsDialog> createState() => _OcptFloorPlanViewOptionsDialogState();

  /// Show the popup over [context], handing it the blocs [context] reads.
  static Future<void> show(
    BuildContext context, {
    required OcptFloorPlanViewportController viewport,
    required ValueListenable<bool> isOwnerGone,
    required VoidCallback onShowFieldOfViewToggled,
  }) {
    final bloc = context.read<OcptShotListBloc>();
    final setsBloc = context.read<OcptShotListFloorPlanSetsBloc>();

    return ocptShowPopupDialog<void>(
      context,
      builder: (context) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: bloc),
          BlocProvider.value(value: setsBloc),
        ],
        child: OcptFloorPlanViewOptionsDialog(
          viewport: viewport,
          isOwnerGone: isOwnerGone,
          onShowFieldOfViewToggled: onShowFieldOfViewToggled,
        ),
      ),
    );
  }
}

/// The state of [OcptFloorPlanViewOptionsDialog]: watches for the view which opened it to leave.
class _OcptFloorPlanViewOptionsDialogState extends State<OcptFloorPlanViewOptionsDialog> {
  /// Listen for the view which opened the popup to leave.
  @override
  void initState() {
    super.initState();
    widget.isOwnerGone.addListener(_closeAfterFrame);
  }

  /// Build the popup around the view options of the selected set.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final state = context.watch<OcptShotListBloc>().state;
    final setsBloc = context.read<OcptShotListFloorPlanSetsBloc>();
    final setsState = context.watch<OcptShotListFloorPlanSetsBloc>().state;
    final selectedSet = state.selectedSet;
    final sequenceId = state.selectedSequenceId;

    return OcptPopupDialog(
      title: Text(tr.shotListFloorPlanPaletteViewGroupTitle),
      isScrollable: true,
      actions: [
        TextButton(
          onPressed: () => globalGetIt().get<OcptRouterManager>().pop(),
          child: Text(tr.shotListFloorPlanViewOptionsCloseAction),
        ),
      ],
      content: SizedBox(
        width: 320,
        child: selectedSet == null || sequenceId == null
            ? null
            : ListenableBuilder(
                listenable: widget.viewport,
                builder: (context, _) => OcptFloorPlanViewOptions(
                  hiddenLayers: setsState.floorPlanHiddenLayers,
                  layerElementCounts: ocptFloorPlanLayerCountsOf(
                    floorPlanSet: selectedSet,
                    focusSceneId: sequenceId,
                    focusShotId: state.floorPlanFocusShotId,
                    shotRankByShotId: state.floorPlanShotRankByShotId,
                    previousShotId: setsState.isFloorPlanOnionSkinPreviousShown
                        ? state.previousShotOfSelectedShot?.id
                        : null,
                    nextShotId: setsState.isFloorPlanOnionSkinNextShown
                        ? state.nextShotOfSelectedShot?.id
                        : null,
                  ),
                  sequenceCameras: ocptFloorPlanSequenceCamerasOf(
                    floorPlanSet: selectedSet,
                    focusSceneId: sequenceId,
                    shotRankByShotId: state.floorPlanShotRankByShotId,
                  ),
                  hiddenCameraSymbolIds: setsState.floorPlanHiddenCameraSymbolIds,
                  isOnionSkinPreviousShown: setsState.isFloorPlanOnionSkinPreviousShown,
                  isOnionSkinNextShown: setsState.isFloorPlanOnionSkinNextShown,
                  onionSkinOpacity: setsState.floorPlanOnionSkinOpacity,
                  isMetricsOffered: false,
                  isShowFieldOfViewShown: widget.viewport.showFieldOfView,
                  isUnderlayHidden: setsState.isFloorPlanUnderlayHidden,
                  hasUnderlay: selectedSet.underlayAssetId != null,
                  onLayerVisibilityToggled: (layer) =>
                      setsBloc.add(OcptShotListFloorPlanLayerVisibilityToggledEvent(layer: layer)),
                  onCameraVisibilityToggled: (symbolId) => setsBloc.add(
                    OcptShotListFloorPlanCameraVisibilityToggledEvent(symbolId: symbolId),
                  ),
                  onOnionSkinToggled: (isPrevious) => setsBloc.add(
                    OcptShotListFloorPlanOnionSkinToggledEvent(isPrevious: isPrevious),
                  ),
                  onOnionSkinOpacityChanged: (opacity) => setsBloc.add(
                    OcptShotListFloorPlanOnionSkinOpacityChangedEvent(opacity: opacity),
                  ),
                  onMetricsToggled: null,
                  onShowFieldOfViewToggled: widget.onShowFieldOfViewToggled,
                  onUnderlayVisibilityToggled: () =>
                      setsBloc.add(const OcptShotListFloorPlanUnderlayVisibilityToggledEvent()),
                  onUnderlayClearRequested: null,
                ),
              ),
      ),
    );
  }

  /// Close the popup after this frame, unless something else is shown over it.
  void _closeAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        globalGetIt().get<OcptRouterManager>().pop();
      }
    });
  }

  /// Stop listening to the view which opened the popup.
  @override
  void dispose() {
    widget.isOwnerGone.removeListener(_closeAfterFrame);
    super.dispose();
  }
}
