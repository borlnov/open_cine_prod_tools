// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_circled_button.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_device_verdict_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_pictures_body.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_role_parts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_decision.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_tag_chips.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_device_opinion_mark.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_verdict_mark.dart';

/// The body of the on-set mode for the director and the first assistant director, who ask of a
/// take: do we keep it, do we move on?
///
/// It reads what the take says, which the director does not change here: the verdict and the
/// opinion on each device, as marks, and the notes of the take, each with its cross. The director
/// circles the take, validates the shot or asks for a new one. A shot with no take yet says so and
/// keeps the decisions. Under all of it, the storyboard strip and the floor plan of the shot, which
/// the wide layout may set beside it ([OcptOnSetPicturesBody]). A gesture that writes is withheld,
/// not disabled, when its callback is null (the read-only preview).
class OcptOnSetDirectorBody extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// The shot the body is about.
  final OcptShot shot;

  /// Whether the shot is viewed rather than the one being shot.
  final bool isConsulted;

  /// The take looked at, or null while the shot has none.
  final OcptTake? take;

  /// The number of the take after the one looked at, or null when the last one is looked at.
  final int? nextTakeNumber;

  /// The instant the take looked at started being timed at, or null while it is not timed.
  final DateTime? timerStartedAt;

  /// Called to go to the take after the one looked at, or null to withhold the button.
  final VoidCallback? onNextRequested;

  /// Called to circle the take or take its circle off, or null to withhold the gesture.
  final VoidCallback? onCircledToggled;

  /// Called to open the legend of the marks.
  final VoidCallback onLegendRequested;

  /// Called to validate the shot, or null to withhold the gesture.
  final VoidCallback? onValidateRequested;

  /// Called to take the validation back, or null to withhold the gesture.
  final VoidCallback? onUndoRequested;

  /// Called to say the shot is to be redone, or null to withhold the gesture.
  final VoidCallback? onRedoRequested;

  /// Called to make the viewed shot the current one, or null to withhold the gesture.
  final VoidCallback? onMakeCurrentRequested;

  /// Called to add a shot to the day, or null to withhold the button.
  final VoidCallback? onNewShotRequested;

  /// Whether no shot is being shot, which makes the shot looked at filled and first to make
  /// current.
  final bool hasNoLiveShot;

  /// Whether the body is the centre of the wide layout.
  final bool isWide;

  /// Class constructor
  const OcptOnSetDirectorBody({
    super.key,
    required this.state,
    required this.shot,
    required this.isConsulted,
    required this.take,
    required this.nextTakeNumber,
    required this.timerStartedAt,
    required this.onNextRequested,
    required this.onCircledToggled,
    required this.onLegendRequested,
    required this.onValidateRequested,
    required this.onUndoRequested,
    required this.onRedoRequested,
    required this.onMakeCurrentRequested,
    required this.onNewShotRequested,
    this.hasNoLiveShot = false,
    this.isWide = false,
  });

  /// Build the body as an [OcptOnSetPicturesBody].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final current = take;
    final decision = OcptOnSetShotDecision(
      shot: shot,
      isConsulted: isConsulted,
      onValidateRequested: onValidateRequested,
      onUndoRequested: onUndoRequested,
      onRedoRequested: onRedoRequested,
      onMakeCurrentRequested: onMakeCurrentRequested,
      isPrimary: hasNoLiveShot,
    );

    return OcptOnSetPicturesBody(
      state: state,
      shot: shot,
      isWide: isWide,
      before: [
        if (decision.isPrimary && decision.isOffered) decision,
        if (current == null)
          const OcptOnSetRoleNoTake()
        else ...[
          OcptOnSetRoleTitle(
            title: ocptOnSetRoleTakeTitle(tr, shot, current),
            hasTime: true,
            timerStartedAt: timerStartedAt,
            durationMs: current.durationMs,
            nextTakeNumber: nextTakeNumber,
            onNextRequested: onNextRequested,
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: metrics.gap,
            children: [
              // The marks take what the button leaves and go to a further line when they need
              // one. A single line stays centred in the height of a button that decides.
              Expanded(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: metrics.large),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    heightFactor: 1,
                    child: Wrap(
                      spacing: metrics.gap,
                      runSpacing: metrics.gap,
                      children: [
                        if (current.verdict != OcptTakeVerdict.undecided)
                          SizedBox(
                            height: OcptOnSetDeviceVerdictRow.squareSize,
                            child: OcptVerdictMark(verdict: current.verdict),
                          ),
                        for (final line in state.mediaForTake(current.id).linesOf(current.id))
                          if (state.mediaForTake(current.id).deviceOf(line.deviceId)
                              case final device?)
                            OcptDeviceOpinionMark(
                              icon: device.kind == OcptRecordingDeviceKind.soundRecorder
                                  ? Icons.mic
                                  : Icons.videocam,
                              opinion: line.verdict,
                              size: OcptOnSetDeviceVerdictRow.squareSize,
                              label: device.label,
                            ),
                      ],
                    ),
                  ),
                ),
              ),
              OcptOnSetCircledButton(
                isCircled: current.isCircled,
                onPressed: onCircledToggled,
                onLongPressed: onLegendRequested,
              ),
            ],
          ),
          if (state.tagsOf(current.id).isEmpty)
            Text(
              tr.onSetRoleNoNote,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            OcptOnSetTakeTagChips(state: state, take: current),
        ],
        if (!decision.isPrimary && decision.isOffered) decision,
        if (onNewShotRequested != null)
          OutlinedButton(onPressed: onNewShotRequested, child: Text(tr.onSetNewShotOpen)),
      ],
    );
  }
}
