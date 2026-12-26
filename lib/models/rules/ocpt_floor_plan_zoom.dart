// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:ui';

/// Get the zoom and pan of a floor plan canvas once it went from [zoom] and [pan] to [newZoom]
/// while the point of the plan under [focalPoint] followed to [newFocalPoint]: what a pinch or a
/// wheel notch does. The zoom stays within [minZoom] and [maxZoom], around that same point.
///
/// Both points are in the canvas's own pixels, whose centre, moved by the pan, is where the plan's
/// origin is drawn.
({double zoom, Offset pan}) ocptFloorPlanZoomedViewportOf({
  required double zoom,
  required Offset pan,
  required Size canvasSize,
  required Offset focalPoint,
  required Offset newFocalPoint,
  required double newZoom,
  required double minZoom,
  required double maxZoom,
}) {
  final clamped = newZoom.clamp(minZoom, maxZoom);
  final centre = canvasSize.center(Offset.zero);

  return (
    zoom: clamped,
    pan: newFocalPoint - centre - (focalPoint - centre - pan) * clamped / zoom,
  );
}
