// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_bottom_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_central_gesture.dart';

/// The drawing of the third page of the help of the on-set mode on a layout with a bottom bar: the
/// bar itself, with `Text`, `Continuity`, `Takes`, `Next up` and the big central button of the
/// role.
class OcptOnSetHelpBarDrawing extends StatelessWidget {
  /// The big button of the role.
  final OcptOnSetCentralGesture gesture;

  /// Class constructor
  const OcptOnSetHelpBarDrawing({super.key, required this.gesture});

  /// Build the bottom bar, answering nothing.
  @override
  Widget build(BuildContext context) => OcptOnSetBottomBar(
    gestureLabel: gesture.label,
    gestureIcon: gesture.icon,
    onGestureRequested: () {},
    isTakesOpen: false,
    onTakesRequested: () {},
    isTextOpen: false,
    onTextRequested: () {},
    isContinuityOpen: false,
    onContinuityRequested: () {},
    isNextUpOpen: false,
    onNextUpRequested: () {},
  );
}
