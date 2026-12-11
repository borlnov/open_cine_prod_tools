// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_notes_service.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_note.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_pending_edits.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_pending_writes_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_view_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_gesture_push.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_notes_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

/// How long the typing pauses before the text typed in a note is written.
const _ocptNotesDebounce = Duration(milliseconds: 600);

/// The bloc of the continuity view of the on-set mode: the notes of a sequence, and the sheet
/// writing or editing one.
///
/// The view is about the sequence of the shot shown, which the mode holds: looking at another shot
/// moves the view with it, and the character the view was narrowed to is dropped, since it
/// belonged to the other sequence. A new note is kept in this bloc's state until "Save" writes it.
/// A note being edited is written as it changes: the topic, the character and what it is about are
/// gestures, written at once and pushed to the other devices, and the text waits in
/// [OcptOnSetNotesState.pendingBodies] until the typing pauses, which the flusher writes when the
/// sheet closes or the mode is left. Nothing is ever deleted: taking a note off tombstones it.
class OcptOnSetNotesBloc
    extends AbsOcptViewBloc<OcptOnSetNotesState, OcptOnSetState, OcptOnSetBloc> {
  /// The manager used to access the project currently open.
  final OcptProjectsManager _projectsManager;

  /// The service writing the notes.
  final OcptOnSetNotesService _notesService;

  /// The push of a gesture to the other devices once it is written.
  final OcptOnSetGesturePush _gesturePush;

  /// Class constructor, taking the mode bloc this view belongs to; each other collaborator
  /// defaulting to the one the global manager registered.
  OcptOnSetNotesBloc({
    required super.modeBloc,
    OcptProjectsManager? projectsManager,
    OcptOnSetNotesService? notesService,
    OcptSyncManager? syncManager,
  }) : _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _notesService =
           notesService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetNotesService,
       _gesturePush = OcptOnSetGesturePush(syncManager: syncManager),
       super(const OcptOnSetNotesState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptOnSetNotesOpenedEvent>(_onOpened);
    on<OcptOnSetNotesClosedEvent>(_onClosed);
    on<OcptOnSetNotesFilterChangedEvent>(_onFilterChanged);
    on<OcptOnSetNoteSheetOpenedEvent>(_onNoteSheetOpened);
    on<OcptOnSetNoteSheetClosedEvent>(_onNoteSheetClosed);
    on<OcptOnSetNoteScopeChangedEvent>(_onScopeChanged);
    on<OcptOnSetNoteTopicChangedEvent>(_onTopicChanged);
    on<OcptOnSetNoteRoleChangedEvent>(_onRoleChanged);
    on<OcptOnSetNoteBodyChangedEvent>(_onBodyChanged);
    on<OcptOnSetNotesFlushRequestedEvent>(_onFlushRequested);
    on<OcptOnSetNoteSavedEvent>(_onSaved);
    on<OcptOnSetNoteRemovedEvent>(_onRemoved);
    on<OcptOnSetNotesWriteErrorDismissedEvent>(_onWriteErrorDismissed);
  }

  /// Drop the character the view was narrowed to when the selection moves, and close the sheet of a
  /// note that is gone.
  @override
  Future<void> onModeStateChanged(
    OcptViewModeStateChangedEvent<OcptOnSetState> event,
    Emitter<OcptOnSetNotesState> emitter,
  ) async {
    if (event.hasSelectionMoved && state.filterRoleId != null) {
      emitter(state.copyWithFilter(roleId: null));
    }

    final noteId = state.editedNoteId;
    if (event.hasReloaded && noteId != null && _noteOf(noteId) == null) {
      emitter(state.copyWithNoteSheetClosed().copyWithPending(pendingBodies: const {}));
      if (modeBloc.state.panel == OcptOnSetPanel.note) {
        addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.continuity));
      }
    }
  }

  /// Write the text typed and not yet written, and forget what was written.
  @override
  Future<OcptPendingWritesStatus> onFlushRequested(Emitter<OcptOnSetNotesState> emitter) async {
    cancelDebounce();
    final pending = state.pendingBodies;
    if (pending.isEmpty) {
      return OcptPendingWritesStatus.nothingToWrite;
    }

    final written = await _writeBodies(pending);
    if (written.isError) {
      return OcptPendingWritesStatus.failed;
    }

    if (!await modeBloc.reload({OcptOnSetReloadScope.onSet})) {
      return OcptPendingWritesStatus.failed;
    }

    emitter(
      state.copyWithPending(
        pendingBodies: ocptPendingEditsAfterWrite(current: state.pendingBodies, written: pending),
      ),
    );

    return OcptPendingWritesStatus.ok;
  }

  /// Write the text typed without emitting: the widget leaving the tree and the bloc closing both
  /// run this.
  @override
  Future<void> flushPendingWritesWithoutState() async {
    cancelDebounce();
    final edits = state.pendingBodies;
    if (edits.isEmpty) {
      return;
    }

    final _ = await flushEditsWithoutState(edits, _writeBodies);
  }

  /// Open the continuity view over the sheet that is open now.
  Future<void> _onOpened(
    OcptOnSetNotesOpenedEvent event,
    Emitter<OcptOnSetNotesState> emitter,
  ) async {
    emitter(state.copyWithFilter(roleId: null));
    if (modeBloc.state.panel != OcptOnSetPanel.continuity) {
      addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.continuity));
    }
  }

  /// Write what was typed, then close the view and the sheet of a note.
  Future<void> _onClosed(
    OcptOnSetNotesClosedEvent event,
    Emitter<OcptOnSetNotesState> emitter,
  ) async {
    final _ = await flushPendingWrites();
    emitter(state.copyWithNoteSheetClosed().copyWithFilter(roleId: null));
    if (modeBloc.state.panel == OcptOnSetPanel.continuity ||
        modeBloc.state.panel == OcptOnSetPanel.note) {
      addToMode(const OcptOnSetPanelClosedEvent());
    }
  }

  /// Narrow the view to the character the event names, or widen it to all.
  Future<void> _onFilterChanged(
    OcptOnSetNotesFilterChangedEvent event,
    Emitter<OcptOnSetNotesState> emitter,
  ) async {
    emitter(state.copyWithFilter(roleId: event.roleId));
  }

  /// Open the sheet of the note the event names, or of a new one.
  Future<void> _onNoteSheetOpened(
    OcptOnSetNoteSheetOpenedEvent event,
    Emitter<OcptOnSetNotesState> emitter,
  ) async {
    final noteId = event.noteId;
    if (noteId == null) {
      if (modeBloc.state.shownShot == null) {
        return;
      }

      emitter(state.copyWithNewNoteOpened());
    } else {
      if (_noteOf(noteId) == null) {
        return;
      }

      emitter(state.copyWithNoteOpened(noteId: noteId));
    }

    if (modeBloc.state.panel != OcptOnSetPanel.note) {
      addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.note));
    }
  }

  /// Write what was typed, then close the sheet of the note and show the continuity view again.
  Future<void> _onNoteSheetClosed(
    OcptOnSetNoteSheetClosedEvent event,
    Emitter<OcptOnSetNotesState> emitter,
  ) async {
    final _ = await flushPendingWrites();
    emitter(state.copyWithNoteSheetClosed());
    if (modeBloc.state.panel == OcptOnSetPanel.note) {
      addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.continuity));
    }
  }

  /// Say what the note is about: the whole sequence or a shot, the one the note is about already or
  /// else the shot shown.
  Future<void> _onScopeChanged(
    OcptOnSetNoteScopeChangedEvent event,
    Emitter<OcptOnSetNotesState> emitter,
  ) async {
    final noteId = state.editedNoteId;
    if (noteId == null) {
      emitter(state.copyWithDraft(isWholeSequence: event.isWholeSequence));
      return;
    }

    final shot = modeBloc.state.shownShot;
    final sequence = shot == null ? null : modeBloc.state.sequenceOfShot(shot.id);
    if (shot == null || sequence == null) {
      return;
    }

    await _write(
      emitter,
      (database) => _notesService.updateNote(
        database: database,
        noteId: noteId,
        shotId: event.isWholeSequence ? null : (_noteOf(noteId)?.shotId ?? shot.id),
        sceneId: event.isWholeSequence ? sequence.sceneId : null,
      ),
    );
  }

  /// Choose the topic of the note.
  Future<void> _onTopicChanged(
    OcptOnSetNoteTopicChangedEvent event,
    Emitter<OcptOnSetNotesState> emitter,
  ) async {
    final noteId = state.editedNoteId;
    if (noteId == null) {
      emitter(state.copyWithDraft(topic: event.topic));
      return;
    }

    await _write(
      emitter,
      (database) =>
          _notesService.updateNote(database: database, noteId: noteId, topic: event.topic),
    );
  }

  /// Choose the character of the note, or none.
  Future<void> _onRoleChanged(
    OcptOnSetNoteRoleChangedEvent event,
    Emitter<OcptOnSetNotesState> emitter,
  ) async {
    final noteId = state.editedNoteId;
    if (noteId == null) {
      emitter(state.copyWithDraft(roleId: event.roleId, isRoleCleared: event.roleId == null));
      return;
    }

    await _write(
      emitter,
      (database) => _notesService.updateNote(
        database: database,
        noteId: noteId,
        roleId: event.roleId,
        isRoleCleared: event.roleId == null,
      ),
    );
  }

  /// Keep the text typed: in the state of a new note, or waiting for the pause for an edited one.
  Future<void> _onBodyChanged(
    OcptOnSetNoteBodyChangedEvent event,
    Emitter<OcptOnSetNotesState> emitter,
  ) async {
    final noteId = state.editedNoteId;
    if (noteId == null) {
      emitter(state.copyWithDraft(body: event.body));
      return;
    }

    if (modeBloc.state.isReadOnly) {
      return;
    }

    rememberEditBase(
      noteId,
      table: 'on_set_notes',
      rowId: noteId,
      column: 'body',
      stored: () => _noteOf(noteId)?.body,
    );
    emitter(
      state.copyWithPending(pendingBodies: Map.of(state.pendingBodies)..[noteId] = event.body),
    );
    restartDebounce(_ocptNotesDebounce, const OcptOnSetNotesFlushRequestedEvent());
  }

  /// Write the text typed once the debounce fires.
  Future<void> _onFlushRequested(
    OcptOnSetNotesFlushRequestedEvent event,
    Emitter<OcptOnSetNotesState> emitter,
  ) async {
    final status = await onFlushRequested(emitter);
    if (status == OcptPendingWritesStatus.failed) {
      emitter(state.copyToWriteFailed());
    }
  }

  /// Write the new note as it stands, then show the continuity view again.
  Future<void> _onSaved(OcptOnSetNoteSavedEvent event, Emitter<OcptOnSetNotesState> emitter) async {
    final noteId = state.editedNoteId;
    if (noteId != null) {
      final _ = await flushPendingWrites();
      emitter(state.copyWithNoteSheetClosed());
      if (modeBloc.state.panel == OcptOnSetPanel.note) {
        addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.continuity));
      }
      return;
    }

    final shot = modeBloc.state.shownShot;
    final sequence = shot == null ? null : modeBloc.state.sequenceOfShot(shot.id);
    if (shot == null || sequence == null || state.body.trim().isEmpty) {
      return;
    }

    final isWritten = await _write(
      emitter,
      (database) => _notesService.createNote(
        database: database,
        shotId: state.isWholeSequence ? null : shot.id,
        sceneId: state.isWholeSequence ? sequence.sceneId : null,
        topic: state.topic,
        roleId: state.roleId,
        body: state.body,
      ),
    );
    if (!isWritten) {
      return;
    }

    emitter(state.copyWithNoteSheetClosed());
    if (modeBloc.state.panel == OcptOnSetPanel.note) {
      addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.continuity));
    }
  }

  /// Take the note the event names off, closing its sheet when it was the one open.
  Future<void> _onRemoved(
    OcptOnSetNoteRemovedEvent event,
    Emitter<OcptOnSetNotesState> emitter,
  ) async {
    final isWritten = await _write(
      emitter,
      (database) => _notesService.removeNote(database: database, noteId: event.noteId),
    );
    if (!isWritten || state.editedNoteId != event.noteId) {
      return;
    }

    cancelDebounce();
    emitter(
      state.copyWithNoteSheetClosed().copyWithPending(
        pendingBodies: Map.of(state.pendingBodies)..remove(event.noteId),
      ),
    );
    if (modeBloc.state.panel == OcptOnSetPanel.note) {
      addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.continuity));
    }
  }

  /// Dismiss the write error.
  Future<void> _onWriteErrorDismissed(
    OcptOnSetNotesWriteErrorDismissedEvent event,
    Emitter<OcptOnSetNotesState> emitter,
  ) async {
    emitter(state.copyWithWriteErrorDismissed());
  }

  /// Get the live note [noteId] the mode holds, or null.
  OcptOnSetNote? _noteOf(String noteId) {
    for (final note in modeBloc.state.notes) {
      if (note.id == noteId) {
        return note;
      }
    }

    return null;
  }

  /// Run [write] as an immediate write on the open project, push it, read the notes again and
  /// answer whether it all went well; a failed write makes the view tell it. A read-only project
  /// writes nothing.
  Future<bool> _write(
    Emitter<OcptOnSetNotesState> emitter,
    Future<OcptDatabaseOutcome> Function(OcptProjectDatabase database) write,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null || modeBloc.state.isReadOnly) {
      return false;
    }

    final written = await writeImmediately(() => write(project.database));
    if (written.isError) {
      emitter(state.copyToWriteFailed());
      return false;
    }
    unawaited(_gesturePush());

    return modeBloc.reload({OcptOnSetReloadScope.onSet});
  }

  /// Write each text of [edits] through `OcptOnSetNotesService.updateNote`, stopping at the first
  /// failure and answering it.
  @useResult
  Future<OcptDatabaseOutcome> _writeBodies(Map<String, String> edits) {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return Future.value(const OcptDatabaseOutcome(status: OcptDatabaseStatus.ok));
    }

    return writeEachEdit<String, String>(
      edits,
      (noteId, body) => _writeBody(project.database, noteId, body),
    );
  }

  /// Write the text [body] of the note [noteId] through `OcptOnSetNotesService.updateNote`.
  @useResult
  Future<OcptDatabaseOutcome> _writeBody(
    OcptProjectDatabase database,
    String noteId,
    String body,
  ) => _notesService.updateNote(database: database, noteId: noteId, body: body);
}
