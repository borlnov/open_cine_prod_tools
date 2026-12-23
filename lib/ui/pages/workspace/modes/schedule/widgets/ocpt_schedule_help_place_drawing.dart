// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_help_sample.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_help_scaled.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_timetable.dart';

/// The id of the shot block of the drawing.
const String _shotBlockId = "help-shot-block";

/// The id of the meal block of the drawing.
const String _mealBlockId = "help-meal-block";

/// The drawing of the help page on placing shots: the timetable of a slot, a shot and a meal with
/// their drag handles and their menu to another slot, and the block button under them.
class OcptScheduleHelpPlaceDrawing extends StatelessWidget {
  /// Class constructor
  const OcptScheduleHelpPlaceDrawing({super.key});

  /// Build the timetable of the sample slot.
  @override
  Widget build(BuildContext context) {
    final shot = ocptScheduleHelpShot(Tr.of(context));

    return OcptScheduleHelpScaled(
      child: OcptScheduleTimetable(
        slotId: ocptScheduleHelpSlotId,
        blocks: [
          ocptScheduleHelpBlock(id: _shotBlockId, kind: OcptShootingBlockKind.shot),
          ocptScheduleHelpBlock(id: _mealBlockId, kind: OcptShootingBlockKind.meal),
        ],
        roles: const [],
        roleCandidateById: const {},
        timeline: ocptScheduleHelpTimeline(
          firstId: _shotBlockId,
          firstMinutes: 45,
          secondId: _mealBlockId,
          secondMinutes: 30,
        ),
        shotOf: (_) => shot,
        selectedBlockId: null,
        sequences: const [],
        otherSlots: const [(ocptScheduleHelpOtherSlotId, "")],
        onBlockSelected: (_) {},
        onReordered: (_, _) {},
        onDurationChanged: null,
        onAnchorChanged: null,
        onShotStatusChanged: null,
        onHoldSequenceChanged: null,
        onCandidateAdded: null,
        onCandidateRemoved: null,
        onDeletionRequested: null,
        onBlockAdded: (_) {},
        onShotBlockRequested: () {},
        onBlockMovedToSlot: (_, _) {},
      ),
    );
  }
}
