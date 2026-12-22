// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:math';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart' show useResult;
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_number.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_view_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_gesture_push.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_takes_state.dart';

/// How long after a take was stopped a start on that same take is taken for a second tap on the
/// stop, whose spot the start then occupies, and ignored.
const _ocptOnSetStopGuard = Duration(milliseconds: 600);

/// The bloc of the takes view of the on-set mode: the take being looked at, its timer, its verdict.
///
/// It writes what a tap on a take does — creating the next one, judging it, circling it, writing
/// how long it ran, deleting it — through `OcptOnSetService`, then asks the mode bloc to read the
/// takes again. The number the next take was told to carry ("skip to a number") is a state of this
/// view alone, used up by the next take. The instant a take started being timed lives in the
/// projects manager's `OcptTakeTimers`, so that it outlives this bloc: the mode may be left and
/// come back while the take is still being timed. Each gesture that wrote pushes at once to the
/// other devices ([OcptOnSetGesturePush]) instead of waiting for the sync session's debounce. The
/// view holds no typed edit, so it has nothing to flush.
class OcptOnSetTakesBloc
    extends AbsOcptViewBloc<OcptOnSetTakesState, OcptOnSetState, OcptOnSetBloc> {
  /// The manager used to access the project currently open and the takes being timed.
  final OcptProjectsManager _projectsManager;

  /// The service writing the takes.
  final OcptOnSetService _onSetService;

  /// The push of a gesture to the other devices once it is written.
  final OcptOnSetGesturePush _gesturePush;

  /// The clock the timers and the durations are read from.
  final DateTime Function() _now;

  /// Class constructor, taking the mode bloc this view belongs to; each other collaborator
  /// defaulting to the one the global manager registered. [now] is the clock, which a test
  /// replaces; [syncManager] is the one the gestures push through.
  OcptOnSetTakesBloc({
    required super.modeBloc,
    OcptProjectsManager? projectsManager,
    OcptOnSetService? onSetService,
    DateTime Function()? now,
    OcptSyncManager? syncManager,
  }) : _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _onSetService =
           onSetService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetService,
       _gesturePush = OcptOnSetGesturePush(syncManager: syncManager),
       _now = now ?? DateTime.now,
       super(
         OcptOnSetTakesState.init(
           startedAtByTakeId:
               (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).takeTimers.snapshot,
         ),
       );

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptOnSetTakeAddedEvent>(_onAdded);
    on<OcptOnSetTakeReviewedEvent>(_onReviewed);
    on<OcptOnSetTakeTimerStartedEvent>(_onTimerStarted);
    on<OcptOnSetTakeTimerStoppedEvent>(_onTimerStopped);
    on<OcptOnSetTakeVerdictSelectedEvent>(_onVerdictSelected);
    on<OcptOnSetTakeCircledToggledEvent>(_onCircledToggled);
    on<OcptOnSetTakeDeletedEvent>(_onDeleted);
    on<OcptOnSetTakeSkipRequestedEvent>(_onSkipRequested);
    on<OcptOnSetTakesWriteErrorDismissedEvent>(_onWriteErrorDismissed);
  }

  /// Drop what the mode's fresh data no longer holds.
  ///
  /// A move of the selection forgets the take looked at and the number asked for: they belonged to
  /// the shot shown before. A reload forgets the take looked at when it is gone.
  @override
  Future<void> onModeStateChanged(
    OcptViewModeStateChangedEvent<OcptOnSetState> event,
    Emitter<OcptOnSetTakesState> emitter,
  ) async {
    if (event.hasSelectionMoved) {
      emitter(state.copyWithSelectionCleared());
      _tellAskedNumber(null);
      return;
    }

    final skipTo = state.skipToNumber;
    final askedFor = modeBloc.state.askedTakeShotId;
    final isForAnotherShot = askedFor != null && askedFor != modeBloc.state.liveShot?.id;
    if (event.hasReloaded &&
        skipTo != null &&
        (isForAnotherShot || skipTo <= _highestTakeNumberOfLiveShot())) {
      // The number asked for was reached, by a gesture of this device or of another, or the shot
      // it was asked for is no longer the one being shot.
      emitter(state.copyWithSkipCleared());
      _tellAskedNumber(null);
    }

    final reviewed = state.reviewedTakeNumber;
    if (event.hasReloaded &&
        reviewed != null &&
        !_takesOfShownShot().any((take) => take.takeNumber == reviewed)) {
      emitter(state.copyWithReviewed(takeNumber: null));
    }

    if (event.hasReloaded) {
      _releaseCarriedDurations(emitter);
    }
  }

  /// Stop showing the duration of each take stopped that the stored take now carries, or that is
  /// gone: a reload that failed right after the write leaves it held until the next one.
  void _releaseCarriedDurations(Emitter<OcptOnSetTakesState> emitter) {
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

  /// Create the next take of the shot being shot, with the number asked for if any.
  Future<void> _onAdded(OcptOnSetTakeAddedEvent event, Emitter<OcptOnSetTakesState> emitter) async {
    final _ = await _addTake(emitter);
  }

  /// Create the next take of the shot being shot, with the number asked for if any, and answer it,
  /// or null when none was created.
  Future<OcptTake?> _addTake(Emitter<OcptOnSetTakesState> emitter) async {
    final project = _projectsManager.currentProject;
    final shot = modeBloc.state.liveShot;
    final dayId = modeBloc.state.selectedDayId;
    if (project == null || shot == null || dayId == null) {
      return null;
    }

    final skipTo = state.skipToNumber;
    // The first take of the shot is shown ready already: the gesture makes sure it exists, which
    // leaves alone a take another device made meanwhile, where creating one would rewrite it.
    final pending = modeBloc.state.pendingTake;
    final written = await writeImmediately(
      () => pending != null && pending.take.shotId == shot.id
          ? _writeOnTake(project.database, pending.take.id, _writeNothing)
          : _writeNewTake(project.database, shot.id, shot.code, dayId, skipTo),
    );
    if (written.isError) {
      emitter(state.copyToWriteFailed());
      return null;
    }
    unawaited(_gesturePush());
    if (!await modeBloc.reload({OcptOnSetReloadScope.onSet})) {
      return null;
    }

    emitter(state.copyWithTakeAdded());
    _tellAskedNumber(null);
    final takes = modeBloc.state.takesOf(shot.id);

    return takes.isEmpty ? null : takes.last;
  }

  /// Look at the take the event names.
  Future<void> _onReviewed(
    OcptOnSetTakeReviewedEvent event,
    Emitter<OcptOnSetTakesState> emitter,
  ) async {
    emitter(state.copyWithReviewed(takeNumber: event.takeNumber));
  }

  /// Start timing the take the event names, from now.
  ///
  /// A take that was timed already keeps its duration: starting again is shooting again, so the
  /// next take of the shot being shot is created and timed instead. A take of another shot, looked
  /// at while consulting, is left as it is.
  Future<void> _onTimerStarted(
    OcptOnSetTakeTimerStartedEvent event,
    Emitter<OcptOnSetTakesState> emitter,
  ) async {
    var takeId = event.takeId;
    final take = _takeById(takeId);
    if (_isJustStopped(takeId, take)) {
      // The take was just stopped: a second tap on Stop reaches here as a Start, which must
      // neither time it again nor shoot a next take.
      return;
    }

    if (take == null && modeBloc.state.takeById(takeId) == null) {
      // The shot being shot changed under the gesture, and its first take was never saved.
      emitter(state.copyToWriteFailed());
      return;
    }

    if (take?.durationMs != null) {
      if (take!.shotId != modeBloc.state.liveShot?.id) {
        return;
      }

      final added = await _addTake(emitter);
      if (added == null) {
        return;
      }

      takeId = added.id;
    }

    final project = _projectsManager.currentProject;
    if (project != null && modeBloc.state.pendingTakeFor(takeId) != null) {
      // Starting the first take of the shot creates it: the timer runs on a take that exists.
      final written = await writeImmediately(
        () => _writeOnTake(project.database, takeId, _writeNothing),
      );
      if (written.isError) {
        emitter(state.copyToWriteFailed());
        return;
      }
      unawaited(_gesturePush());
      if (!await modeBloc.reload({OcptOnSetReloadScope.onSet})) {
        return;
      }

      emitter(state.copyWithTakeAdded());
      _tellAskedNumber(null);

      // Another device may have made this take, shot it and saved its duration meanwhile: the
      // take read back is what decides, and a take already timed is never timed again.
      if (_takeById(takeId)?.durationMs != null) {
        final added = await _addTake(emitter);
        if (added == null) {
          return;
        }

        takeId = added.id;
      }
    }

    final timers = _projectsManager.takeTimers..start(takeId, _now());
    emitter(state.copyWithTimers(startedAtByTakeId: timers.snapshot));
  }

  /// Tell whether the take [takeId] was stopped a moment ago: its duration is still being saved, or
  /// it was stopped less than [_ocptOnSetStopGuard] ago, the time a second tap on the same spot
  /// takes. A clock that moved back is no window.
  bool _isJustStopped(String takeId, OcptTake? take) {
    if (take?.durationMs == null && state.stoppedDurationMsByTakeId.containsKey(takeId)) {
      return true;
    }

    final stoppedAt = state.stoppedAtByTakeId[takeId];
    if (stoppedAt == null) {
      return false;
    }

    final sinceStop = _now().difference(stoppedAt);

    return !sinceStop.isNegative && sinceStop < _ocptOnSetStopGuard;
  }

  /// Stop timing the take the event names and write how long it ran.
  Future<void> _onTimerStopped(
    OcptOnSetTakeTimerStoppedEvent event,
    Emitter<OcptOnSetTakesState> emitter,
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
            stoppedAtByTakeId: {event.takeId: _now()},
          ),
    );
    final written = await writeImmediately(
      () => _writeDuration(project.database, event.takeId, elapsedMs),
    );
    if (written.isError) {
      emitter(
        state.copyToWriteFailed().copyWithStopped(
          stoppedDurationMsByTakeId: {...state.stoppedDurationMsByTakeId}..remove(event.takeId),
          stoppedAtByTakeId: const {},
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

  /// Judge the take the event names, or take its verdict back when it carries the one pressed.
  Future<void> _onVerdictSelected(
    OcptOnSetTakeVerdictSelectedEvent event,
    Emitter<OcptOnSetTakesState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final take = _takeById(event.takeId);
    if (project == null || take == null) {
      return;
    }

    final verdict = take.verdict == event.verdict ? OcptTakeVerdict.undecided : event.verdict;
    final written = await writeImmediately(
      () => _writeOnTake(
        project.database,
        take.id,
        () => _writeVerdict(project.database, take.id, verdict),
      ),
    );
    if (written.isError) {
      emitter(state.copyToWriteFailed());
      return;
    }
    unawaited(_gesturePush());

    final _ = await modeBloc.reload({OcptOnSetReloadScope.onSet});
  }

  /// Circle the take the event names, or take its circle off.
  Future<void> _onCircledToggled(
    OcptOnSetTakeCircledToggledEvent event,
    Emitter<OcptOnSetTakesState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final take = _takeById(event.takeId);
    if (project == null || take == null) {
      return;
    }

    final written = await writeImmediately(
      () => _writeOnTake(
        project.database,
        take.id,
        () => _writeCircled(project.database, take.id, !take.isCircled),
      ),
    );
    if (written.isError) {
      emitter(state.copyToWriteFailed());
      return;
    }
    unawaited(_gesturePush());

    final _ = await modeBloc.reload({OcptOnSetReloadScope.onSet});
  }

  /// Delete the take the event names, and stop timing it.
  Future<void> _onDeleted(
    OcptOnSetTakeDeletedEvent event,
    Emitter<OcptOnSetTakesState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final timers = _projectsManager.takeTimers;
    final wasTimed = timers.stop(event.takeId) != null;
    if (wasTimed) {
      emitter(state.copyWithTimers(startedAtByTakeId: timers.snapshot));
    }

    final written = await writeImmediately(() => _writeDeletion(project.database, event.takeId));
    if (written.isError) {
      emitter(state.copyToWriteFailed());
      return;
    }
    unawaited(_gesturePush());
    if (!await modeBloc.reload({OcptOnSetReloadScope.onSet})) {
      return;
    }

    emitter(state.copyWithReviewed(takeNumber: null));
  }

  /// Ask for the next take to carry the number the event names, when it is above the one that
  /// would come: the number only goes up.
  Future<void> _onSkipRequested(
    OcptOnSetTakeSkipRequestedEvent event,
    Emitter<OcptOnSetTakesState> emitter,
  ) async {
    if (event.takeNumber < _nextTakeNumber(modeBloc.state)) {
      return;
    }

    emitter(state.copyWithSkipTo(takeNumber: event.takeNumber));
    _tellAskedNumber(event.takeNumber);
  }

  /// Dismiss the write error.
  Future<void> _onWriteErrorDismissed(
    OcptOnSetTakesWriteErrorDismissedEvent event,
    Emitter<OcptOnSetTakesState> emitter,
  ) async {
    emitter(state.copyWithWriteErrorDismissed());
  }

  /// Tell the mode which number the next take was asked to start at, which its pending take
  /// carries.
  void _tellAskedNumber(int? takeNumber) =>
      addToMode(OcptOnSetAskedTakeNumberChangedEvent(takeNumber: takeNumber));

  /// Write nothing, answering that it went well: the gesture of a take that only has to exist.
  @useResult
  Future<OcptDatabaseOutcome> _writeNothing() async =>
      const OcptDatabaseOutcome(status: OcptDatabaseStatus.ok);

  /// Run [write], a write about the take [takeId], creating the take first in the same transaction
  /// when it is the pending one, answering what the write came to.
  @useResult
  Future<OcptDatabaseOutcome> _writeOnTake(
    OcptProjectDatabase database,
    String takeId,
    Future<OcptDatabaseOutcome> Function() write,
  ) async {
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
  }

  /// Write a new take of [shotId] made on [dayId], answering what the write came to.
  @useResult
  Future<OcptDatabaseOutcome> _writeNewTake(
    OcptProjectDatabase database,
    String shotId,
    String shotCode,
    String dayId,
    int? skipTo,
  ) async {
    final created = await _onSetService.createTake(
      database: database,
      shotId: shotId,
      shootingDayId: dayId,
      skipTo: skipTo,
      slateCode: shotCode,
    );

    return OcptDatabaseOutcome(status: created.status, extraInfo: created.extraInfo);
  }

  /// Write the duration of the take [takeId], answering what the write came to.
  @useResult
  Future<OcptDatabaseOutcome> _writeDuration(
    OcptProjectDatabase database,
    String takeId,
    int durationMs,
  ) => _onSetService.setTakeDuration(database: database, takeId: takeId, durationMs: durationMs);

  /// Write the verdict of the take [takeId], answering what the write came to.
  @useResult
  Future<OcptDatabaseOutcome> _writeVerdict(
    OcptProjectDatabase database,
    String takeId,
    OcptTakeVerdict verdict,
  ) => _onSetService.setTakeVerdict(database: database, takeId: takeId, verdict: verdict);

  /// Write whether the take [takeId] is circled, answering what the write came to.
  @useResult
  Future<OcptDatabaseOutcome> _writeCircled(
    OcptProjectDatabase database,
    String takeId,
    bool isCircled,
  ) => _onSetService.setTakeCircled(database: database, takeId: takeId, isCircled: isCircled);

  /// Delete the take [takeId], answering what the write came to.
  @useResult
  Future<OcptDatabaseOutcome> _writeDeletion(OcptProjectDatabase database, String takeId) =>
      _onSetService.deleteTake(database: database, takeId: takeId);

  /// Get the number the next take of the shot being shot carries without any number asked for:
  /// the highest live number plus one.
  int _nextTakeNumber(OcptOnSetState modeState) {
    final shotId = modeState.liveShot?.id;

    return ocptNextTakeNumber(
      liveNumbers: [
        if (shotId != null)
          for (final take in modeState.takesOf(shotId)) take.takeNumber,
      ],
    );
  }

  /// Get the highest number among the live takes of the shot being shot, 0 when it has none.
  int _highestTakeNumberOfLiveShot() {
    final shotId = modeBloc.state.liveShot?.id;

    return shotId == null
        ? 0
        : modeBloc.state.takesOf(shotId).fold(0, (high, take) => max(high, take.takeNumber));
  }

  /// Get the live takes of the shot the mode shows, in number order.
  List<OcptTake> _takesOfShownShot() {
    final shotId = modeBloc.state.shownShot?.id;

    return shotId == null ? const [] : modeBloc.state.takesOf(shotId);
  }

  /// Get the live take [takeId], or null when it is gone.
  OcptTake? _takeById(String takeId) {
    for (final takes in modeBloc.state.takesByShotId.values) {
      for (final take in takes) {
        if (take.id == takeId) {
          return take;
        }
      }
    }

    // The take the first gesture creates is the one it is made on until then.
    return modeBloc.state.pendingTakeFor(takeId)?.take;
  }
}
