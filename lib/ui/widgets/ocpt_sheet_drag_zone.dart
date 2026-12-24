// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_scope.dart';

/// A zone of a sheet dragged by its handle or its header, never its list, so that scrolling a list
/// never moves the sheet. A sheet with an [OcptSheetScope] drag of its own follows the finger and
/// settles itself; any other closes when dragged down far or fast enough.
class OcptSheetDragZone extends StatefulWidget {
  /// The distance dragged down that closes the sheet, in logical pixels.
  static const double closeDistance = 56;

  /// The speed of a downward fling that closes the sheet, in logical pixels per second.
  static const double closeVelocity = 700;

  /// What the zone holds.
  final Widget child;

  /// Class constructor
  const OcptSheetDragZone({super.key, required this.child});

  /// Create the state holding the distance dragged so far.
  @override
  State<OcptSheetDragZone> createState() => _OcptSheetDragZoneState();
}

/// The state of [OcptSheetDragZone]: how far the finger went down.
class _OcptSheetDragZoneState extends State<OcptSheetDragZone> {
  /// How far the finger went down, in logical pixels.
  double _dragged = 0;

  /// Build the zone as a [GestureDetector] over its child.
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onVerticalDragStart: (_) => _dragged = 0,
    onVerticalDragUpdate: (details) {
      _dragged += details.delta.dy;
      OcptSheetScope.maybeOf(context)?.drag?.onUpdated(details.delta.dy);
    },
    onVerticalDragEnd: (details) {
      final closer = OcptSheetScope.maybeOf(context);
      final drag = closer?.drag;
      if (drag != null) {
        drag.onEnded(_dragged, details.velocity.pixelsPerSecond.dy);
      } else if (_dragged >= OcptSheetDragZone.closeDistance ||
          details.velocity.pixelsPerSecond.dy >= OcptSheetDragZone.closeVelocity) {
        closer?.close();
      }
      _dragged = 0;
    },
    child: widget.child,
  );
}
