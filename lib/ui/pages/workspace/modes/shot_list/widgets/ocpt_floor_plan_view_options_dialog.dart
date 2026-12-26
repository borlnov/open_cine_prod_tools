// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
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

/// The view options of a narrow window's floor plan, as a popup which follows what it changes. The
/// metrics are not offered, and the underlay cannot be removed.
class OcptFloorPlanViewOptionsDialog extends StatelessWidget {
  /// The viewport of the plan, which holds the field-of-view preference.
  final OcptFloorPlanViewportController viewport;

  /// Called when the field-of-view toggle is clicked.
  final VoidCallback onShowFieldOfViewToggled;

  /// Class constructor
  const OcptFloorPlanViewOptionsDialog({
    super.key,
    required this.viewport,
    required this.onShowFieldOfViewToggled,
  });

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
                listenable: viewport,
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
                  isShowFieldOfViewShown: viewport.showFieldOfView,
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
                  onShowFieldOfViewToggled: onShowFieldOfViewToggled,
                  onUnderlayVisibilityToggled: () =>
                      setsBloc.add(const OcptShotListFloorPlanUnderlayVisibilityToggledEvent()),
                  onUnderlayClearRequested: null,
                ),
              ),
      ),
    );
  }

  /// Show the popup over [context], handing it the blocs [context] reads.
  static Future<void> show(
    BuildContext context, {
    required OcptFloorPlanViewportController viewport,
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
          onShowFieldOfViewToggled: onShowFieldOfViewToggled,
        ),
      ),
    );
  }
}
