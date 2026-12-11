// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:drift/drift.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_list_service.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_pending_edits.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_pending_writes_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_editable_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_view_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_gesture_push.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_sheet_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_sheet_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

/// How long the typing pauses before the text typed in a field of the sheet is written.
const _ocptShotSheetDebounce = Duration(milliseconds: 600);

/// The bloc of the shot sheet view of the on-set mode: the shot list's own fields of a shot,
/// edited from the set.
///
/// Every write goes through `OcptShotListService`, the one the shot list writes through, then asks
/// the mode bloc to read the plan again. A text field is written once the typing pauses, and the
/// text waits in [OcptOnSetShotSheetState.pendingFields] meanwhile, which the flusher writes when
/// the sheet closes or the mode is left. A switch, a character or a button is a gesture: written at
/// once and pushed to the other devices.
class OcptOnSetShotSheetBloc
    extends AbsOcptViewBloc<OcptOnSetShotSheetState, OcptOnSetState, OcptOnSetBloc> {
  /// The manager used to access the project currently open.
  final OcptProjectsManager _projectsManager;

  /// The service writing the shot.
  final OcptShotListService _shotListService;

  /// The push of a gesture to the other devices once it is written.
  final OcptOnSetGesturePush _gesturePush;

  /// Class constructor, taking the mode bloc this view belongs to; each other collaborator
  /// defaulting to the one the global manager registered.
  OcptOnSetShotSheetBloc({
    required super.modeBloc,
    OcptProjectsManager? projectsManager,
    OcptShotListService? shotListService,
    OcptSyncManager? syncManager,
  }) : _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _shotListService =
           shotListService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).shotListService,
       _gesturePush = OcptOnSetGesturePush(syncManager: syncManager),
       super(const OcptOnSetShotSheetState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptOnSetShotSheetOpenedEvent>(_onOpened);
    on<OcptOnSetShotSheetClosedEvent>(_onClosed);
    on<OcptOnSetShotSheetFieldChangedEvent>(_onFieldChanged);
    on<OcptOnSetShotSheetFlushRequestedEvent>(_onFlushRequested);
    on<OcptOnSetShotSheetMosToggledEvent>(_onMosToggled);
    on<OcptOnSetShotSheetCharacterToggledEvent>(_onCharacterToggled);
    on<OcptOnSetShotSheetKindChangedEvent>(_onKindChanged);
    on<OcptOnSetShotSheetCompletedEvent>(_onCompleted);
    on<OcptOnSetShotSheetWriteErrorDismissedEvent>(_onWriteErrorDismissed);
  }

  /// Forget the sheet when the shot it was about is gone, and open the one awaited once its shot is
  /// the current one.
  @override
  Future<void> onModeStateChanged(
    OcptViewModeStateChangedEvent<OcptOnSetState> event,
    Emitter<OcptOnSetShotSheetState> emitter,
  ) async {
    final awaitedId = state.awaitedLiveShotId;
    if (awaitedId != null && event.hasSelectionMoved) {
      if (modeBloc.state.liveShot?.id == awaitedId && !modeBloc.state.isConsulting) {
        _open(emitter, awaitedId);
      } else {
        emitter(state.copyWithAwaitedLive(shotId: null));
      }
      return;
    }

    final shotId = state.openedShotId;
    if (shotId == null || !event.hasReloaded) {
      return;
    }

    if (modeBloc.state.plan?.shotsById.containsKey(shotId) != true) {
      emitter(state.copyWithClosed());
      if (modeBloc.state.panel == OcptOnSetPanel.shotSheet) {
        addToMode(const OcptOnSetPanelClosedEvent());
      }
    }
  }

  /// Write the text typed and not yet written, and forget what was written.
  @override
  Future<OcptPendingWritesStatus> onFlushRequested(Emitter<OcptOnSetShotSheetState> emitter) async {
    cancelDebounce();
    final pending = state.pendingFields;
    if (pending.isEmpty) {
      return OcptPendingWritesStatus.nothingToWrite;
    }

    final project = _projectsManager.currentProject;
    if (project == null) {
      emitter(state.copyWithPending(pendingFields: const {}));
      return OcptPendingWritesStatus.ok;
    }

    final written = await _writeFields(project.database, pending);
    if (written.isError) {
      return OcptPendingWritesStatus.failed;
    }

    if (!await modeBloc.reload({OcptOnSetReloadScope.plan})) {
      return OcptPendingWritesStatus.failed;
    }

    emitter(
      state.copyWithPending(
        pendingFields: ocptPendingEditsAfterWrite(current: state.pendingFields, written: pending),
      ),
    );

    return OcptPendingWritesStatus.ok;
  }

  /// Write the text typed without emitting: the widget leaving the tree and the bloc closing both
  /// run this.
  @override
  Future<void> flushPendingWritesWithoutState() async {
    cancelDebounce();
    final edits = state.pendingFields;
    final project = _projectsManager.currentProject;
    if (edits.isEmpty || project == null) {
      return;
    }

    final _ = await flushEditsWithoutState(
      edits,
      (unwritten) => _writeFields(project.database, unwritten),
    );
  }

  /// Open the sheet of the shot, at once or once it is the current shot.
  Future<void> _onOpened(
    OcptOnSetShotSheetOpenedEvent event,
    Emitter<OcptOnSetShotSheetState> emitter,
  ) async {
    if (event.isOnceLive && modeBloc.state.liveShot?.id != event.shotId) {
      emitter(state.copyWithAwaitedLive(shotId: event.shotId));
      return;
    }

    _open(emitter, event.shotId);
  }

  /// Open the sheet of the shot [shotId].
  void _open(Emitter<OcptOnSetShotSheetState> emitter, String shotId) {
    emitter(state.copyWithOpened(shotId: shotId));
    if (modeBloc.state.panel != OcptOnSetPanel.shotSheet) {
      addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.shotSheet));
    }
  }

  /// Write what was typed, then close the sheet.
  Future<void> _onClosed(
    OcptOnSetShotSheetClosedEvent event,
    Emitter<OcptOnSetShotSheetState> emitter,
  ) async {
    final _ = await flushPendingWrites();
    emitter(state.copyWithClosed());
    if (modeBloc.state.panel == OcptOnSetPanel.shotSheet) {
      addToMode(const OcptOnSetPanelClosedEvent());
    }
  }

  /// Keep the text typed and write it once the typing pauses.
  Future<void> _onFieldChanged(
    OcptOnSetShotSheetFieldChangedEvent event,
    Emitter<OcptOnSetShotSheetState> emitter,
  ) async {
    if (modeBloc.state.isReadOnly) {
      return;
    }

    final key = (event.shotId, event.field);
    rememberEditBase(
      key,
      table: 'shots',
      rowId: event.shotId,
      column: event.field.name,
      stored: () => _storedValue(event.shotId, event.field),
    );
    emitter(state.copyWithPending(pendingFields: Map.of(state.pendingFields)..[key] = event.value));
    restartDebounce(_ocptShotSheetDebounce, const OcptOnSetShotSheetFlushRequestedEvent());
  }

  /// Write the text typed once the debounce fires.
  Future<void> _onFlushRequested(
    OcptOnSetShotSheetFlushRequestedEvent event,
    Emitter<OcptOnSetShotSheetState> emitter,
  ) async {
    final status = await onFlushRequested(emitter);
    if (status == OcptPendingWritesStatus.failed) {
      emitter(state.copyToWriteFailed());
    }
  }

  /// Switch the shot to without sound, or back.
  Future<void> _onMosToggled(
    OcptOnSetShotSheetMosToggledEvent event,
    Emitter<OcptOnSetShotSheetState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final shot = modeBloc.state.plan?.shotsById[event.shotId];
    if (project == null || shot == null) {
      return;
    }

    await _write(
      emitter,
      () => _shotListService.updateShot(
        database: project.database,
        shotId: shot.id,
        isMos: Value(!shot.isMos),
      ),
    );
  }

  /// Give the character to the shot, or take it off.
  Future<void> _onCharacterToggled(
    OcptOnSetShotSheetCharacterToggledEvent event,
    Emitter<OcptOnSetShotSheetState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final shot = modeBloc.state.plan?.shotsById[event.shotId];
    if (project == null || shot == null) {
      return;
    }

    final isGiven = shot.characterRoleIds.contains(event.roleId);
    if (isGiven) {
      await _write(emitter, () => _detach(project.database, shot.id, event.roleId));
    } else {
      await _write(emitter, () => _attach(project.database, shot.id, event.roleId));
    }
  }

  /// Change the nature of the planned sound-only shot.
  Future<void> _onKindChanged(
    OcptOnSetShotSheetKindChangedEvent event,
    Emitter<OcptOnSetShotSheetState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final shot = modeBloc.state.plan?.shotsById[event.shotId];
    if (project == null || shot == null || !shot.isSoundOnly) {
      return;
    }

    await _write(
      emitter,
      () => _shotListService.updateShot(
        database: project.database,
        shotId: shot.id,
        soundOnlyKind: Value(event.kind),
      ),
    );
  }

  /// Clear the flag a shot added on set carries.
  Future<void> _onCompleted(
    OcptOnSetShotSheetCompletedEvent event,
    Emitter<OcptOnSetShotSheetState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final shot = modeBloc.state.plan?.shotsById[event.shotId];
    if (project == null || shot == null || !shot.needsCheck) {
      return;
    }

    await _write(
      emitter,
      () => _shotListService.updateShot(
        database: project.database,
        shotId: shot.id,
        needsCheck: const Value(false),
        checkReason: const Value(null),
      ),
    );
  }

  /// Dismiss the write error.
  Future<void> _onWriteErrorDismissed(
    OcptOnSetShotSheetWriteErrorDismissedEvent event,
    Emitter<OcptOnSetShotSheetState> emitter,
  ) async {
    emitter(state.copyWithWriteErrorDismissed());
  }

  /// Run [write] as an immediate write, push it, read the plan again, and tell when it failed.
  Future<void> _write(
    Emitter<OcptOnSetShotSheetState> emitter,
    Future<OcptDatabaseOutcome> Function() write,
  ) async {
    if (modeBloc.state.isReadOnly) {
      return;
    }

    final written = await writeImmediately(write);
    if (written.isError) {
      emitter(state.copyToWriteFailed());
      return;
    }
    unawaited(_gesturePush());
    final _ = await modeBloc.reload({OcptOnSetReloadScope.plan});
  }

  /// Write each text of [edits] through `OcptShotListService.updateTextField`, stopping at the
  /// first failure and answering it.
  @useResult
  Future<OcptDatabaseOutcome> _writeFields(
    OcptProjectDatabase database,
    Map<OcptOnSetShotSheetFieldKey, String> edits,
  ) => writeEachEdit<OcptOnSetShotSheetFieldKey, String>(
    edits,
    (key, value) => _writeField(database, key, value),
  );

  /// Write one text of the sheet through `OcptShotListService.updateTextField`.
  @useResult
  Future<OcptDatabaseOutcome> _writeField(
    OcptProjectDatabase database,
    OcptOnSetShotSheetFieldKey key,
    String value,
  ) => _shotListService.updateTextField(
    database: database,
    shotId: key.$1,
    field: key.$2,
    rawValue: value,
  );

  /// Give the role [roleId] to the shot [shotId] through `OcptShotListService.attachCharacter`.
  @useResult
  Future<OcptDatabaseOutcome> _attach(OcptProjectDatabase database, String shotId, String roleId) =>
      _shotListService.attachCharacter(database: database, shotId: shotId, roleId: roleId);

  /// Take the role [roleId] off the shot [shotId] through `OcptShotListService.detachCharacter`.
  @useResult
  Future<OcptDatabaseOutcome> _detach(OcptProjectDatabase database, String shotId, String roleId) =>
      _shotListService.detachCharacter(database: database, shotId: shotId, roleId: roleId);

  /// Get the value the shot list holds for [field] of the shot [shotId], or null.
  String? _storedValue(String shotId, OcptShotListEditableField field) {
    final shot = modeBloc.state.plan?.shotsById[shotId];
    if (shot == null) {
      return null;
    }

    return switch (field) {
      OcptShotListEditableField.shotSize => shot.shotSize,
      OcptShotListEditableField.framing => shot.framing,
      OcptShotListEditableField.cameraMove => shot.cameraMove,
      OcptShotListEditableField.sound => shot.sound,
      OcptShotListEditableField.notes => shot.notes,
      _ => null,
    };
  }
}
