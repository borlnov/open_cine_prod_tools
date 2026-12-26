// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// What a drag on the handle of the frame does for a sheet that is resized by it: it follows the
/// finger, and decides what to do when the finger leaves.
class OcptSheetDrag {
  /// Called with each step of the finger, down being positive.
  final ValueChanged<double> onUpdated;

  /// Called when the finger leaves, with the distance dragged down in all and the speed.
  final void Function(double dragged, double velocity) onEnded;

  /// Class constructor
  const OcptSheetDrag({required this.onUpdated, required this.onEnded});
}
