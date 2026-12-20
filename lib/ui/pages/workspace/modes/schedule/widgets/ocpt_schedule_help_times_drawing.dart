// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_shooting_timeline_entry.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_help_sample.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_help_scaled.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_slot_anchor_control.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/schedule/widgets/ocpt_schedule_timetable_row.dart';

/// The id of the first block of the drawing, whose time is computed.
const String _firstBlockId = "help-first-block";

/// The id of the break block of the drawing, which is pinned.
const String _pauseBlockId = "help-pause-block";

/// The minute of the day the break is pinned at: the minute it starts at, half past nine, which
/// the first block's ninety minutes from eight o'clock lead to.
const int _pauseMinute = ocptScheduleHelpStartMinute + _firstMinutes;

/// The duration of the first block of the drawing, in minutes.
const int _firstMinutes = 90;

/// The drawing of the help page on computed times: the time of a slot, whose start is the fixed
/// edge and whose end is computed, over a block that follows the chain and a block that is pinned.
class OcptScheduleHelpTimesDrawing extends StatelessWidget {
  /// Class constructor
  const OcptScheduleHelpTimesDrawing({super.key});

  /// Build the anchor control and the two rows as a [Column].
  @override
  Widget build(BuildContext context) {
    final timeline = ocptScheduleHelpTimeline(
      firstId: _firstBlockId,
      firstMinutes: _firstMinutes,
      secondId: _pauseBlockId,
      secondMinutes: 30,
    );

    return OcptScheduleHelpScaled(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: OcptScheduleSlotAnchorControl(
              slot: ocptScheduleHelpSlot(Tr.of(context)),
              timeline: timeline,
              otherSlots: const [],
              anchorSourceBySlotId: const {},
              isCompact: false,
              onAnchorChanged: (_, _, _) {},
            ),
          ),
          const SizedBox(height: 8),
          _Row(
            id: _firstBlockId,
            kind: OcptShootingBlockKind.preparation,
            entry: timeline.entries.first,
          ),
          _Row(
            id: _pauseBlockId,
            kind: OcptShootingBlockKind.pause,
            entry: timeline.entries.last,
            anchorMinute: _pauseMinute,
          ),
        ],
      ),
    );
  }
}

/// The row of a block of [OcptScheduleHelpTimesDrawing], with its steppers and its pin.
class _Row extends StatelessWidget {
  /// The id of the block.
  final String id;

  /// What the block is for.
  final OcptShootingBlockKind kind;

  /// The computed time of the block.
  final OcptShootingTimelineEntry entry;

  /// The minute the block is pinned at, or null while it follows the chain.
  final int? anchorMinute;

  /// Class constructor
  const _Row({required this.id, required this.kind, required this.entry, this.anchorMinute});

  /// Build the row of the timetable for the block.
  @override
  Widget build(BuildContext context) => OcptScheduleTimetableRow(
    block: ocptScheduleHelpBlock(id: id, kind: kind, anchorMinute: anchorMinute),
    entry: entry,
    isOverrun: false,
    shot: null,
    roles: const [],
    roleCandidateById: const {},
    isSelected: false,
    reorderIndex: null,
    sequences: const [],
    otherSlots: const [],
    onSelected: () {},
    onDurationChanged: (_) {},
    onAnchorChanged: (_) {},
    onShotStatusChanged: null,
    onSequenceChanged: null,
    onCandidateAdded: null,
    onCandidateRemoved: null,
    onDeletionRequested: null,
    onMovedToSlot: null,
  );
}
