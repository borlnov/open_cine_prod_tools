// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_floor_plan_set.dart';
import 'package:open_cine_prod_tools/models/ocpt_floor_plan_sheet.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_floor_plan_fit.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_floor_plan_zoom.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_layer.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_canvas_constants.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_canvas_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_paint_layer.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_underlay_visual.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_viewport_controller.dart';

/// A set's floor plan that is only read: the underlay and the shapes of the focused shot, with no
/// selection, no handle and no tool. One finger pans it, two zoom around the point between them
/// and the wheel zooms around the pointer.
///
/// The plan is framed on its content when it opens, when the set or the room it is given changes,
/// each time [recentreEpoch] does and when a set with nothing drawn gets its first content. A shot
/// with nothing drawn keeps the view as it is. The zoom stays in [viewportController].
class OcptFloorPlanReadingCanvas extends StatefulWidget {
  /// The set whose plan is drawn.
  final OcptFloorPlanSet floorPlanSet;

  /// The scene id of the selected sequence.
  final String focusSceneId;

  /// The id of the focused shot, or null for the whole sequence.
  final String? focusShotId;

  /// The 1-based rank of every shot of the sequence, keyed by shot id.
  final Map<String, int> shotRankByShotId;

  /// The shot before [focusShotId], or null while there is none.
  final String? previousShotId;

  /// The shot after [focusShotId], or null while there is none.
  final String? nextShotId;

  /// Whether the ghost of [previousShotId] is drawn.
  final bool isOnionSkinPreviousShown;

  /// Whether the ghost of [nextShotId] is drawn.
  final bool isOnionSkinNextShown;

  /// The opacity of the ghosts.
  final double onionSkinOpacity;

  /// The layers not drawn.
  final Set<OcptFloorPlanLayer> hiddenLayers;

  /// The ids of the camera symbols not drawn.
  final Set<String> hiddenCameraSymbolIds;

  /// Whether the underlay is not drawn.
  final bool isUnderlayHidden;

  /// The zoom, the pan and the field-of-view preference of this plan.
  final OcptFloorPlanViewportController viewportController;

  /// A number whose change frames the plan again.
  final int recentreEpoch;

  /// Class constructor
  const OcptFloorPlanReadingCanvas({
    super.key,
    required this.floorPlanSet,
    required this.focusSceneId,
    required this.focusShotId,
    required this.shotRankByShotId,
    required this.previousShotId,
    required this.nextShotId,
    required this.isOnionSkinPreviousShown,
    required this.isOnionSkinNextShown,
    required this.onionSkinOpacity,
    required this.hiddenLayers,
    required this.hiddenCameraSymbolIds,
    required this.isUnderlayHidden,
    required this.viewportController,
    required this.recentreEpoch,
  });

  /// Create the [_OcptFloorPlanReadingCanvasState] holding the state of the canvas.
  @override
  State<OcptFloorPlanReadingCanvas> createState() => _OcptFloorPlanReadingCanvasState();
}

/// The state of [OcptFloorPlanReadingCanvas]: what it last framed, and where the gesture in
/// progress was at its previous update.
class _OcptFloorPlanReadingCanvasState extends State<OcptFloorPlanReadingCanvas> {
  /// What the plan was last asked to frame: the set, the room and the request.
  (String, Size, int)? _framedFor;

  /// Whether content of the set in [_framedFor] has been framed.
  bool _hasFramedContent = false;

  /// The scale of the gesture at its previous update.
  double _lastScale = 1;

  /// The focal point of the gesture at its previous update.
  Offset _lastFocalPoint = Offset.zero;

  /// Get the sheet the plan is framed on: the focused shot's, with no ghost and nothing hidden.
  OcptFloorPlanSheet get _fittedSheet => OcptFloorPlanSheet.of(
    floorPlanSet: widget.floorPlanSet,
    focusSceneId: widget.focusSceneId,
    focusShotId: widget.focusShotId,
    shotRankByShotId: widget.shotRankByShotId,
  );

  /// Build the plan, framing it when asked to.
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final canvasSize = constraints.biggest;
      final floorPlanSet = widget.floorPlanSet;

      _frameIfAsked(canvasSize);

      return Listener(
        onPointerSignal: (event) => _onPointerSignal(event, canvasSize),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // A gesture starts anew whenever a finger is added or lifted: only the steps between two
          // updates are applied, so that neither makes the plan jump.
          onScaleStart: (details) {
            _lastScale = 1;
            _lastFocalPoint = details.localFocalPoint;
          },
          onScaleUpdate: (details) {
            _zoomAround(
              canvasSize: canvasSize,
              focalPoint: _lastFocalPoint,
              newFocalPoint: details.localFocalPoint,
              factor: details.scale / _lastScale,
            );
            _lastScale = details.scale;
            _lastFocalPoint = details.localFocalPoint;
          },
          child: ClipRect(
            child: ListenableBuilder(
              listenable: widget.viewportController,
              builder: (context, _) {
                final zoom = widget.viewportController.zoom;
                final pan = widget.viewportController.pan;

                return Stack(
                  children: [
                    if (!widget.isUnderlayHidden && floorPlanSet.underlayAssetId != null)
                      OcptFloorPlanUnderlayVisual(
                        floorPlanSet: floorPlanSet,
                        rect: ocptFloorPlanUnderlayScreenRect(
                          floorPlanSet: floorPlanSet,
                          frame: null,
                          canvasSize: canvasSize,
                          zoom: zoom,
                          pan: pan,
                        ),
                      ),
                    Positioned.fill(
                      child: OcptFloorPlanPaintLayer(
                        sheet: ocptFloorPlanVisibleSheetOf(
                          floorPlanSet: floorPlanSet,
                          focusSceneId: widget.focusSceneId,
                          focusShotId: widget.focusShotId,
                          shotRankByShotId: widget.shotRankByShotId,
                          previousShotId: widget.previousShotId,
                          nextShotId: widget.nextShotId,
                          isOnionSkinPreviousShown: widget.isOnionSkinPreviousShown,
                          isOnionSkinNextShown: widget.isOnionSkinNextShown,
                          showFieldOfView: widget.viewportController.showFieldOfView,
                          hiddenLayers: widget.hiddenLayers,
                          hiddenCameraSymbolIds: widget.hiddenCameraSymbolIds,
                        ),
                        canvasSize: canvasSize,
                        zoom: zoom,
                        pan: pan,
                        selectedSymbolId: null,
                        selectedSymbol: null,
                        arrowAnchorSymbolId: null,
                        liveOverride: null,
                        onionSkinOpacity: widget.onionSkinOpacity,
                        isMetricsShown: false,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
    },
  );

  /// Frame the plan after this frame when the set, the room or the request changed, or when the
  /// set gets its first content. Nothing drawn frames nothing, but a new set starts afresh.
  void _frameIfAsked(Size canvasSize) {
    final asked = (widget.floorPlanSet.id, canvasSize, widget.recentreEpoch);
    final isNewSet = asked.$1 != _framedFor?.$1;
    if (isNewSet) {
      _hasFramedContent = false;
    }
    final hasContent = ocptFloorPlanContentBoundsOf(_fittedSheet) != null;
    final isFirstContent = hasContent && !_hasFramedContent;
    if (asked == _framedFor && !isFirstContent) {
      return;
    }

    _framedFor = asked;
    _hasFramedContent = _hasFramedContent || hasContent;
    if (isNewSet || hasContent) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _fit(canvasSize);
        }
      });
    }
  }

  /// Frame the content of the plan in a canvas of [canvasSize].
  void _fit(Size canvasSize) {
    final fit = ocptFloorPlanFitOf(
      sheet: _fittedSheet,
      viewportWidthPx: canvasSize.width,
      viewportHeightPx: canvasSize.height,
    );
    final controller = widget.viewportController..setZoom(fit.zoom);
    // The controller bounds the zoom: the pan follows the zoom it kept, so that a very large plan
    // stays centred.
    controller.setPan(Offset(fit.panXPx, fit.panYPx) * (controller.zoom / fit.zoom));
  }

  /// Zoom by [factor] while the point under [focalPoint] follows to [newFocalPoint].
  void _zoomAround({
    required Size canvasSize,
    required Offset focalPoint,
    required Offset newFocalPoint,
    required double factor,
  }) {
    final controller = widget.viewportController;
    final view = ocptFloorPlanZoomedViewportOf(
      zoom: controller.zoom,
      pan: controller.pan,
      canvasSize: canvasSize,
      focalPoint: focalPoint,
      newFocalPoint: newFocalPoint,
      newZoom: controller.zoom * factor,
      minZoom: ocptFloorPlanMinZoom,
      maxZoom: ocptFloorPlanMaxZoom,
    );
    controller
      ..setZoom(view.zoom)
      ..setPan(view.pan);
  }

  /// Zoom one step around the pointer for a notch of the wheel.
  void _onPointerSignal(PointerSignalEvent event, Size canvasSize) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) {
      return;
    }
    _zoomAround(
      canvasSize: canvasSize,
      focalPoint: event.localPosition,
      newFocalPoint: event.localPosition,
      factor: event.scrollDelta.dy > 0
          ? 1 - ocptFloorPlanWheelZoomStep
          : 1 + ocptFloorPlanWheelZoomStep,
    );
  }
}
