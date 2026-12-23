// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_sound_only_service.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_pending_edits.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sound_only_take.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_attach_step.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_pending_writes_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_view_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_gesture_push.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_sound_only_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_sound_only_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

/// How long the typing of a label pauses before it is written.
const _ocptLabelDebounce = Duration(milliseconds: 600);

/// The bloc of the sound-only view of the on-set mode: the sound-only takes improvised on set,
/// their sheet and what each is attached to.
///
/// It writes through `OcptOnSetSoundOnlyService` (the creation, the label, the attachments) and
/// `OcptOnSetService` (the verdict, the circle, the duration and the deletion, which a sound-only
/// take shares with every take), then asks the mode bloc to read the data again. A gesture pushes
/// at once to the other devices ([OcptOnSetGesturePush]); the label typed does not, and goes
/// through the debounce and the flush every typed edit does. The instant a take started being
/// timed lives in the projects manager's `OcptTakeTimers`, like the takes of the shots.
class OcptOnSetSoundOnlyBloc
    extends AbsOcptViewBloc<OcptOnSetSoundOnlyState, OcptOnSetState, OcptOnSetBloc> {
  /// The manager used to access the project currently open and the takes being timed.
  final OcptProjectsManager _projectsManager;

  /// The service writing the sound-only takes.
  final OcptOnSetSoundOnlyService _soundOnlyService;

  /// The service writing what every take shares.
  final OcptOnSetService _onSetService;

  /// The push of a gesture to the other devices once it is written.
  final OcptOnSetGesturePush _gesturePush;

  /// The clock the timers and the durations are read from.
  final DateTime Function() _now;

  /// Class constructor, taking the mode bloc this view belongs to; each other collaborator
  /// defaulting to the one the global manager registered. [now] is the clock, which a test
  /// replaces; [syncManager] is the one the gestures push through.
  OcptOnSetSoundOnlyBloc({
    required super.modeBloc,
    OcptProjectsManager? projectsManager,
    OcptOnSetSoundOnlyService? soundOnlyService,
    OcptOnSetService? onSetService,
    DateTime Function()? now,
    OcptSyncManager? syncManager,
  }) : _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _soundOnlyService =
           soundOnlyService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetSoundOnlyService,
       _onSetService =
           onSetService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetService,
       _gesturePush = OcptOnSetGesturePush(syncManager: syncManager),
       _now = now ?? DateTime.now,
       super(
         OcptOnSetSoundOnlyState.init(
           startedAtByTakeId:
               (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).takeTimers.snapshot,
         ),
       );

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptOnSetSoundOnlyKindsRequestedEvent>(_onKindsRequested);
    on<OcptOnSetSoundOnlyCreatedEvent>(_onCreated);
    on<OcptOnSetSoundOnlyOpenedEvent>(_onOpened);
    on<OcptOnSetSoundOnlyClosedEvent>(_onClosed);
    on<OcptOnSetSoundOnlyTimerStartedEvent>(_onTimerStarted);
    on<OcptOnSetSoundOnlyTimerStoppedEvent>(_onTimerStopped);
    on<OcptOnSetSoundOnlyVerdictSelectedEvent>(_onVerdictSelected);
    on<OcptOnSetSoundOnlyCircledToggledEvent>(_onCircledToggled);
    on<OcptOnSetSoundOnlyDeletedEvent>(_onDeleted);
    on<OcptOnSetSoundOnlyLabelChangedEvent>(_onLabelChanged);
    on<OcptOnSetSoundOnlyLabelFlushRequestedEvent>(_onLabelFlushRequested);
    on<OcptOnSetSoundOnlyAttachStepOpenedEvent>(_onAttachStepOpened);
    on<OcptOnSetSoundOnlySceneToggledEvent>(_onSceneToggled);
    on<OcptOnSetSoundOnlyScenesConfirmedEvent>(_onScenesConfirmed);
    on<OcptOnSetSoundOnlyShotPickedEvent>(_onShotPicked);
    on<OcptOnSetSoundOnlyShotTakePickedEvent>(_onShotTakePicked);
    on<OcptOnSetSoundOnlyLocationPickedEvent>(_onLocationPicked);
    on<OcptOnSetSoundOnlySetPickedEvent>(_onSetPicked);
    on<OcptOnSetSoundOnlyAttachmentRemovedEvent>(_onAttachmentRemoved);
    on<OcptOnSetSoundOnlyWriteErrorDismissedEvent>(_onWriteErrorDismissed);
  }

  /// Forget the sheet when a move of the selection leaves it or when the take it was about is gone.
  @override
  Future<void> onModeStateChanged(
    OcptViewModeStateChangedEvent<OcptOnSetState> event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    if (event.hasReloaded) {
      _releaseCarriedDurations(emitter);
    }

    final takeId = state.openedTakeId;
    if (takeId == null) {
      return;
    }

    final isGone = event.hasReloaded && modeBloc.state.takeById(takeId) == null;
    if (isGone || event.hasSelectionMoved) {
      emitter(state.copyWithOpened(takeId: null));
      if (isGone && modeBloc.state.panel == OcptOnSetPanel.soundOnly) {
        addToMode(const OcptOnSetPanelClosedEvent());
      }
    }
  }

  /// Write the labels typed and not yet written, and forget what was written.
  @override
  Future<OcptPendingWritesStatus> onFlushRequested(Emitter<OcptOnSetSoundOnlyState> emitter) async {
    cancelDebounce();
    final pending = state.pendingLabels;
    if (pending.isEmpty) {
      return OcptPendingWritesStatus.nothingToWrite;
    }

    final project = _projectsManager.currentProject;
    if (project == null) {
      emitter(state.copyWithLabels(pendingLabels: const {}));
      return OcptPendingWritesStatus.ok;
    }

    final written = await _writeLabels(project.database, pending);
    if (written.isError) {
      return OcptPendingWritesStatus.failed;
    }

    if (!await modeBloc.reload({OcptOnSetReloadScope.onSet})) {
      return OcptPendingWritesStatus.failed;
    }

    emitter(
      state.copyWithLabels(
        pendingLabels: ocptPendingEditsAfterWrite(current: state.pendingLabels, written: pending),
      ),
    );

    return OcptPendingWritesStatus.ok;
  }

  /// Write the labels typed without emitting: the widget leaving the tree and the bloc closing both
  /// run this.
  @override
  Future<void> flushPendingWritesWithoutState() async {
    cancelDebounce();
    final edits = state.pendingLabels;
    final project = _projectsManager.currentProject;
    if (edits.isEmpty || project == null) {
      return;
    }

    final _ = await flushEditsWithoutState(
      edits,
      (unwritten) => _writeLabels(project.database, unwritten),
    );
  }

  /// Open the sheet asking for the nature of a new sound-only take.
  Future<void> _onKindsRequested(
    OcptOnSetSoundOnlyKindsRequestedEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    if (modeBloc.state.isReadOnly) {
      return;
    }

    _showPanel(OcptOnSetPanel.soundOnlyKinds);
  }

  /// Create the sound-only take, time it and open its sheet.
  Future<void> _onCreated(
    OcptOnSetSoundOnlyCreatedEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final dayId = modeBloc.state.selectedDayId;
    if (project == null || dayId == null) {
      return;
    }

    final attachments = _proposedAttachments(event.kind, dayId);
    final created = await _soundOnlyService.createSoundOnly(
      database: project.database,
      shootingDayId: dayId,
      kind: event.kind,
      attachments: attachments,
    );
    if (created.isError) {
      emitter(state.copyToWriteFailed());
      return;
    }
    final takeId = created.value;
    if (takeId == null) {
      return;
    }
    unawaited(_gesturePush());
    if (!await modeBloc.reload({OcptOnSetReloadScope.onSet})) {
      return;
    }

    final timers = _projectsManager.takeTimers..start(takeId, _now());
    emitter(
      state.copyWithOpened(takeId: takeId).copyWithTimers(startedAtByTakeId: timers.snapshot),
    );
    _showPanel(OcptOnSetPanel.soundOnly);
  }

  /// Open the sheet of the take the event names.
  Future<void> _onOpened(
    OcptOnSetSoundOnlyOpenedEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    emitter(state.copyWithOpened(takeId: event.takeId));
    _showPanel(OcptOnSetPanel.soundOnly);
  }

  /// Close the sheet.
  Future<void> _onClosed(
    OcptOnSetSoundOnlyClosedEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    final _ = await flushPendingWrites();
    emitter(state.copyWithOpened(takeId: null));
    if (modeBloc.state.panel == OcptOnSetPanel.soundOnly ||
        modeBloc.state.panel == OcptOnSetPanel.soundOnlyKinds) {
      addToMode(const OcptOnSetPanelClosedEvent());
    }
  }

  /// Stop showing the duration of each take stopped that the stored take now carries, or that is
  /// gone: a reload that failed right after the write leaves it held until the next one.
  void _releaseCarriedDurations(Emitter<OcptOnSetSoundOnlyState> emitter) {
    final held = state.stoppedDurationMsByTakeId;
    final stillHeld = {
      for (final entry in held.entries)
        if (modeBloc.state.takeById(entry.key) case final take? when take.durationMs == null)
          entry.key: entry.value,
    };
    if (stillHeld.length != held.length) {
      emitter(state.copyWithStopped(stoppedDurationMsByTakeId: stillHeld));
    }
  }

  /// Start timing the take, from now.
  Future<void> _onTimerStarted(
    OcptOnSetSoundOnlyTimerStartedEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    final take = modeBloc.state.takeById(event.takeId);
    if (take == null ||
        take.durationMs != null ||
        state.stoppedDurationMsByTakeId.containsKey(event.takeId)) {
      return;
    }

    final timers = _projectsManager.takeTimers..start(event.takeId, _now());
    emitter(state.copyWithTimers(startedAtByTakeId: timers.snapshot));
  }

  /// Stop timing the take and write how long it ran.
  Future<void> _onTimerStopped(
    OcptOnSetSoundOnlyTimerStoppedEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final timers = _projectsManager.takeTimers;
    final startedAt = timers.stop(event.takeId);
    if (project == null || startedAt == null) {
      emitter(state.copyWithTimers(startedAtByTakeId: timers.snapshot));
      return;
    }

    // The measured time is shown from now on, until the reloaded take carries it.
    final elapsedMs = _now().difference(startedAt).inMilliseconds;
    emitter(
      state
          .copyWithTimers(startedAtByTakeId: timers.snapshot)
          .copyWithStopped(
            stoppedDurationMsByTakeId: {
              ...state.stoppedDurationMsByTakeId,
              event.takeId: elapsedMs,
            },
          ),
    );
    final written = await writeImmediately(
      () => _writeDuration(project.database, event.takeId, elapsedMs),
    );
    if (written.isError) {
      // A time that was never saved is not shown, and the take can be timed again.
      emitter(
        state.copyToWriteFailed().copyWithStopped(
          stoppedDurationMsByTakeId: {...state.stoppedDurationMsByTakeId}..remove(event.takeId),
        ),
      );
      return;
    }
    unawaited(_gesturePush());

    if (!await modeBloc.reload({OcptOnSetReloadScope.onSet})) {
      return;
    }

    emitter(
      state.copyWithStopped(
        stoppedDurationMsByTakeId: {...state.stoppedDurationMsByTakeId}..remove(event.takeId),
      ),
    );
  }

  /// Judge the take, or take its verdict back.
  Future<void> _onVerdictSelected(
    OcptOnSetSoundOnlyVerdictSelectedEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final take = modeBloc.state.takeById(event.takeId);
    if (project == null || take == null || !ocptSoundOnlyHasVerdict(take.soundOnlyKind)) {
      return;
    }

    final verdict = take.verdict == event.verdict ? OcptTakeVerdict.undecided : event.verdict;
    await _write(
      emitter,
      () => _onSetService.setTakeVerdict(
        database: project.database,
        takeId: take.id,
        verdict: verdict,
      ),
    );
  }

  /// Circle the take, or take its circle off.
  Future<void> _onCircledToggled(
    OcptOnSetSoundOnlyCircledToggledEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final take = modeBloc.state.takeById(event.takeId);
    if (project == null || take == null || !ocptSoundOnlyHasVerdict(take.soundOnlyKind)) {
      return;
    }

    await _write(
      emitter,
      () => _onSetService.setTakeCircled(
        database: project.database,
        takeId: take.id,
        isCircled: !take.isCircled,
      ),
    );
  }

  /// Delete the take, stop timing it and close its sheet.
  Future<void> _onDeleted(
    OcptOnSetSoundOnlyDeletedEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final timers = _projectsManager.takeTimers;
    if (timers.stop(event.takeId) != null) {
      emitter(state.copyWithTimers(startedAtByTakeId: timers.snapshot));
    }
    if (state.pendingLabels.containsKey(event.takeId)) {
      emitter(
        state.copyWithLabels(pendingLabels: Map.of(state.pendingLabels)..remove(event.takeId)),
      );
    }

    final isWritten = await _write(
      emitter,
      () => _onSetService.deleteTake(database: project.database, takeId: event.takeId),
    );
    if (isWritten && state.openedTakeId == event.takeId) {
      emitter(state.copyWithOpened(takeId: null));
      if (modeBloc.state.panel == OcptOnSetPanel.soundOnly) {
        addToMode(const OcptOnSetPanelClosedEvent());
      }
    }
  }

  /// Remember the label typed and start the debounce that writes it.
  Future<void> _onLabelChanged(
    OcptOnSetSoundOnlyLabelChangedEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    rememberEditBase(
      event.takeId,
      table: 'takes',
      rowId: event.takeId,
      column: 'label',
      stored: () => modeBloc.state.takeById(event.takeId)?.label,
    );
    emitter(
      state.copyWithLabels(
        pendingLabels: Map.of(state.pendingLabels)..[event.takeId] = event.label,
      ),
    );
    restartDebounce(_ocptLabelDebounce, const OcptOnSetSoundOnlyLabelFlushRequestedEvent());
  }

  /// Write the labels typed once the debounce fires.
  Future<void> _onLabelFlushRequested(
    OcptOnSetSoundOnlyLabelFlushRequestedEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    final status = await onFlushRequested(emitter);
    if (status == OcptPendingWritesStatus.failed) {
      emitter(state.copyToWriteFailed());
    }
  }

  /// Show the short sheet the event names, ticking the sequences the take has when it is the list.
  Future<void> _onAttachStepOpened(
    OcptOnSetSoundOnlyAttachStepOpenedEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    final take = _openedTake();
    emitter(
      state.copyWithStep(
        step: event.step,
        draftSceneIds: event.step == OcptOnSetAttachStep.scenes
            ? {...?take?.sceneIds}
            : state.draftSceneIds,
      ),
    );
  }

  /// Tick or untick a sequence of the list.
  Future<void> _onSceneToggled(
    OcptOnSetSoundOnlySceneToggledEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    final draft = {...state.draftSceneIds};
    if (!draft.remove(event.sceneId)) {
      draft.add(event.sceneId);
    }

    emitter(state.copyWithDraft(draftSceneIds: draft));
  }

  /// Attach the take to the sequences ticked.
  Future<void> _onScenesConfirmed(
    OcptOnSetSoundOnlyScenesConfirmedEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    final take = _openedTake();
    if (take == null) {
      return;
    }

    await _attach(emitter, take, _attachmentsOf(take, sceneIds: state.draftSceneIds.toList()));
  }

  /// Pick a shot: attach it at once when it has no take, offer its takes otherwise.
  Future<void> _onShotPicked(
    OcptOnSetSoundOnlyShotPickedEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    final take = _openedTake();
    if (take == null) {
      return;
    }

    if (modeBloc.state.takesOf(event.shotId).isEmpty) {
      await _attach(emitter, take, _attachmentsOf(take, shotId: event.shotId, clearRelated: true));
      return;
    }

    emitter(state.copyWithStep(step: OcptOnSetAttachStep.shotTakes, pickedShotId: event.shotId));
  }

  /// Attach the take to the shot picked and, when chosen, to one of its takes.
  Future<void> _onShotTakePicked(
    OcptOnSetSoundOnlyShotTakePickedEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    final take = _openedTake();
    final shotId = state.pickedShotId;
    if (take == null || shotId == null) {
      return;
    }

    await _attach(
      emitter,
      take,
      _attachmentsOf(
        take,
        shotId: shotId,
        relatedTakeId: event.relatedTakeId,
        clearRelated: event.relatedTakeId == null,
      ),
    );
  }

  /// Attach the take to the location.
  Future<void> _onLocationPicked(
    OcptOnSetSoundOnlyLocationPickedEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    final take = _openedTake();
    if (take == null) {
      return;
    }

    await _attach(emitter, take, _attachmentsOf(take, locationId: event.locationId));
  }

  /// Attach the take to the set.
  Future<void> _onSetPicked(
    OcptOnSetSoundOnlySetPickedEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    final take = _openedTake();
    if (take == null) {
      return;
    }

    await _attach(emitter, take, _attachmentsOf(take, setId: event.setId));
  }

  /// Take one attachment off the take.
  Future<void> _onAttachmentRemoved(
    OcptOnSetSoundOnlyAttachmentRemovedEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    final take = modeBloc.state.takeById(event.takeId);
    if (take == null) {
      return;
    }

    final attachments = switch (event.attachment) {
      OcptOnSetAttachmentKind.shot => OcptSoundOnlyAttachments(
        sceneIds: take.sceneIds,
        locationId: take.locationId,
        setId: take.setId,
      ),
      OcptOnSetAttachmentKind.scene => _attachmentsOf(
        take,
        sceneIds: [
          for (final id in take.sceneIds)
            if (id != event.sceneId) id,
        ],
      ),
      OcptOnSetAttachmentKind.location => OcptSoundOnlyAttachments(
        shotId: take.shotId,
        relatedTakeId: take.relatedTakeId,
        sceneIds: take.sceneIds,
        setId: take.setId,
      ),
      OcptOnSetAttachmentKind.set => OcptSoundOnlyAttachments(
        shotId: take.shotId,
        relatedTakeId: take.relatedTakeId,
        sceneIds: take.sceneIds,
        locationId: take.locationId,
      ),
    };
    await _attach(emitter, take, attachments, keepStep: true);
  }

  /// Dismiss the write error.
  Future<void> _onWriteErrorDismissed(
    OcptOnSetSoundOnlyWriteErrorDismissedEvent event,
    Emitter<OcptOnSetSoundOnlyState> emitter,
  ) async {
    emitter(state.copyWithWriteErrorDismissed());
  }

  /// Write the attachments of [take], read the data again and come back to the body of the sheet.
  Future<void> _attach(
    Emitter<OcptOnSetSoundOnlyState> emitter,
    OcptTake take,
    OcptSoundOnlyAttachments attachments, {
    bool keepStep = false,
  }) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final isWritten = await _write(
      emitter,
      () => _soundOnlyService.setAttachments(
        database: project.database,
        takeId: take.id,
        attachments: attachments,
      ),
    );
    if (isWritten && !keepStep) {
      emitter(state.copyWithStep(step: OcptOnSetAttachStep.none));
    }
  }

  /// Run [write] as an immediate write, push it, read the takes again and answer whether it all
  /// went well; a failed write makes the view tell it.
  Future<bool> _write(
    Emitter<OcptOnSetSoundOnlyState> emitter,
    Future<OcptDatabaseOutcome> Function() write,
  ) async {
    final written = await writeImmediately(write);
    if (written.isError) {
      emitter(state.copyToWriteFailed());
      return false;
    }
    unawaited(_gesturePush());

    return modeBloc.reload({OcptOnSetReloadScope.onSet});
  }

  /// Write the duration of the take [takeId], answering what the write came to.
  @useResult
  Future<OcptDatabaseOutcome> _writeDuration(
    OcptProjectDatabase database,
    String takeId,
    int durationMs,
  ) => _onSetService.setTakeDuration(database: database, takeId: takeId, durationMs: durationMs);

  /// Write each label of [edits] through [_writeLabel], stopping at the first failure and answering
  /// it.
  @useResult
  Future<OcptDatabaseOutcome> _writeLabels(
    OcptProjectDatabase database,
    Map<String, String> edits,
  ) =>
      writeEachEdit<String, String>(edits, (takeId, label) => _writeLabel(database, takeId, label));

  /// Write the label of the take [takeId] through `OcptOnSetSoundOnlyService.setLabel`.
  @useResult
  Future<OcptDatabaseOutcome> _writeLabel(
    OcptProjectDatabase database,
    String takeId,
    String label,
  ) => _soundOnlyService.setLabel(database: database, takeId: takeId, label: label);

  /// Get the take whose sheet is open, or null.
  OcptTake? _openedTake() {
    final takeId = state.openedTakeId;

    return takeId == null ? null : modeBloc.state.takeById(takeId);
  }

  /// Get what [take] is attached to, with the given parts changed.
  OcptSoundOnlyAttachments _attachmentsOf(
    OcptTake take, {
    String? shotId,
    String? relatedTakeId,
    bool clearRelated = false,
    List<String>? sceneIds,
    String? locationId,
    String? setId,
  }) => OcptSoundOnlyAttachments(
    shotId: shotId ?? take.shotId,
    relatedTakeId: clearRelated ? null : (relatedTakeId ?? take.relatedTakeId),
    sceneIds: sceneIds ?? take.sceneIds,
    locationId: locationId ?? take.locationId,
    setId: setId ?? take.setId,
  );

  /// Get what a take of nature [kind] made now is proposed to be attached to.
  OcptSoundOnlyAttachments _proposedAttachments(OcptSoundOnlyKind kind, String dayId) {
    final modeState = modeBloc.state;
    final shot = modeState.liveShot;
    final plan = modeState.plan;
    final slot = shot == null || plan == null ? null : ocptOnSetSlotOfShot(plan, dayId, shot.id);
    final takes = shot == null ? const <OcptTake>[] : modeState.takesOf(shot.id);
    final last = takes.isEmpty ? null : takes.last;
    final recorderIds = {
      for (final device in modeState.media.devices)
        if (device.kind == OcptRecordingDeviceKind.soundRecorder) device.id,
    };

    return ocptProposeSoundOnlyAttachments(
      kind: kind,
      currentShotId: shot?.id,
      currentSceneId: shot?.sceneId,
      lastTake: last == null
          ? null
          : (
              id: last.id,
              shotId: last.shotId!,
              isFlawedForSound: ocptIsFlawedForSound([
                for (final line in modeState.media.linesOf(last.id))
                  if (recorderIds.contains(line.deviceId)) line.verdict,
              ]),
            ),
      slotSetId: slot?.setId,
      slotLocationId: slot?.locationId,
    );
  }

  /// Show [panel] on the mode, unless it is the one already shown.
  void _showPanel(OcptOnSetPanel panel) {
    if (modeBloc.state.panel != panel) {
      addToMode(OcptOnSetPanelToggledEvent(panel: panel));
    }
  }
}
