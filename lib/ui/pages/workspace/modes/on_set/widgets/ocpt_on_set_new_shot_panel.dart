// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_new_shot.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_sheet_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_sheet_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_central_gesture.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_new_shot_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_pick_sheet.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';

/// Get how long ago [arrivedAt] was at [now], as the words that end a sentence.
String ocptOnSetAgoLabel(Tr tr, DateTime arrivedAt, DateTime now) {
  final seconds = now.difference(arrivedAt).inSeconds;

  return seconds < 60
      ? tr.onSetAgoSeconds(seconds < 0 ? 0 : seconds)
      : tr.onSetAgoMinutes(seconds ~/ 60);
}

/// The sheets of the shot added during the shoot: the sheet itself, and the list of the day's
/// sequences it opens.
///
/// It is where the shot that was just added is handed to its siblings, since a view bloc never
/// knows one: to the shot view when it is to become the current one
/// (`OcptOnSetShotDesignatedEvent`), and to the shot sheet, which opens on it so that it is filled
/// in at once (`OcptOnSetShotSheetOpenedEvent`), whichever button added it.
class OcptOnSetNewShotPanel extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetNewShotPanel({super.key, required this.state});

  /// Build the panel as a [BlocConsumer] over the new shot view.
  @override
  Widget build(BuildContext context) => BlocConsumer<OcptOnSetNewShotBloc, OcptOnSetNewShotState>(
    listenWhen: (previous, current) =>
        current.createdShotId != null && previous.createdShotId != current.createdShotId,
    listener: (context, newShotState) {
      final designatedId = newShotState.shotToDesignateId;
      if (designatedId != null) {
        context.read<OcptOnSetShotBloc>().add(OcptOnSetShotDesignatedEvent(shotId: designatedId));
      }
      context.read<OcptOnSetShotSheetBloc>().add(
        OcptOnSetShotSheetOpenedEvent(
          shotId: newShotState.createdShotId!,
          isOnceLive: designatedId != null,
        ),
      );
    },
    builder: (context, newShotState) {
      final tr = Tr.of(context);
      final bloc = context.read<OcptOnSetNewShotBloc>();
      final sequences = ocptOnSetDaySequences(state.shotLists, state.lines);
      final current = state.liveShot;
      final sceneId = ocptOnSetNewShotSceneId(
        sequences: sequences,
        currentSceneId: current?.sceneId,
        chosenSceneId: newShotState.chosenSceneId,
      );
      if (sceneId == null) {
        return const SizedBox.shrink();
      }

      final sequence = sequences.firstWhere((candidate) => candidate.sceneId == sceneId);
      if (newShotState.isPickingSequence) {
        return OcptOnSetPickSheet(
          title: tr.onSetNewShotSequencesTitle,
          emptyText: '',
          entries: [
            for (final candidate in sequences)
              (
                label: tr.onSetNewShotSequence(candidate.displayNumber, candidate.heading),
                subtitle: ocptOnSetNextShotCode(candidate),
                isHeader: false,
                onTap: () =>
                    bloc.add(OcptOnSetNewShotSequencePickedEvent(sceneId: candidate.sceneId)),
              ),
          ],
          onClosed: () => bloc.add(const OcptOnSetNewShotSequencesToggledEvent(isShown: false)),
        );
      }

      final now = DateTime.now();
      final arrival = ocptOnSetRecentArrival(
        arrivals: newShotState.arrivals,
        sceneId: sceneId,
        now: now,
        sceneIdOf: (shotId) => state.plan?.shotsById[shotId]?.sceneId,
        dismissedShotIds: newShotState.dismissedShotIds,
      );
      final arrivedShot = arrival == null ? null : state.plan?.shotsById[arrival.shotId];
      final isReadOnly = state.isReadOnly;
      final isTakeOver =
          current != null && (newShotState.isTakeOverChosen ?? current.sceneId == sceneId);

      return OcptOnSetNewShotSheet(
        code: ocptOnSetNextShotCode(sequence),
        warning: arrival == null || arrivedShot == null
            ? null
            : tr.onSetNewShotJustAdded(
                ocptShotCodeLabelOf(tr, arrivedShot),
                newShotState.deviceNames[arrival.deviceId] ?? tr.onSetAnotherDevice,
                ocptOnSetAgoLabel(tr, arrival.arrivedAt, now),
              ),
        sequenceLabel: tr.onSetNewShotSequence(sequence.displayNumber, sequence.heading),
        onSequencesRequested: isReadOnly
            ? null
            : () => bloc.add(const OcptOnSetNewShotSequencesToggledEvent(isShown: true)),
        takeOverLabel: current == null
            ? null
            : tr.onSetNewShotTakeOver(ocptShotCodeLabelOf(tr, current)),
        isTakeOver: isTakeOver,
        onTakeOverToggled: isReadOnly
            ? null
            : () => bloc.add(const OcptOnSetNewShotTakeOverToggledEvent()),
        onForLaterRequested: isReadOnly
            ? null
            : () => bloc.add(const OcptOnSetNewShotCreatedEvent(isShotNow: false)),
        onNowRequested: isReadOnly || !ocptOnSetRoleDesignates(state.role)
            ? null
            : () => bloc.add(const OcptOnSetNewShotCreatedEvent(isShotNow: true)),
        onClosed: () => bloc.add(const OcptOnSetNewShotClosedEvent()),
      );
    },
  );
}
