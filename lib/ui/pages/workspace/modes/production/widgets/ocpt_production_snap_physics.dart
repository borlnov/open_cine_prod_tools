// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// A scroll that comes to rest on a multiple of an extent: the board's on a phone, which stops on
/// each column.
class OcptProductionSnapPhysics extends ScrollPhysics {
  /// The distance from one resting place to the next.
  final double extent;

  /// Tell that the scroll is never moved by the framework on its own.
  @override
  bool get allowImplicitScrolling => false;

  /// Class constructor
  const OcptProductionSnapPhysics({required this.extent, super.parent});

  /// Get these physics on top of [ancestor].
  @override
  OcptProductionSnapPhysics applyTo(ScrollPhysics? ancestor) =>
      OcptProductionSnapPhysics(extent: extent, parent: buildParent(ancestor));

  /// Get the motion that ends a scroll let go at [velocity]: on the next resting place in its
  /// direction when flung, on the nearest otherwise.
  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) {
    final tolerance = toleranceFor(position);
    final bias = velocity > tolerance.velocity ? 0.5 : (velocity < -tolerance.velocity ? -0.5 : 0);
    final target = (((position.pixels / extent) + bias).roundToDouble() * extent).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < tolerance.distance) {
      return null;
    }

    return ScrollSpringSimulation(spring, position.pixels, target, velocity, tolerance: tolerance);
  }
}
