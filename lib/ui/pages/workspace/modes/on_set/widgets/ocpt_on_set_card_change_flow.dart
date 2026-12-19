// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card_state.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_media_card_rules.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_recorder_numbering.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_prefill.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_cards_sub_sheet.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_card_change_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_card_name_sheet.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_card_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

/// The change of the card of a device, from the sheet of the devices of a take or from the list of
/// the cards: the sheet choosing the card, or the one declaring a card when that is where the
/// choice went.
///
/// The mode's state says which cards the device can take and which reel it proposes; the cards
/// bloc holds the choice. The question asked before a card that is not safe to reuse is chosen is
/// opened from here, so the sheets below only ask.
class OcptOnSetCardChangeFlow extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// The state of the cards bloc, whose device is the one the card is changed of.
  final OcptOnSetCardsState cardsState;

  /// Class constructor
  const OcptOnSetCardChangeFlow({super.key, required this.state, required this.cardsState});

  /// Build the sheet the cards bloc has open.
  @override
  Widget build(BuildContext context) {
    final bloc = context.read<OcptOnSetCardsBloc>();
    final tr = Tr.of(context);
    // A change of card during a take reads the devices of that take, which is not saved yet when
    // it is the first of the shot: the project's own devices may then be none at all.
    final takeId = cardsState.takeId;
    final media = takeId == null ? state.media : state.mediaForTake(takeId);
    final deviceId = cardsState.deviceId;
    final device = deviceId == null ? null : media.deviceOf(deviceId);
    if (device == null) {
      return const SizedBox.shrink();
    }

    if (cardsState.subSheet == OcptOnSetCardsSubSheet.add) {
      return OcptOnSetCardNameSheet(
        title: tr.onSetCardsAddTitle,
        initialLabel: _proposedName(tr, device.kind),
        actionLabel: tr.onSetCardsAddAction,
        isTaken: (label) => ocptIsMediaCardLabelTaken(label, media.cards),
        onSubmitted: (label) => bloc.add(OcptOnSetCardsCardAddedEvent(label: label)),
        onClosed: () => bloc.add(const OcptOnSetCardsBackRequestedEvent()),
      );
    }

    final states =
        (takeId == null
                ? state.mediaCardStates
                : ocptMediaCardStates(
                    cards: media.cards,
                    loads: media.loads,
                    devices: media.devices,
                  ))
            .where((card) => card.card.kind == device.kind)
            .toList();
    final isRecorder = device.kind == OcptRecordingDeviceKind.soundRecorder;
    final followedDate = state.followedDate;
    final dayFolderLabel = followedDate == null ? '' : ocptDayFolderLabel(followedDate);
    final deviceLines = media.lines.where((line) => line.deviceId == device.id).toList()
      ..sort((a, b) => state.recordedAtOf(a.takeId).compareTo(state.recordedAtOf(b.takeId)));

    return OcptOnSetCardChangeSheet(
      deviceLabel: device.label,
      kind: device.kind,
      reusable: [
        for (final card in states)
          if (card.status == OcptMediaCardStatus.reusable) card,
      ],
      others: [
        for (final card in states)
          if (card.status != OcptMediaCardStatus.reusable) card,
      ],
      chosenCardId: cardsState.chosenCardId,
      isNoCardChosen: cardsState.isNoCardChosen,
      isNotFormatted: cardsState.isNotFormatted,
      isOthersOpen: cardsState.isOthersOpen,
      proposedReelLabel: ocptReelProposedForCardChange(
        device: device,
        loads: media.loads,
        lines: media.lines,
        isBetweenTakes: cardsState.takeId == null,
        dayFolderLabel: isRecorder ? dayFolderLabel : '',
      ),
      firstClipNumber: ocptRestartedFileNumber(
        deviceLines.isEmpty ? '' : deviceLines.last.fileNumber,
      ),
      currentDate: followedDate,
      dayDates: state.dayDates,
      onCardChosen: (card) => _chooseCard(context, bloc, card, device.kind),
      onNoCardChosen: () => bloc.add(const OcptOnSetCardsNoCardChosenEvent()),
      onNotFormattedSet: (isNotFormatted) =>
          bloc.add(OcptOnSetCardsNotFormattedSetEvent(isNotFormatted: isNotFormatted)),
      onOthersToggled: () => bloc.add(const OcptOnSetCardsOthersToggledEvent()),
      onNewCardRequested: () => bloc.add(const OcptOnSetCardsNewCardRequestedEvent()),
      onConfirmed: (label) => bloc.add(OcptOnSetCardsCardChangedEvent(reelLabel: label)),
      onClosed: () => bloc.add(const OcptOnSetCardsBackRequestedEvent()),
    );
  }

  /// Get the name proposed for a new card of [kind].
  String _proposedName(Tr tr, OcptRecordingDeviceKind kind) => ocptNextMediaCardLabel(
    [for (final card in state.media.cards) card.label],
    pattern: kind == OcptRecordingDeviceKind.soundRecorder
        ? tr.onSetCardsSoundLabelPattern(ocptMediaCardNumberPlaceholder)
        : tr.onSetCardsLabelPattern(ocptMediaCardNumberPlaceholder),
  );

  /// Choose [card], asking first through `OcptConfirmDialog` when its reel is not backed up twice.
  Future<void> _chooseCard(
    BuildContext context,
    OcptOnSetCardsBloc bloc,
    OcptMediaCardState card,
    OcptRecordingDeviceKind kind,
  ) async {
    final reel = card.reel;
    final isRisky =
        card.status == OcptMediaCardStatus.toOffload ||
        card.status == OcptMediaCardStatus.singleCopy;
    if (!isRisky || reel == null) {
      bloc.add(OcptOnSetCardsCardChosenEvent(cardId: card.card.id));
      return;
    }

    final tr = Tr.of(context);
    final place = ocptOnSetReelPlaceOf(tr, kind, reel.label);
    final confirmed = await OcptConfirmDialog.show(
      context,
      title: tr.onSetCardsConfirmTitle,
      message: card.status == OcptMediaCardStatus.singleCopy
          ? tr.onSetCardsConfirmSingleCopy(card.card.label, place)
          : tr.onSetCardsConfirmToOffload(card.card.label, place),
      cancelLabel: tr.onSetCancelAction,
      confirmLabel: tr.onSetCardsConfirmAction,
      isDestructive: false,
    );
    if (confirmed == true) {
      bloc.add(OcptOnSetCardsCardChosenEvent(cardId: card.card.id));
    }
  }
}
