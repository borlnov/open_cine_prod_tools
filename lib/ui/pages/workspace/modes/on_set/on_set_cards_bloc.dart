// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_media_cards_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_sync_device_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_media_card_rules.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_pending_edits.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_cards_sub_sheet.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_pending_writes_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_view_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_gesture_push.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

/// How long the typing of who offloaded a reel pauses before it is written.
const _ocptOffloadedByDebounce = Duration(milliseconds: 600);

/// The bloc of the cards view of the on-set mode: the option tracking the physical cards, the list
/// of the cards, the record of one, and the change of the card of a device.
///
/// It writes everything the cards sheets do through `OcptOnSetMediaCardsService`, then asks the
/// mode bloc to read the data again, and pushes the gesture to the other devices at once
/// ([OcptOnSetGesturePush]). The sheets it serves are the mode's `OcptOnSetPanel.cardTracking`
/// and `OcptOnSetPanel.cards` panels, and the change of card the devices sheet of a take shows in
/// its own place; the bloc holds what they are about: the segment, the sheet over the list, the
/// card and the device, the choice made in the change of card, and who offloaded a reel as it is
/// typed, which goes through a debounce and a flush like every typed text.
class OcptOnSetCardsBloc
    extends AbsOcptViewBloc<OcptOnSetCardsState, OcptOnSetState, OcptOnSetBloc> {
  /// The manager used to access the project currently open.
  final OcptProjectsManager _projectsManager;

  /// The service writing the option, the cards and their reels.
  final OcptOnSetMediaCardsService _cardsService;

  /// The service creating the first take of a shot along with the gesture made on it.
  final OcptOnSetService _onSetService;

  /// The push of a gesture to the other devices once it is written.
  final OcptOnSetGesturePush _gesturePush;

  /// The sync device service naming the devices, handed in by a test, or null to resolve it.
  final OcptSyncDeviceService? _deviceService;

  /// The manager giving the id of this device, handed in by a test, or null to resolve it.
  final OcptPropertiesManager? _propertiesManager;

  /// Class constructor, taking the mode bloc this view belongs to; each other collaborator
  /// defaulting to the one the global manager registered. [syncManager] is the one the gestures
  /// push through.
  OcptOnSetCardsBloc({
    required super.modeBloc,
    OcptProjectsManager? projectsManager,
    OcptOnSetMediaCardsService? cardsService,
    OcptSyncManager? syncManager,
    OcptSyncDeviceService? deviceService,
    this._propertiesManager,
  }) : _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _cardsService =
           cardsService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetMediaCardsService,
       _onSetService = (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetService,
       _gesturePush = OcptOnSetGesturePush(syncManager: syncManager),
       _deviceService = deviceService ?? syncManager?.deviceService,
       super(const OcptOnSetCardsState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptOnSetCardsTrackingSetEvent>(_onTrackingSet);
    on<OcptOnSetCardsOpenedEvent>(_onOpened);
    on<OcptOnSetCardsSegmentSelectedEvent>(_onSegmentSelected);
    on<OcptOnSetCardsClosedEvent>(_onClosed);
    on<OcptOnSetCardsBackRequestedEvent>(_onBackRequested);
    on<OcptOnSetCardsDeviceSheetLeftEvent>(_onDeviceSheetLeft);
    on<OcptOnSetCardsCardOpenedEvent>(_onCardOpened);
    on<OcptOnSetCardsAddRequestedEvent>(_onAddRequested);
    on<OcptOnSetCardsRenameRequestedEvent>(_onRenameRequested);
    on<OcptOnSetCardsCardAddedEvent>(_onCardAdded);
    on<OcptOnSetCardsCardRenamedEvent>(_onCardRenamed);
    on<OcptOnSetCardsCardDeletedEvent>(_onCardDeleted);
    on<OcptOnSetCardsReelOffloadedEvent>(_onReelOffloaded);
    on<OcptOnSetCardsReelCopyAddedEvent>(_onReelCopyAdded);
    on<OcptOnSetCardsLastActionUndoneEvent>(_onLastActionUndone);
    on<OcptOnSetCardsOffloadedByChangedEvent>(_onOffloadedByChanged);
    on<OcptOnSetCardsOffloadedByFlushRequestedEvent>(_onOffloadedByFlushRequested);
    on<OcptOnSetCardsPutInDeviceRequestedEvent>(_onPutInDeviceRequested);
    on<OcptOnSetCardsChangeRequestedEvent>(_onChangeRequested);
    on<OcptOnSetCardsCardChosenEvent>(_onCardChosen);
    on<OcptOnSetCardsNoCardChosenEvent>(_onNoCardChosen);
    on<OcptOnSetCardsNotFormattedSetEvent>(_onNotFormattedSet);
    on<OcptOnSetCardsOthersToggledEvent>(_onOthersToggled);
    on<OcptOnSetCardsNewCardRequestedEvent>(_onNewCardRequested);
    on<OcptOnSetCardsCardChangedEvent>(_onCardChanged);
    on<OcptOnSetCardsWriteErrorDismissedEvent>(_onWriteErrorDismissed);
  }

  /// Forget the sheets when a move of the selection leaves them, and the sheet of a card or a
  /// device that is gone.
  @override
  Future<void> onModeStateChanged(
    OcptViewModeStateChangedEvent<OcptOnSetState> event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    if (state.subSheet == OcptOnSetCardsSubSheet.none) {
      return;
    }

    final sheetTakeId = state.takeId;
    final media = sheetTakeId == null
        ? modeBloc.state.media
        : modeBloc.state.mediaForTake(sheetTakeId);
    final cardId = state.cardId;
    final deviceId = state.deviceId;
    final isGone =
        event.hasReloaded &&
        ((cardId != null && media.cardOf(cardId) == null) ||
            (deviceId != null && media.deviceOf(deviceId) == null));
    if (isGone || event.hasSelectionMoved) {
      emitter(state.copyWithSheetClosed());
    }
  }

  /// Write the names typed of who offloaded the reels and not yet written, and forget what was
  /// written.
  @override
  Future<OcptPendingWritesStatus> onFlushRequested(Emitter<OcptOnSetCardsState> emitter) async {
    cancelDebounce();
    final pending = state.pendingOffloadedBy;
    if (pending.isEmpty) {
      return OcptPendingWritesStatus.nothingToWrite;
    }

    final project = _projectsManager.currentProject;
    if (project == null) {
      emitter(state.copyWithPendingOffloadedBy(const {}));
      return OcptPendingWritesStatus.ok;
    }

    final written = await _writeOffloadedBy(project.database, pending);
    if (written.isError) {
      return OcptPendingWritesStatus.failed;
    }

    if (!await modeBloc.reload({OcptOnSetReloadScope.onSet})) {
      return OcptPendingWritesStatus.failed;
    }

    emitter(
      state.copyWithPendingOffloadedBy(
        ocptPendingEditsAfterWrite(current: state.pendingOffloadedBy, written: pending),
      ),
    );

    return OcptPendingWritesStatus.ok;
  }

  /// Write the names typed without emitting: the widget leaving the tree and the bloc closing both
  /// run this.
  @override
  Future<void> flushPendingWritesWithoutState() async {
    cancelDebounce();
    final edits = state.pendingOffloadedBy;
    final project = _projectsManager.currentProject;
    if (edits.isEmpty || project == null) {
      return;
    }

    final _ = await flushEditsWithoutState(
      edits,
      (unwritten) => _writeOffloadedBy(project.database, unwritten),
    );
  }

  /// Turn the tracking on or off for the whole crew. Under a read-only preview nothing is written.
  Future<void> _onTrackingSet(
    OcptOnSetCardsTrackingSetEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null || modeBloc.state.isReadOnly) {
      return;
    }

    final _ = await _write(
      emitter,
      () => _cardsService.setTracksMediaOffload(database: project.database, tracks: event.tracks),
    );
  }

  /// Open the sheet of the cards on the segment of the event, and read who this device is.
  Future<void> _onOpened(
    OcptOnSetCardsOpenedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    emitter(
      state.copyWithListOpened(
        kind: event.kind,
        isReadOnly: event.isReadOnly || modeBloc.state.isReadOnly,
      ),
    );
    _showPanel(OcptOnSetPanel.cards);

    final ownDeviceId = await _loadOwnDeviceId();
    final project = _projectsManager.currentProject;
    final names = project == null ? null : await _loadNames(project.database);
    if (isClosing) {
      return;
    }

    emitter(state.copyWithDevices(ownDeviceId: ownDeviceId, deviceNames: names));
  }

  /// Show the cards of the kind the event names.
  Future<void> _onSegmentSelected(
    OcptOnSetCardsSegmentSelectedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    emitter(state.copyWithSegment(event.kind));
  }

  /// Close the sheet of the cards and forget what it held.
  Future<void> _onClosed(
    OcptOnSetCardsClosedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    await onFlushRequested(emitter);
    emitter(state.copyWithSheetClosed().copyWithDeparture(null));
    if (modeBloc.state.panel == OcptOnSetPanel.cards) {
      addToMode(const OcptOnSetPanelClosedEvent());
    }
  }

  /// Go back from the sheet that is open to the one it was opened from, and from the list close it.
  Future<void> _onBackRequested(
    OcptOnSetCardsBackRequestedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    switch (state.subSheet) {
      case OcptOnSetCardsSubSheet.none:
        await _onClosed(const OcptOnSetCardsClosedEvent(), emitter);
      case OcptOnSetCardsSubSheet.record:
        await onFlushRequested(emitter);
        emitter(state.copyWithSheetClosed());
      case OcptOnSetCardsSubSheet.add when state.isAddingFromChange:
        emitter(state.copyWithAddingClosed());
      case OcptOnSetCardsSubSheet.add:
      case OcptOnSetCardsSubSheet.rename:
      case OcptOnSetCardsSubSheet.pickDevice:
        emitter(
          state.copyWithSubSheet(
            subSheet: state.cardId == null
                ? OcptOnSetCardsSubSheet.none
                : OcptOnSetCardsSubSheet.record,
            cardId: state.cardId,
          ),
        );
      case OcptOnSetCardsSubSheet.change:
        emitter(
          state.copyWithSubSheet(
            subSheet: state.cardId == null
                ? OcptOnSetCardsSubSheet.none
                : OcptOnSetCardsSubSheet.record,
            cardId: state.cardId,
          ),
        );
    }
  }

  /// Forget the change of card of the devices sheet of a take once that sheet is gone.
  Future<void> _onDeviceSheetLeft(
    OcptOnSetCardsDeviceSheetLeftEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    if (isClosing) {
      return;
    }

    emitter(state.copyWithSheetClosed().copyWithDeparture(null));
  }

  /// Open the record of the card the event names.
  Future<void> _onCardOpened(
    OcptOnSetCardsCardOpenedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    if (state.isListReadOnly || modeBloc.state.media.cardOf(event.cardId) == null) {
      return;
    }

    emitter(
      state
          .copyWithSubSheet(subSheet: OcptOnSetCardsSubSheet.record, cardId: event.cardId)
          .copyWithDeparture(null),
    );
  }

  /// Open the sheet declaring a card.
  Future<void> _onAddRequested(
    OcptOnSetCardsAddRequestedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    if (state.isListReadOnly) {
      return;
    }

    emitter(state.copyWithSubSheet(subSheet: OcptOnSetCardsSubSheet.add));
  }

  /// Open the sheet renaming the card whose record is open.
  Future<void> _onRenameRequested(
    OcptOnSetCardsRenameRequestedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    if (state.cardId == null) {
      return;
    }

    emitter(state.copyWithSubSheet(subSheet: OcptOnSetCardsSubSheet.rename, cardId: state.cardId));
  }

  /// Declare the card, and choose it when the sheet was opened from the change of card.
  Future<void> _onCardAdded(
    OcptOnSetCardsCardAddedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final label = event.label.trim();
    final media = modeBloc.state.media;
    if (project == null ||
        label.isEmpty ||
        ocptIsMediaCardLabelTaken(label, media.cards) ||
        state.isListReadOnly && !state.isAddingFromChange) {
      return;
    }

    final known = {for (final card in media.cards) card.id};
    final isFromChange = state.isAddingFromChange;
    final kind = isFromChange ? _deviceKind() : state.segment;
    if (kind == null) {
      return;
    }

    if (!await _write(
      emitter,
      () => _cardsService.createCard(database: project.database, kind: kind, label: label),
    )) {
      return;
    }

    final created = modeBloc.state.media.cards.where((card) => !known.contains(card.id));
    final createdId = created.isEmpty ? null : created.first.id;
    if (isFromChange) {
      emitter(state.copyWithAddingClosed().copyWithCardChosen(createdId));
      return;
    }

    emitter(state.copyWithSubSheet(subSheet: OcptOnSetCardsSubSheet.none));
  }

  /// Rename the card whose record is open.
  Future<void> _onCardRenamed(
    OcptOnSetCardsCardRenamedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final cardId = state.cardId;
    final label = event.label.trim();
    if (project == null ||
        cardId == null ||
        label.isEmpty ||
        ocptIsMediaCardLabelTaken(label, modeBloc.state.media.cards, exceptCardId: cardId)) {
      return;
    }

    if (!await _write(
      emitter,
      () => _cardsService.renameCard(database: project.database, cardId: cardId, label: label),
    )) {
      return;
    }

    emitter(state.copyWithSubSheet(subSheet: OcptOnSetCardsSubSheet.record, cardId: cardId));
  }

  /// Delete the card whose record is open, which never held a reel.
  Future<void> _onCardDeleted(
    OcptOnSetCardsCardDeletedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final cardId = state.cardId;
    if (project == null || cardId == null) {
      return;
    }

    final written = await writeImmediately(() async {
      final deleted = await _cardsService.deleteCard(database: project.database, cardId: cardId);

      return OcptDatabaseOutcome(status: deleted.status, extraInfo: deleted.extraInfo);
    });
    if (written.isError) {
      emitter(state.copyToWriteFailed());
      return;
    }

    unawaited(_gesturePush());
    if (await modeBloc.reload({OcptOnSetReloadScope.onSet})) {
      emitter(state.copyWithSheetClosed());
    }
  }

  /// Note that the reel was offloaded, by the name the event carries.
  Future<void> _onReelOffloaded(
    OcptOnSetCardsReelOffloadedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final _ = await _write(
      emitter,
      () => _cardsService.markReelOffloaded(
        database: project.database,
        reelId: event.reelId,
        offloadedBy: event.offloadedBy,
      ),
    );
  }

  /// Note one more copy of the reel.
  Future<void> _onReelCopyAdded(
    OcptOnSetCardsReelCopyAddedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final _ = await _write(
      emitter,
      () => _cardsService.addReelCopy(database: project.database, reelId: event.reelId),
    );
  }

  /// Take back the last thing noted about the reel.
  Future<void> _onLastActionUndone(
    OcptOnSetCardsLastActionUndoneEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    cancelDebounce();
    emitter(state.copyWithPendingOffloadedBy(const {}));
    final _ = await _write(
      emitter,
      () => _cardsService.undoLastReelAction(database: project.database, reelId: event.reelId),
    );
  }

  /// Remember who offloaded the reel, as typed, and write it once the typing pauses.
  Future<void> _onOffloadedByChanged(
    OcptOnSetCardsOffloadedByChangedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    if (modeBloc.state.isReadOnly) {
      return;
    }

    rememberEditBase(
      event.reelId,
      table: 'media_loads',
      rowId: event.reelId,
      column: 'offloadedBy',
      stored: () => modeBloc.state.media.loadOf(event.reelId)?.offloadedBy,
    );
    emitter(
      state.copyWithPendingOffloadedBy(
        Map.of(state.pendingOffloadedBy)..[event.reelId] = event.offloadedBy,
      ),
    );
    restartDebounce(_ocptOffloadedByDebounce, const OcptOnSetCardsOffloadedByFlushRequestedEvent());
  }

  /// Write the names typed once the debounce fires, or the field was submitted or left.
  Future<void> _onOffloadedByFlushRequested(
    OcptOnSetCardsOffloadedByFlushRequestedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    final status = await onFlushRequested(emitter);
    if (status == OcptPendingWritesStatus.failed) {
      emitter(state.copyToWriteFailed());
    }
  }

  /// Put the card whose record is open in a device: straight on with the only one of its kind, or
  /// after asking which.
  Future<void> _onPutInDeviceRequested(
    OcptOnSetCardsPutInDeviceRequestedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    final cardId = state.cardId;
    final card = cardId == null ? null : modeBloc.state.media.cardOf(cardId);
    if (card == null || state.isListReadOnly) {
      return;
    }

    final devices = modeBloc.state.media.devices.where((device) => device.kind == card.kind);
    if (devices.isEmpty) {
      return;
    }

    if (devices.length == 1) {
      _openChange(emitter, deviceId: devices.first.id, takeId: null, cardId: card.id);
      return;
    }

    emitter(state.copyWithSubSheet(subSheet: OcptOnSetCardsSubSheet.pickDevice, cardId: card.id));
  }

  /// Open the change of card of the device the event names.
  Future<void> _onChangeRequested(
    OcptOnSetCardsChangeRequestedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    if (modeBloc.state.isReadOnly ||
        modeBloc.state.mediaForTake(event.takeId ?? '').deviceOf(event.deviceId) == null) {
      return;
    }

    _openChange(emitter, deviceId: event.deviceId, takeId: event.takeId, cardId: event.cardId);
    if (event.takeId == null && modeBloc.state.panel != OcptOnSetPanel.cards) {
      _showPanel(OcptOnSetPanel.cards);
    }

    final project = _projectsManager.currentProject;
    if (state.ownDeviceId.isEmpty && project != null) {
      final ownDeviceId = await _loadOwnDeviceId();
      final names = await _loadNames(project.database);
      if (!isClosing) {
        emitter(state.copyWithDevices(ownDeviceId: ownDeviceId, deviceNames: names));
      }
    }
  }

  /// Choose the card the event names, for the device whose card is changed.
  Future<void> _onCardChosen(
    OcptOnSetCardsCardChosenEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    final card = modeBloc.state.media.cardOf(event.cardId);
    final device = _changedDevice();
    if (card == null || device == null || card.kind != device.kind) {
      return;
    }

    emitter(state.copyWithCardChosen(event.cardId));
  }

  /// Choose no card at all for the device whose card is changed.
  Future<void> _onNoCardChosen(
    OcptOnSetCardsNoCardChosenEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    emitter(state.copyWithNoCardChosen());
  }

  /// Say whether the card chosen went back in its device not formatted.
  Future<void> _onNotFormattedSet(
    OcptOnSetCardsNotFormattedSetEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    emitter(state.copyWithNotFormatted(isNotFormatted: event.isNotFormatted));
  }

  /// Unfold or fold the cards that are not to be reused.
  Future<void> _onOthersToggled(
    OcptOnSetCardsOthersToggledEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    emitter(state.copyWithOthersToggled());
  }

  /// Open the sheet declaring a card from the change of card.
  Future<void> _onNewCardRequested(
    OcptOnSetCardsNewCardRequestedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    emitter(state.copyWithAddingFromChange());
  }

  /// Confirm the change of card: write the choice, then say when a card left un-offloaded.
  Future<void> _onCardChanged(
    OcptOnSetCardsCardChangedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final device = _changedDevice();
    final media = modeBloc.state.mediaForTake(state.takeId ?? '');
    final chosenId = state.isNoCardChosen ? null : state.chosenCardId;
    if (project == null ||
        device == null ||
        modeBloc.state.isReadOnly ||
        (chosenId == null && !state.isNoCardChosen)) {
      return;
    }

    final leaving = ocptCurrentReelOf(device.id, media.loads);
    final leavingCardId = leaving?.cardId;
    final leavingCard = leavingCardId == null ? null : media.cardOf(leavingCardId);
    final takeId = state.takeId;
    final isNotFormatted = state.isNotFormatted && chosenId != null;
    if (!await _write(
      emitter,
      () => _cardsService.putCardInDevice(
        database: project.database,
        takeId: takeId,
        deviceId: device.id,
        cardId: chosenId,
        reelLabel: event.reelLabel,
        isNotFormatted: isNotFormatted,
      ),
      takeId: takeId,
    )) {
      return;
    }

    // An empty card that left has nothing to offload: its state says so once the data is read
    // again.
    final isToOffload = modeBloc.state.mediaCardStates.any(
      (card) => card.card.id == leavingCardId && card.status == OcptMediaCardStatus.toOffload,
    );
    final departure = leaving != null && leavingCard != null && isToOffload
        ? OcptOnSetCardDeparture(
            cardLabel: leavingCard.label,
            reelLabel: leaving.label,
            kind: device.kind,
            takeId: takeId,
          )
        : null;
    emitter(state.copyWithSheetClosed().copyWithDeparture(departure));
  }

  /// Dismiss the write error.
  Future<void> _onWriteErrorDismissed(
    OcptOnSetCardsWriteErrorDismissedEvent event,
    Emitter<OcptOnSetCardsState> emitter,
  ) async {
    emitter(state.copyWithWriteErrorDismissed());
  }

  /// Open the change of card of [deviceId] for the take [takeId], with [cardId] chosen.
  void _openChange(
    Emitter<OcptOnSetCardsState> emitter, {
    required String deviceId,
    required String? takeId,
    required String? cardId,
  }) {
    emitter(
      state
          .copyWithChange(deviceId: deviceId, takeId: takeId, cardId: cardId)
          .copyWithDeparture(null),
    );
  }

  /// Get the device whose card the sheet changes, or null.
  OcptRecordingDevice? _changedDevice() {
    final deviceId = state.deviceId;

    return deviceId == null
        ? null
        : modeBloc.state.mediaForTake(state.takeId ?? '').deviceOf(deviceId);
  }

  /// Get the kind of the device whose card the sheet changes, or null.
  OcptRecordingDeviceKind? _deviceKind() => _changedDevice()?.kind;

  /// Show the panel [panel] unless it is already the one shown.
  void _showPanel(OcptOnSetPanel panel) {
    if (modeBloc.state.panel != panel) {
      addToMode(OcptOnSetPanelToggledEvent(panel: panel));
    }
  }

  /// Write who offloaded each reel of [edits], by reel id.
  @useResult
  Future<OcptDatabaseOutcome> _writeOffloadedBy(
    OcptProjectDatabase database,
    Map<String, String> edits,
  ) => writeEachEdit<String, String>(
    edits,
    (reelId, name) => _writeOneOffloadedBy(database, reelId, name),
  );

  /// Write who offloaded the reel [reelId] through `OcptOnSetMediaCardsService.setReelOffloadedBy`.
  @useResult
  Future<OcptDatabaseOutcome> _writeOneOffloadedBy(
    OcptProjectDatabase database,
    String reelId,
    String offloadedBy,
  ) => _cardsService.setReelOffloadedBy(
    database: database,
    reelId: reelId,
    offloadedBy: offloadedBy,
  );

  /// Run [write] at once, push it to the other devices and read the data again; the state tells a
  /// failure. Answer whether it all went well.
  ///
  /// [takeId] is the take the write is about, if any: when it is the pending take, the one nobody
  /// has written yet, the take is created first in the same transaction as [write], so that a
  /// failure of either leaves neither.
  Future<bool> _write(
    Emitter<OcptOnSetCardsState> emitter,
    Future<OcptDatabaseOutcome> Function() write, {
    String? takeId,
  }) async {
    final database = _projectsManager.currentProject?.database;
    final written = await writeImmediately(() async {
      if (database == null || takeId == null) {
        return write();
      }

      final pending = modeBloc.state.pendingTakeFor(takeId);
      if (pending == null && modeBloc.state.takeById(takeId) == null) {
        // The take is neither saved nor one to create: the write cannot be done, which is told.
        return const OcptDatabaseOutcome(status: OcptDatabaseStatus.databaseError);
      }

      final outcome = await _onSetService.writeOnTake(
        database: database,
        pending: pending,
        takeId: takeId,
        write: write,
      );

      return outcome;
    });
    if (written.isError) {
      emitter(state.copyToWriteFailed());
      return false;
    }
    unawaited(_gesturePush());

    return modeBloc.reload({OcptOnSetReloadScope.onSet});
  }

  /// Get the id of this device, or empty when no properties manager is there to say.
  Future<String> _loadOwnDeviceId() async {
    final handedIn = _propertiesManager;
    if (handedIn != null) {
      return handedIn.loadOrCreateDeviceId();
    }

    final managers = AbsGlobalManager.instance?.managers;
    if (managers == null || !managers.isRegistered<OcptPropertiesManager>()) {
      return '';
    }

    return managers.get<OcptPropertiesManager>().loadOrCreateDeviceId();
  }

  /// Get the names the devices of the crew gave themselves, or an empty map when there are none to
  /// read (no sync manager, or a failed read).
  Future<Map<String, String>> _loadNames(OcptProjectDatabase database) async {
    final service = _deviceService ?? _registeredDeviceService();
    if (service == null) {
      return const {};
    }

    final names = await service.loadNames(database: database);

    return names.isError ? const {} : (names.value ?? const {});
  }

  /// Get the device service of the sync manager that is registered, or null when none is.
  OcptSyncDeviceService? _registeredDeviceService() {
    final managers = AbsGlobalManager.instance?.managers;
    if (managers == null || !managers.isRegistered<OcptSyncManager>()) {
      return null;
    }

    return managers.get<OcptSyncManager>().deviceService;
  }
}
