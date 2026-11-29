// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math';

import 'package:flutter/painting.dart';

/// Where the popover of a conflicting passage opens relative to the passage.
enum OcptConflictPopoverSide {
  /// Under the passage, which stays in view.
  below,

  /// Over the passage.
  above,

  /// Next to the passage, for a passage too tall for either.
  beside,
}

/// Where the popover of a conflicting passage stands: its [side] of the passage and the [offset]
/// of its top left corner in the area it is placed in.
class OcptConflictPopoverPlacement {
  /// The side of the passage the popover opens on.
  final OcptConflictPopoverSide side;

  /// The position of the popover's top left corner.
  final Offset offset;

  /// Class constructor
  const OcptConflictPopoverPlacement({required this.side, required this.offset});
}

/// Place a popover of size [size] next to the passage [anchor] inside [bounds] (both in the same
/// coordinates), keeping [gap] from the passage and from the edges: **below** the passage when it
/// fits there, else **above**, else **beside** it, to the right when there is room and to the
/// left otherwise. The popover always stays inside [bounds] as far as its size allows.
OcptConflictPopoverPlacement ocptPlaceConflictPopover({
  required Rect anchor,
  required Size bounds,
  required Size size,
  double gap = 12,
}) {
  double clampX(double x) => max(gap, min(x, bounds.width - size.width - gap));
  double clampY(double y) => max(gap, min(y, bounds.height - size.height - gap));

  final below = anchor.bottom + gap;
  if (below + size.height <= bounds.height - gap) {
    return OcptConflictPopoverPlacement(
      side: OcptConflictPopoverSide.below,
      offset: Offset(clampX(anchor.left), below),
    );
  }

  final above = anchor.top - gap - size.height;
  if (above >= gap) {
    return OcptConflictPopoverPlacement(
      side: OcptConflictPopoverSide.above,
      offset: Offset(clampX(anchor.left), above),
    );
  }

  final right = anchor.right + gap;
  final left = right + size.width <= bounds.width - gap ? right : anchor.left - gap - size.width;

  return OcptConflictPopoverPlacement(
    side: OcptConflictPopoverSide.beside,
    offset: Offset(clampX(left), clampY(anchor.top)),
  );
}
