// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_floor_plan_zoom.dart';

/// Run the tests of the floor plan zoom rule.
void main() {
  const canvasSize = Size(400, 300);
  const pan = Offset(30, -12);
  const focal = Offset(90, 210);

  /// Get the point of the plan, in pixels at zoom 1, drawn at [screenPoint].
  Offset planPointOf(Offset screenPoint, {required double zoom, required Offset pan}) =>
      (screenPoint - canvasSize.center(Offset.zero) - pan) / zoom;

  /// Zoom from 1 to [newZoom] around [focal], moving it to [newFocal].
  ({double zoom, Offset pan}) zoomed(double newZoom, {Offset newFocal = focal}) =>
      ocptFloorPlanZoomedViewportOf(
        zoom: 1,
        pan: pan,
        canvasSize: canvasSize,
        focalPoint: focal,
        newFocalPoint: newFocal,
        newZoom: newZoom,
        minZoom: 0.25,
        maxZoom: 4,
      );

  test("keeps the point under the focal point where it is", () {
    final view = zoomed(2.5);

    expect(view.zoom, 2.5);
    final before = planPointOf(focal, zoom: 1, pan: pan);
    final after = planPointOf(focal, zoom: view.zoom, pan: view.pan);
    expect(after.dx, closeTo(before.dx, 1e-9));
    expect(after.dy, closeTo(before.dy, 1e-9));
  });

  test("carries the point along as the focal point moves", () {
    const newFocal = Offset(120, 180);
    final view = zoomed(0.5, newFocal: newFocal);

    final after = planPointOf(newFocal, zoom: view.zoom, pan: view.pan);
    expect(after.dx, closeTo(planPointOf(focal, zoom: 1, pan: pan).dx, 1e-9));
    expect(after.dy, closeTo(planPointOf(focal, zoom: 1, pan: pan).dy, 1e-9));
  });

  test("only pans while the zoom does not change", () {
    final view = zoomed(1, newFocal: focal + const Offset(7, 9));

    expect(view.pan, pan + const Offset(7, 9));
  });

  test("stays within its bounds, around the same point", () {
    for (final (asked, bound) in [(100.0, 4.0), (0.01, 0.25)]) {
      final view = zoomed(asked);

      expect(view.zoom, bound);
      final after = planPointOf(focal, zoom: view.zoom, pan: view.pan);
      expect(after.dx, closeTo(planPointOf(focal, zoom: 1, pan: pan).dx, 1e-9));
    }
  });
}
