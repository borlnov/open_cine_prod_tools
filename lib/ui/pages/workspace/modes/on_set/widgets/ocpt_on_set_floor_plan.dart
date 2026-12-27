// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_floor_plan_sheet.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_floor_plan_fit.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_floor_plan_geometry.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_floor_plan_canvas_painter.dart';

/// A floor plan the on-set mode only reads: the sheet drawn by the painter the shot list's canvas
/// paints with, fitted to the room it is given, with no handle and no editing.
///
/// The set's underlay picture is left out: the plan shows the shapes alone, the cameras, the
/// characters and the lights of the shot. When [onTapped] is given the plan is one button, which
/// opens it in full.
class OcptOnSetFloorPlan extends StatelessWidget {
  /// The sheet drawn.
  final OcptFloorPlanSheet sheet;

  /// Called when the plan is tapped, or null to make it plain.
  final VoidCallback? onTapped;

  /// Class constructor
  const OcptOnSetFloorPlan({super.key, required this.sheet, this.onTapped});

  /// Build the plan as a bordered [LayoutBuilder] around a [CustomPaint].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);

    final plan = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Material(
        color: theme.colorScheme.surfaceContainerHighest,
        child: InkWell(
          onTap: onTapped,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest;
              final fit = ocptFloorPlanFitOf(
                sheet: sheet,
                viewportWidthPx: size.width,
                viewportHeightPx: size.height,
                marginPx: 16,
              );

              return CustomPaint(
                size: size,
                painter: OcptFloorPlanCanvasPainter(
                  sheet: sheet,
                  zoom: fit.zoom,
                  pan: Offset(fit.panXPx, fit.panYPx),
                  selectedSymbolId: null,
                  arrowAnchorSymbolId: null,
                  liveOverride: null,
                  symbolBorderColor: theme.colorScheme.outline,
                  selectionColor: theme.colorScheme.primary,
                  arrowAnchorColor: theme.colorScheme.secondary,
                  arrowColor: theme.colorScheme.onSurface,
                  labelTextColor: theme.colorScheme.onSurface,
                  scaleColor: theme.colorScheme.onSurfaceVariant,
                  scaleBarLabel: tr.shotListFloorPlanScaleBarLengthLabel(
                    ocptFloorPlanScaleBarLengthLabelOf(
                      ocptFloorPlanScaleBarLengthM(zoom: fit.zoom),
                    ),
                  ),
                  onionSkinOpacity: 1,
                  metricLines: const [],
                  metricLineColor: theme.colorScheme.tertiary,
                ),
              );
            },
          ),
        ),
      ),
    );

    return onTapped == null
        ? plan
        : Semantics(container: true, button: true, label: tr.conflictKindFloorPlan, child: plan);
  }
}
