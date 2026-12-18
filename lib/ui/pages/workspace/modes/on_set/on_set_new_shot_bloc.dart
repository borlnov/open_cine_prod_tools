// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_list_service.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_sync_device_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_new_shot.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_view_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_gesture_push.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

/// The bloc of the new shot view of the on-set mode: adding a shot during the shoot, and warning
/// when two devices added one at once.
///
/// It writes through `OcptOnSetService.createShotOnSet` (the shot, its marker, what it takes over
/// and its place in the day, in one transaction) and `OcptShotListService.deleteShot`, then asks
/// the mode bloc to read the shot lists again. A shot is added by a gesture, so it pushes at once
/// to the other devices ([OcptOnSetGesturePush]); the view holds no typed edit, so it has nothing
/// to flush. That the new shot also becomes the current one is the view's to ask of the shot view
/// (`shotToDesignateId`), and so is opening the new shot's sheet, where it is filled in
/// (`createdShotId`): a view bloc never knows a sibling.
///
/// **The alert is an alert, never a merge.** Two devices adding "a new shot" at once give two
/// shots, since nothing says the two gestures aimed at one. Who added a shot is read off the stamp
/// of its check reason (`OcptOnSetService.loadAddedOnSetOrigins`), which carries the id of the
/// device that wrote it; when it arrived is the moment this device first saw it, since the stamps
/// carry no clock. A shot already there when the mode opened never warns.
class OcptOnSetNewShotBloc
    extends AbsOcptViewBloc<OcptOnSetNewShotState, OcptOnSetState, OcptOnSetBloc> {
  /// The manager used to access the project currently open.
  final OcptProjectsManager _projectsManager;

  /// The service adding the shot.
  final OcptOnSetService _onSetService;

  /// The service deleting a shot.
  final OcptShotListService _shotListService;

  /// The service reading the names of the devices, or null when it is resolved from the sync
  /// manager that is registered when it is needed.
  final OcptSyncDeviceService? _deviceService;

  /// The push of a gesture to the other devices once it is written.
  final OcptOnSetGesturePush _gesturePush;

  /// The clock the creations and the arrivals are dated from.
  final DateTime Function() _now;

  /// Class constructor, taking the mode bloc this view belongs to; each other collaborator
  /// defaulting to the one the global manager registered. [now] is the clock, which a test
  /// replaces; [syncManager] is the one the gestures push through and the names are read from.
  OcptOnSetNewShotBloc({
    required super.modeBloc,
    OcptProjectsManager? projectsManager,
    OcptOnSetService? onSetService,
    OcptShotListService? shotListService,
    OcptSyncDeviceService? deviceService,
    DateTime Function()? now,
    OcptSyncManager? syncManager,
  }) : _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _onSetService =
           onSetService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetService,
       _shotListService =
           shotListService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).shotListService,
       _deviceService = deviceService ?? syncManager?.deviceService,
       _gesturePush = OcptOnSetGesturePush(syncManager: syncManager),
       _now = now ?? DateTime.now,
       super(const OcptOnSetNewShotState.init()) {
    add(const OcptOnSetNewShotOriginsRefreshedEvent());
  }

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptOnSetNewShotRequestedEvent>(_onRequested);
    on<OcptOnSetNewShotClosedEvent>(_onClosed);
    on<OcptOnSetNewShotSequencesToggledEvent>(_onSequencesToggled);
    on<OcptOnSetNewShotSequencePickedEvent>(_onSequencePicked);
    on<OcptOnSetNewShotTakeOverToggledEvent>(_onTakeOverToggled);
    on<OcptOnSetNewShotCreatedEvent>(_onCreated);
    on<OcptOnSetNewShotOriginsRefreshedEvent>(_onOriginsRefreshed);
    on<OcptOnSetNewShotDuplicateKeptEvent>(_onDuplicateKept);
    on<OcptOnSetNewShotOwnDeletedEvent>(_onOwnDeleted);
    on<OcptOnSetNewShotWriteErrorDismissedEvent>(_onWriteErrorDismissed);
  }

  /// Read who added the shots again whenever the mode read its data again, since what another
  /// device wrote arrives through a reload.
  @override
  Future<void> onModeStateChanged(
    OcptViewModeStateChangedEvent<OcptOnSetState> event,
    Emitter<OcptOnSetNewShotState> emitter,
  ) async {
    if (event.hasReloaded) {
      add(const OcptOnSetNewShotOriginsRefreshedEvent());
    }
  }

  /// Open the sheet, back on its proposals, unless the preview is read-only.
  Future<void> _onRequested(
    OcptOnSetNewShotRequestedEvent event,
    Emitter<OcptOnSetNewShotState> emitter,
  ) async {
    if (modeBloc.state.isReadOnly) {
      return;
    }

    emitter(state.copyWithSheetReset());
    if (modeBloc.state.panel != OcptOnSetPanel.newShot) {
      addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.newShot));
    }
  }

  /// Close the sheet.
  Future<void> _onClosed(
    OcptOnSetNewShotClosedEvent event,
    Emitter<OcptOnSetNewShotState> emitter,
  ) async {
    emitter(state.copyWithSheetReset());
    if (modeBloc.state.panel == OcptOnSetPanel.newShot) {
      addToMode(const OcptOnSetPanelClosedEvent());
    }
  }

  /// Show the list of sequences, or the sheet again.
  Future<void> _onSequencesToggled(
    OcptOnSetNewShotSequencesToggledEvent event,
    Emitter<OcptOnSetNewShotState> emitter,
  ) async {
    emitter(state.copyWithSequencesShown(isShown: event.isShown));
  }

  /// Add to the sequence picked from now on.
  Future<void> _onSequencePicked(
    OcptOnSetNewShotSequencePickedEvent event,
    Emitter<OcptOnSetNewShotState> emitter,
  ) async {
    emitter(state.copyWithSequencePicked(sceneId: event.sceneId));
  }

  /// Flip "Take over the current shot" from what it shows now.
  Future<void> _onTakeOverToggled(
    OcptOnSetNewShotTakeOverToggledEvent event,
    Emitter<OcptOnSetNewShotState> emitter,
  ) async {
    emitter(state.copyWithTakeOverChosen(isChosen: !_isTakingOver()));
  }

  /// Add the shot, then close the sheet, or hand the new shot over to become the current one.
  Future<void> _onCreated(
    OcptOnSetNewShotCreatedEvent event,
    Emitter<OcptOnSetNewShotState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final modeState = modeBloc.state;
    final dayId = modeState.selectedDayId;
    final sceneId = _sceneId();
    if (project == null || dayId == null || sceneId == null || modeState.isReadOnly) {
      return;
    }

    final current = modeState.liveShot;
    final created = await _onSetService.createShotOnSet(
      database: project.database,
      sceneId: sceneId,
      dayId: dayId,
      afterShotId: current?.id,
      takeOverShotId: current != null && _isTakingOver() ? current.id : null,
    );
    if (created.isError) {
      emitter(state.copyToWriteFailed());
      return;
    }

    final shotId = created.value;
    if (shotId == null) {
      return;
    }
    unawaited(_gesturePush());
    if (!await modeBloc.reload({OcptOnSetReloadScope.plan})) {
      return;
    }

    final creations = {...state.ownCreations, shotId: (sceneId: sceneId, createdAt: _now())};
    emitter(
      state.copyWithCreated(
        ownCreations: creations,
        createdShotId: shotId,
        shotToDesignateId: event.isShotNow ? shotId : null,
      ),
    );
  }

  /// Read who added the shots to be completed, and take the ones not seen before for arrivals.
  Future<void> _onOriginsRefreshed(
    OcptOnSetNewShotOriginsRefreshedEvent event,
    Emitter<OcptOnSetNewShotState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final read = await _onSetService.loadAddedOnSetOrigins(database: project.database);
    if (read.isError) {
      return;
    }

    final origins = read.value!;
    final others = origins.shotIdsOfOthers.toSet();
    final names = await _loadNames(project.database);
    final arrivalIds = {for (final arrival in state.arrivals) arrival.shotId};
    final now = _now();

    final arrivals = [
      for (final arrival in state.arrivals)
        if (others.contains(arrival.shotId)) arrival,
      if (state.hasBaseline)
        for (final shotId in others)
          if (!state.knownOtherShotIds.contains(shotId) && !arrivalIds.contains(shotId))
            (shotId: shotId, deviceId: origins.deviceIdByShotId[shotId]!, arrivedAt: now),
    ];

    emitter(
      state.copyWithOrigins(
        arrivals: arrivals,
        knownOtherShotIds: {...state.knownOtherShotIds, ...others},
        deviceNames: names ?? state.deviceNames,
      ),
    );
  }

  /// Stop warning about the shot of the other device.
  Future<void> _onDuplicateKept(
    OcptOnSetNewShotDuplicateKeptEvent event,
    Emitter<OcptOnSetNewShotState> emitter,
  ) async {
    emitter(state.copyWithDismissed(shotId: event.shotId));
  }

  /// Delete the shot this device added, and make the other one current when this one was.
  ///
  /// The service keeps a shot that has takes. The alert asks nothing for one, so that answer means
  /// a take arrived since: the write is told as failed.
  Future<void> _onOwnDeleted(
    OcptOnSetNewShotOwnDeletedEvent event,
    Emitter<OcptOnSetNewShotState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final dayId = modeBloc.state.selectedDayId;
    if (project == null || modeBloc.state.isReadOnly) {
      return;
    }

    final wasCurrent = modeBloc.state.liveShot?.id == event.ownShotId;
    OcptDatabaseResult<bool>? deleted;
    final written = await writeImmediately(
      () async => deleted = await _deleteShot(project.database, event.ownShotId),
    );
    if (written.isError || deleted?.value == false) {
      emitter(state.copyToWriteFailed());
      return;
    }

    if (wasCurrent && dayId != null) {
      final designated = await writeImmediately(
        () => _designate(project.database, dayId, event.keptShotId),
      );
      if (designated.isError) {
        emitter(state.copyToWriteFailed());
        return;
      }
    }
    unawaited(_gesturePush());
    if (!await modeBloc.reload({OcptOnSetReloadScope.plan, OcptOnSetReloadScope.onSet})) {
      return;
    }

    emitter(state.copyWithOwnDeleted(ownShotId: event.ownShotId, keptShotId: event.keptShotId));
  }

  /// Dismiss the write error.
  Future<void> _onWriteErrorDismissed(
    OcptOnSetNewShotWriteErrorDismissedEvent event,
    Emitter<OcptOnSetNewShotState> emitter,
  ) async {
    emitter(state.copyWithWriteErrorDismissed());
  }

  /// Delete the shot [shotId] through `OcptShotListService.deleteShot`.
  @useResult
  Future<OcptDatabaseResult<bool>> _deleteShot(OcptProjectDatabase database, String shotId) =>
      _shotListService.deleteShot(database: database, shotId: shotId);

  /// Make [shotId] the shot being shot on [dayId] through `OcptOnSetService.setActiveShot`.
  @useResult
  Future<OcptDatabaseOutcome> _designate(
    OcptProjectDatabase database,
    String dayId,
    String shotId,
  ) => _onSetService.setActiveShot(database: database, dayId: dayId, shotId: shotId);

  /// Get the id of the sequence the shot would be added to now, or null when the day holds none.
  String? _sceneId() {
    final modeState = modeBloc.state;

    return ocptOnSetNewShotSceneId(
      sequences: ocptOnSetDaySequences(modeState.shotLists, modeState.lines),
      currentSceneId: modeState.liveShot?.sceneId,
      chosenSceneId: state.chosenSceneId,
    );
  }

  /// Tell whether the shot would take over the current shot now: what was ticked by hand, else
  /// whether the sequence is the one of the current shot.
  bool _isTakingOver() {
    final current = modeBloc.state.liveShot;
    if (current == null) {
      return false;
    }

    return state.isTakeOverChosen ?? current.sceneId == _sceneId();
  }

  /// Read the names of the devices, or null when there is no way to read them or it failed.
  Future<Map<String, String>?> _loadNames(OcptProjectDatabase database) async {
    final service = _deviceService ?? _registeredDeviceService();
    if (service == null) {
      return null;
    }

    final names = await service.loadNames(database: database);

    return names.isError ? null : names.value;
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
