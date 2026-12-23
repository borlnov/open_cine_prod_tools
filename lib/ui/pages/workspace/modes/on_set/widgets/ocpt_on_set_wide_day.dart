// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_central_gesture.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_overlays.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_panel_content.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_exits.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_area.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_side_column.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_takes_panel.dart';

/// The wide layout of a followed day: what is next up on the left, the shot in the centre and the
/// text, the continuity and the takes on the right, with no bottom bar.
///
/// The right column is [OcptOnSetWideDay.sideWidth] wide and can be dragged wider by its left
/// edge, up to half the area; the width is kept in this view's state and not stored. Every sheet
/// but the four the columns hold opens as a window centred over the mode, and a viewer over the
/// whole area.
class OcptOnSetWideDay extends StatefulWidget {
  /// The width of the left column, in logical pixels.
  static const double nextUpWidth = 280;

  /// The width the right column opens with, in logical pixels.
  static const double sideWidth = 380;

  /// The width of the strip of the right column's left edge that can be dragged, in logical pixels.
  static const double handleWidth = 10;

  /// The mode's state.
  final OcptOnSetState state;

  /// The state of the takes view.
  final OcptOnSetTakesState takesState;

  /// Class constructor
  const OcptOnSetWideDay({super.key, required this.state, required this.takesState});

  /// Create the state holding the width of the right column.
  @override
  State<OcptOnSetWideDay> createState() => _OcptOnSetWideDayState();
}

/// The state of [OcptOnSetWideDay]: how wide the right column is dragged to.
class _OcptOnSetWideDayState extends State<OcptOnSetWideDay> {
  /// How wide the right column is dragged to.
  double _sideWidth = OcptOnSetWideDay.sideWidth;

  /// Build the three columns, then the sheet open over them, if any.
  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final gesture = ocptOnSetCentralGestureOf(context, state, widget.takesState);
    final panel = state.panel;
    void close() => context.read<OcptOnSetBloc>().add(const OcptOnSetPanelClosedEvent());
    final theme = Theme.of(context);
    final border = BorderSide(color: theme.dividerColor);

    return LayoutBuilder(
      builder: (context, constraints) {
        final sideWidth = _clampedWidth(_sideWidth, constraints.maxWidth);

        return Stack(
          children: [
            Positioned.fill(
              child: Row(
                children: [
                  SizedBox(
                    width: OcptOnSetWideDay.nextUpWidth,
                    child: DecoratedBox(
                      decoration: BoxDecoration(border: Border(right: border)),
                      child: OcptOnSetNextUpPanel(state: state, isDocked: true),
                    ),
                  ),
                  Expanded(
                    child: OcptOnSetShotArea(
                      state: state,
                      takesState: widget.takesState,
                      shot: state.shownShot,
                      liveShot: state.liveShot,
                      isReadOnly: state.isReadOnly,
                      isWide: true,
                      headGesture: gesture == null ? null : OcptOnSetHeadGesture(gesture: gesture),
                    ),
                  ),
                  SizedBox(
                    width: sideWidth,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(border: Border(left: border)),
                            child: OcptOnSetSideColumn(key: ValueKey(state.role), state: state),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          top: 0,
                          bottom: 0,
                          width: OcptOnSetWideDay.handleWidth,
                          child: MouseRegion(
                            cursor: SystemMouseCursors.resizeColumn,
                            child: GestureDetector(
                              key: const ValueKey('on-set-side-handle'),
                              behavior: HitTestBehavior.opaque,
                              onHorizontalDragUpdate: (details) => setState(
                                () => _sideWidth = _clampedWidth(
                                  sideWidth - details.delta.dx,
                                  constraints.maxWidth,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (ocptOnSetPanelIsViewer(panel))
              Positioned.fill(
                child: Material(
                  color: theme.colorScheme.surface,
                  child: OcptOnSetClosableSheet(
                    panel: panel,
                    onClosedFallback: close,
                    child: OcptOnSetPanelContent(state: state),
                  ),
                ),
              )
            else if (panel != OcptOnSetPanel.none && !ocptOnSetPanelHasColumn(panel))
              Positioned.fill(
                child: OcptOnSetWindow(
                  child: OcptOnSetClosableSheet(
                    panel: panel,
                    onClosedFallback: close,
                    child: OcptOnSetPanelContent(state: state),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  /// Get [width] kept between the width the right column opens with and half of an area
  /// [areaWidth] wide.
  double _clampedWidth(double width, double areaWidth) => math.min(
    math.max(width, OcptOnSetWideDay.sideWidth),
    math.max(OcptOnSetWideDay.sideWidth, areaWidth / 2),
  );
}

/// The central gesture of the role as the head of the centre column holds it, a decisive button
/// [OcptOnSetMetrics.large] high to the right of the banner.
class OcptOnSetHeadGesture extends StatelessWidget {
  /// The gesture to draw.
  final OcptOnSetCentralGesture gesture;

  /// Class constructor
  const OcptOnSetHeadGesture({super.key, required this.gesture});

  /// Build the button.
  @override
  Widget build(BuildContext context) {
    final metrics = OcptOnSetMetrics.of(context);
    final icon = gesture.icon;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 12, 4),
      child: FilledButton(
        style: ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context)),
        onPressed: gesture.onPressed,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            if (icon != null) Icon(icon),
            Text(
              gesture.label,
              maxLines: 1,
              textScaler: OcptOnSetTypography.largeScalerOf(context),
              style: ocptOnSetBoldLabel,
            ),
          ],
        ),
      ),
    );
  }
}
