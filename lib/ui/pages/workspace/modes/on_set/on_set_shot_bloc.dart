// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart' show useResult;
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_list_service.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_gesture_push.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

/// The bloc of the shot view of the on-set mode: the banner and the body of the shot being shot.
///
/// It writes what a tap on the shot does: designating the shot being shot on the day the mode
/// follows, then validating it, taking the validation back and saying it is to be redone. A status
/// is the shot list's own column, written through `OcptShotListService.updateShot`, so the shot
/// list and the schedule show it without being told; none of these gestures asks a confirmation,
/// since each is undone by the next. Each one that wrote pushes at once to the other devices
/// ([OcptOnSetGesturePush]) instead of waiting for the sync session's debounce. The view holds no
/// typed edit, so it has nothing to flush.
class OcptOnSetShotBloc extends AbsOcptViewBloc<OcptOnSetShotState, OcptOnSetState, OcptOnSetBloc> {
  /// The manager used to access the project currently open.
  final OcptProjectsManager _projectsManager;

  /// The service writing a shot's status.
  final OcptShotListService _shotListService;

  /// The service writing the shot being shot.
  final OcptOnSetService _onSetService;

  /// The push of a gesture to the other devices once it is written.
  final OcptOnSetGesturePush _gesturePush;

  /// {@template open_cine_prod_tools.viewBlocConstructor}
  /// Class constructor, taking the mode bloc this view belongs to; each other collaborator
  /// defaulting to the one the global manager registered.
  /// {@endtemplate}
  OcptOnSetShotBloc({
    required super.modeBloc,
    OcptProjectsManager? projectsManager,
    OcptShotListService? shotListService,
    OcptOnSetService? onSetService,
    OcptSyncManager? syncManager,
  }) : _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _shotListService =
           shotListService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).shotListService,
       _onSetService =
           onSetService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetService,
       _gesturePush = OcptOnSetGesturePush(syncManager: syncManager),
       super(const OcptOnSetShotState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptOnSetShotDesignatedEvent>(_onDesignated);
    on<OcptOnSetShotValidatedEvent>(
      (event, emitter) => _writeStatus(event.shotId, OcptShotStatus.shot, emitter),
    );
    on<OcptOnSetShotValidationUndoneEvent>(
      (event, emitter) => _writeStatus(event.shotId, OcptShotStatus.toShoot, emitter),
    );
    on<OcptOnSetShotRedoRequestedEvent>(
      (event, emitter) => _writeStatus(event.shotId, OcptShotStatus.retake, emitter),
    );
    on<OcptOnSetShotWriteErrorDismissedEvent>(_onWriteErrorDismissed);
  }

  /// Make the shot the event names the one being shot on the day the mode follows, then show it.
  ///
  /// Does nothing without a day: a shot is never current on no day.
  Future<void> _onDesignated(
    OcptOnSetShotDesignatedEvent event,
    Emitter<OcptOnSetShotState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final dayId = modeBloc.state.selectedDayId;
    if (project == null || dayId == null) {
      return;
    }

    final written = await writeImmediately(
      () => _writeActiveShot(project.database, dayId, event.shotId),
    );
    if (written.isError) {
      emitter(state.copyToWriteFailed());
      return;
    }
    unawaited(_gesturePush());
    if (!await modeBloc.reload({OcptOnSetReloadScope.onSet})) {
      return;
    }

    await addToModeAndWait(const OcptOnSetLiveRestoredEvent());
  }

  /// Write [status] onto the shot [shotId] and read the shot lists again.
  Future<void> _writeStatus(
    String shotId,
    OcptShotStatus status,
    Emitter<OcptOnSetShotState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final updated = await writeImmediately(
      () => _writeShotStatus(project.database, shotId, status),
    );
    if (updated.isError) {
      emitter(state.copyToWriteFailed());
      return;
    }
    unawaited(_gesturePush());

    final _ = await modeBloc.reload({OcptOnSetReloadScope.plan});
  }

  /// Write [shotId] as the shot being shot on [dayId].
  @useResult
  Future<OcptDatabaseOutcome> _writeActiveShot(
    OcptProjectDatabase database,
    String dayId,
    String shotId,
  ) => _onSetService.setActiveShot(database: database, dayId: dayId, shotId: shotId);

  /// Write [status] onto the shot [shotId].
  @useResult
  Future<OcptDatabaseOutcome> _writeShotStatus(
    OcptProjectDatabase database,
    String shotId,
    OcptShotStatus status,
  ) => _shotListService.updateShot(database: database, shotId: shotId, status: Value(status));

  /// Dismiss the write error.
  Future<void> _onWriteErrorDismissed(
    OcptOnSetShotWriteErrorDismissedEvent event,
    Emitter<OcptOnSetShotState> emitter,
  ) async {
    emitter(state.copyWithWriteErrorDismissed());
  }
}
