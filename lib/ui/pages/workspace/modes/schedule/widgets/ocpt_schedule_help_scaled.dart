// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// The width a row of the timetable is laid out at in the drawings of the schedule help: the room
/// its fixed parts (the time, the controls) need.
const double ocptScheduleHelpRowWidth = 380;

/// Draw a part of the timetable at the width its rows are laid out for, shrunk to fit when the room
/// is narrower, as a phone's is: a row has too many controls to be squeezed, and a picture of one
/// is better small than cut.
class OcptScheduleHelpScaled extends StatelessWidget {
  /// The drawing.
  final Widget child;

  /// Class constructor
  const OcptScheduleHelpScaled({super.key, required this.child});

  /// Build the drawing in a box of the design width, scaled down to the room.
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: SizedBox(width: ocptScheduleHelpRowWidth, child: child),
  );
}
