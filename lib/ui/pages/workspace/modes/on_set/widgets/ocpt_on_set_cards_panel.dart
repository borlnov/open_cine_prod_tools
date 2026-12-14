// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card_state.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_device_label.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_media_card_rules.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_cards_sub_sheet.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_card_change_flow.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_card_name_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_card_record_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_cards_sheet.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_pick_sheet.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_card_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_schedule_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

/// The panel of the physical cards: the list of them, and the sheet the cards bloc has open over
/// it (the record of a card, its name, the choice of a device, the change of card).
///
/// The mode opens the confirmation of a deletion from here, so the sheets below only ask. Under a
/// read-only preview, or when the list was opened read only, nothing that writes is offered.
/// Leaving the panel by another route than its close button tells the cards bloc, which forgets
/// the sheet.
class OcptOnSetCardsPanel extends StatefulWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetCardsPanel({super.key, required this.state});

  /// Create the state that tells the cards bloc when the panel leaves the tree.
  @override
  State<OcptOnSetCardsPanel> createState() => _OcptOnSetCardsPanelState();
}

/// The state of [OcptOnSetCardsPanel]: it keeps the cards bloc to tell it, once the panel leaves
/// the tree, where the context can no longer be read.
class _OcptOnSetCardsPanelState extends State<OcptOnSetCardsPanel> {
  /// The cards bloc, read once the panel is mounted.
  late final OcptOnSetCardsBloc _bloc;

  /// Read the cards bloc while the context can still be read.
  @override
  void initState() {
    super.initState();
    _bloc = context.read<OcptOnSetCardsBloc>();
  }

  /// Build the body of the panel.
  @override
  Widget build(BuildContext context) => _OcptOnSetCardsPanelBody(state: widget.state);

  /// Tell the cards bloc the panel is gone, unless the bloc is closing with the mode.
  @override
  void dispose() {
    if (!_bloc.isClosed) {
      _bloc.add(const OcptOnSetCardsDeviceSheetLeftEvent());
    }
    super.dispose();
  }
}

/// The body of [OcptOnSetCardsPanel]: the list, or the sheet the cards bloc has open over it.
class _OcptOnSetCardsPanelBody extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const _OcptOnSetCardsPanelBody({required this.state});

  /// Build the panel as a [BlocBuilder] over the cards bloc.
  @override
  Widget build(BuildContext context) => BlocBuilder<OcptOnSetCardsBloc, OcptOnSetCardsState>(
    builder: (context, cardsState) {
      final bloc = context.read<OcptOnSetCardsBloc>();

      final media = state.media;
      final tr = Tr.of(context);
      final isEditable = !state.isReadOnly && !cardsState.isListReadOnly;
      void back() => bloc.add(const OcptOnSetCardsBackRequestedEvent());
      final cardId = cardsState.cardId;
      final cardState = cardId == null
          ? null
          : state.mediaCardStates.where((card) => card.card.id == cardId).firstOrNull;

      switch (cardsState.subSheet) {
        case OcptOnSetCardsSubSheet.record when cardState != null:
          return _OcptOnSetCardRecord(state: state, cardsState: cardsState, cardState: cardState);
        case OcptOnSetCardsSubSheet.add when !cardsState.isAddingFromChange:
          return OcptOnSetCardNameSheet(
            title: tr.onSetCardsAddTitle,
            initialLabel: ocptNextMediaCardLabel(
              [for (final card in media.cards) card.label],
              pattern: cardsState.segment == OcptRecordingDeviceKind.soundRecorder
                  ? tr.onSetCardsSoundLabelPattern(ocptMediaCardNumberPlaceholder)
                  : tr.onSetCardsLabelPattern(ocptMediaCardNumberPlaceholder),
            ),
            actionLabel: tr.onSetCardsAddAction,
            isTaken: (label) => ocptIsMediaCardLabelTaken(label, media.cards),
            onSubmitted: (label) => bloc.add(OcptOnSetCardsCardAddedEvent(label: label)),
            onClosed: back,
          );
        case OcptOnSetCardsSubSheet.rename when cardState != null:
          return OcptOnSetCardNameSheet(
            title: tr.onSetCardsRenameTitle,
            initialLabel: cardState.card.label,
            actionLabel: tr.onSetCardsRename,
            isTaken: (label) =>
                ocptIsMediaCardLabelTaken(label, media.cards, exceptCardId: cardState.card.id),
            onSubmitted: (label) => bloc.add(OcptOnSetCardsCardRenamedEvent(label: label)),
            onClosed: back,
          );
        case OcptOnSetCardsSubSheet.pickDevice when cardState != null:
          final isRecorder = cardState.card.kind == OcptRecordingDeviceKind.soundRecorder;

          return OcptOnSetPickSheet(
            title: isRecorder ? tr.onSetCardsPickRecorderTitle : tr.onSetCardsPickCameraTitle,
            emptyText: isRecorder ? tr.onSetCardsNoRecorder : tr.onSetCardsNoCamera,
            entries: [
              for (final device in media.devices)
                if (device.kind == cardState.card.kind)
                  (
                    label: isRecorder ? device.label : tr.onSetCameraName(device.label),
                    subtitle: null,
                    isHeader: false,
                    onTap: () => bloc.add(
                      OcptOnSetCardsChangeRequestedEvent(
                        deviceId: device.id,
                        cardId: cardState.card.id,
                      ),
                    ),
                  ),
            ],
            onClosed: back,
          );
        case OcptOnSetCardsSubSheet.change || OcptOnSetCardsSubSheet.add
            when cardsState.deviceId != null:
          return OcptOnSetCardChangeFlow(state: state, cardsState: cardsState);
        case OcptOnSetCardsSubSheet.none:
        case OcptOnSetCardsSubSheet.record:
        case OcptOnSetCardsSubSheet.add:
        case OcptOnSetCardsSubSheet.rename:
        case OcptOnSetCardsSubSheet.pickDevice:
        case OcptOnSetCardsSubSheet.change:
          break;
      }

      final departure = cardsState.departure;

      return OcptOnSetCardsSheet(
        segment: cardsState.segment,
        states: [
          for (final card in state.mediaCardStates)
            if (card.card.kind == cardsState.segment) card,
        ],
        currentDate: state.followedDate,
        dayDates: state.dayDates,
        departureText: departure == null || departure.takeId != null
            ? null
            : tr.onSetCardsDeparture(
                departure.cardLabel,
                ocptOnSetReelPlaceOf(tr, departure.kind, departure.reelLabel),
              ),
        onSegmentSelected: (kind) => bloc.add(OcptOnSetCardsSegmentSelectedEvent(kind: kind)),
        onCardOpened: isEditable
            ? (id) => bloc.add(OcptOnSetCardsCardOpenedEvent(cardId: id))
            : null,
        onAddRequested: isEditable ? () => bloc.add(const OcptOnSetCardsAddRequestedEvent()) : null,
        onClosed: () => bloc.add(const OcptOnSetCardsClosedEvent()),
      );
    },
  );
}

/// The record of a card: the sheet of its state, its reels and the actions its state asks for.
class _OcptOnSetCardRecord extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// The state of the cards bloc.
  final OcptOnSetCardsState cardsState;

  /// Where the card stands.
  final OcptMediaCardState cardState;

  /// Class constructor
  const _OcptOnSetCardRecord({
    required this.state,
    required this.cardsState,
    required this.cardState,
  });

  /// Build the record sheet of the card.
  @override
  Widget build(BuildContext context) {
    final bloc = context.read<OcptOnSetCardsBloc>();
    final media = state.media;
    final tr = Tr.of(context);
    final latest = cardState.reel;
    final reels = ocptReelsLatestFirst(
      media.loads.where((load) => load.cardId == cardState.card.id),
    );
    final lineCounts = <String, int>{};
    for (final line in media.lines) {
      final loadId = line.loadId;
      if (loadId != null) {
        lineCounts[loadId] = (lineCounts[loadId] ?? 0) + 1;
      }
    }
    final isEditable = !state.isReadOnly;
    final isOffloaded = latest != null && latest.offloadedAt != null;
    final ownLabel = cardsState.ownDeviceId.isEmpty
        ? ''
        : ocptDeviceLabel(
            deviceId: cardsState.ownDeviceId,
            names: cardsState.deviceNames,
            unnamedLabel: tr.deviceUnnamedLabel,
          );
    final status = cardState.status;
    final device = cardState.device;

    return OcptOnSetCardRecordSheet(
      state: cardState,
      reels: reels,
      lineCountByReelId: lineCounts,
      dayLabelOf: (reel) => _dayLabelOf(tr, reel),
      currentDate: state.followedDate,
      dayDates: state.dayDates,
      offloadedBy: latest == null
          ? ''
          : (cardsState.pendingOffloadedBy[latest.id] ?? latest.offloadedBy),
      deviceCount: media.devices.where((device) => device.kind == cardState.card.kind).length,
      onOffloaded:
          isEditable &&
              latest != null &&
              latest.shootingDayId != null &&
              !isOffloaded &&
              (status == OcptMediaCardStatus.toOffload || status == OcptMediaCardStatus.inDevice)
          ? () =>
                bloc.add(OcptOnSetCardsReelOffloadedEvent(reelId: latest.id, offloadedBy: ownLabel))
          : null,
      onCopyAdded: isEditable && latest != null && status == OcptMediaCardStatus.singleCopy
          ? () => bloc.add(OcptOnSetCardsReelCopyAddedEvent(reelId: latest.id))
          : null,
      onPutInDevice: isEditable && status == OcptMediaCardStatus.reusable
          ? () => bloc.add(const OcptOnSetCardsPutInDeviceRequestedEvent())
          : null,
      onChangeRequested: isEditable && status == OcptMediaCardStatus.inDevice && device != null
          ? () => bloc.add(OcptOnSetCardsChangeRequestedEvent(deviceId: device.id))
          : null,
      onOffloadedByChanged: isEditable && latest != null
          ? (text) => bloc.add(
              OcptOnSetCardsOffloadedByChangedEvent(reelId: latest.id, offloadedBy: text),
            )
          : null,
      onOffloadedByFlushed: isEditable
          ? () => bloc.add(const OcptOnSetCardsOffloadedByFlushRequestedEvent())
          : null,
      onUndoRequested: isEditable && latest != null
          ? () => bloc.add(OcptOnSetCardsLastActionUndoneEvent(reelId: latest.id))
          : null,
      onRenameRequested: isEditable
          ? () => bloc.add(const OcptOnSetCardsRenameRequestedEvent())
          : null,
      onDeleteRequested: isEditable && reels.isEmpty
          ? () => _requestDeletion(context, cardState.card.label)
          : null,
      onClosed: () => bloc.add(const OcptOnSetCardsBackRequestedEvent()),
    );
  }

  /// Get the label of the day [reel] was opened on, or empty when it was on none.
  String _dayLabelOf(Tr tr, OcptMediaLoad reel) {
    final dayId = reel.shootingDayId;
    final day = dayId == null ? null : state.days.where((day) => day.id == dayId).firstOrNull;

    return day == null ? '' : ocptScheduleDayTagLabel(tr, day.dayNumber);
  }

  /// Ask `OcptConfirmDialog` whether the card is really to be deleted, then tell the bloc.
  Future<void> _requestDeletion(BuildContext context, String label) async {
    final tr = Tr.of(context);
    final bloc = context.read<OcptOnSetCardsBloc>();
    final confirmed = await OcptConfirmDialog.show(
      context,
      title: tr.onSetCardsDeleteTitle(label),
      message: tr.onSetCardsDeleteMessage,
      cancelLabel: tr.onSetCancelAction,
      confirmLabel: tr.onSetCardsDelete,
    );
    if (confirmed == true) {
      bloc.add(const OcptOnSetCardsCardDeletedEvent());
    }
  }
}
