// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/widgets/ocpt_breakdown_help_sample.dart';

/// The drawing of the help page on tagging a passage: the sample sentence after the click on the
/// first word, then after the click on the last one.
class OcptBreakdownHelpMarkDrawing extends StatelessWidget {
  /// Class constructor
  const OcptBreakdownHelpMarkDrawing({super.key});

  /// Build the two steps as a [Column] of numbered sheets.
  @override
  Widget build(BuildContext context) => const Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      _Step(number: 1, state: OcptBreakdownHelpLineState.anchored),
      SizedBox(height: 10),
      _Step(number: 2, state: OcptBreakdownHelpLineState.ranged),
    ],
  );
}

/// One step of [OcptBreakdownHelpMarkDrawing]: a number beside a sheet holding the sample line in
/// its [state].
class _Step extends StatelessWidget {
  /// The number of the step.
  final int number;

  /// How far the tag has got at that step.
  final OcptBreakdownHelpLineState state;

  /// Class constructor
  const _Step({required this.number, required this.state});

  /// Build the step as a [Row].
  @override
  Widget build(BuildContext context) => Row(
    children: [
      OcptBreakdownHelpStepBadge(number: number),
      const SizedBox(width: 10),
      Expanded(
        child: OcptBreakdownHelpSheet(children: [OcptBreakdownHelpLine(state: state)]),
      ),
    ],
  );
}
