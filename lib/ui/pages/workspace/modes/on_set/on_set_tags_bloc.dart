// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_tags_service.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_tag_vocabulary.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_tag_question.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_view_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_gesture_push.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_tags_state.dart';

/// The bloc of the notes view of the on-set mode: the notes sheet of a take, in its two states
/// (the lists, and the proposals of what is typed), and the tags put on and taken off the take.
///
/// It writes through `OcptOnSetTagsService`, then asks the mode bloc to read the shoot again.
/// A tag is put on at once by a tap, so the view holds no typed edit and has nothing to flush: the
/// text typed lives in the field of the sheet until it is posted. **The one extra question** (who,
/// which camera, which microphone) is asked only when there is something to hesitate about: the
/// characters of the shot for a note on the text, the cameras of the take when it has two or more
/// for a note on the picture, the microphones of its recorders when they have two or more for a
/// note on the sound. Each gesture that wrote pushes at once to the other devices
/// ([OcptOnSetGesturePush]). Closing the sheet goes back to the sheet it was opened from.
class OcptOnSetTagsBloc extends AbsOcptViewBloc<OcptOnSetTagsState, OcptOnSetState, OcptOnSetBloc> {
  /// The manager used to access the project currently open.
  final OcptProjectsManager _projectsManager;

  /// The service writing the tags.
  final OcptOnSetTagsService _tagsService;

  /// The service creating the first take of a shot along with the gesture made on it.
  final OcptOnSetService _onSetService;

  /// The push of a gesture to the other devices once it is written.
  final OcptOnSetGesturePush _gesturePush;

  /// Class constructor, taking the mode bloc this view belongs to; each other collaborator
  /// defaulting to the one the global manager registered.
  OcptOnSetTagsBloc({
    required super.modeBloc,
    OcptProjectsManager? projectsManager,
    OcptOnSetTagsService? tagsService,
    OcptSyncManager? syncManager,
  }) : _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _tagsService =
           tagsService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetTagsService,
       _onSetService = (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetService,
       _gesturePush = OcptOnSetGesturePush(syncManager: syncManager),
       super(const OcptOnSetTagsState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptOnSetTagsOpenedEvent>(_onOpened);
    on<OcptOnSetTagsClosedEvent>(_onClosed);
    on<OcptOnSetTagsFamilyOpenedEvent>(_onFamilyOpened);
    on<OcptOnSetTagsTypingChangedEvent>(_onTypingChanged);
    on<OcptOnSetTagsChoiceSelectedEvent>(_onChoiceSelected);
    on<OcptOnSetTagsTypedEvent>(_onTyped);
    on<OcptOnSetTagsAnsweredEvent>(_onAnswered);
    on<OcptOnSetTagsQuestionDismissedEvent>(_onQuestionDismissed);
    on<OcptOnSetTagsRemovedEvent>(_onRemoved);
    on<OcptOnSetTagsKeyRemovedEvent>(_onKeyRemoved);
    on<OcptOnSetTagsWriteErrorDismissedEvent>(_onWriteErrorDismissed);
  }

  /// Forget the sheet when a move of the selection leaves it or when the take it was about is gone.
  @override
  Future<void> onModeStateChanged(
    OcptViewModeStateChangedEvent<OcptOnSetState> event,
    Emitter<OcptOnSetTagsState> emitter,
  ) async {
    final takeId = state.openedTakeId;
    if (takeId == null) {
      return;
    }

    final isGone = event.hasReloaded && modeBloc.state.takeById(takeId) == null;
    if (isGone || event.hasSelectionMoved) {
      emitter(state.copyWithClosed());
      if (isGone && modeBloc.state.panel == OcptOnSetPanel.notes) {
        addToMode(const OcptOnSetPanelClosedEvent());
      }
    }
  }

  /// Get the question the tag [choice] asks on [take], or [OcptOnSetTagQuestion.none] when there
  /// is nothing to hesitate about.
  OcptOnSetTagQuestion questionFor(OcptTake take, OcptTakeTagChoice choice) {
    final mode = modeBloc.state;
    switch (choice.family) {
      case OcptTakeTagFamily.dialogue:
        final shot = take.shotId == null ? null : mode.plan?.shotsById[take.shotId];

        return shot != null && shot.characterRoleIds.isNotEmpty
            ? OcptOnSetTagQuestion.who
            : OcptOnSetTagQuestion.none;
      case OcptTakeTagFamily.image:
        return mode.mediaForTake(take.id).camerasOf(take.id).length >= 2
            ? OcptOnSetTagQuestion.camera
            : OcptOnSetTagQuestion.none;
      case OcptTakeTagFamily.sound:
        return mode.mediaForTake(take.id).microphonesOf(take.id).length >= 2
            ? OcptOnSetTagQuestion.microphone
            : OcptOnSetTagQuestion.none;
      case OcptTakeTagFamily.acting ||
          OcptTakeTagFamily.continuity ||
          OcptTakeTagFamily.form ||
          OcptTakeTagFamily.directing ||
          OcptTakeTagFamily.other:
        return OcptOnSetTagQuestion.none;
    }
  }

  /// Open the notes sheet of the take the event names, over the sheet that is open now.
  Future<void> _onOpened(
    OcptOnSetTagsOpenedEvent event,
    Emitter<OcptOnSetTagsState> emitter,
  ) async {
    final mode = modeBloc.state;
    if (mode.takeById(event.takeId) == null) {
      return;
    }

    final returnPanel = mode.panel == OcptOnSetPanel.notes ? state.returnPanel : mode.panel;
    emitter(
      state.copyWithOpened(
        takeId: event.takeId,
        returnPanel: returnPanel,
        family: event.family,
        isTextChange: event.isTextChange,
        cameraId: event.cameraId,
      ),
    );
    if (mode.panel != OcptOnSetPanel.notes) {
      addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.notes));
    }
  }

  /// Close the notes sheet and show the sheet it was opened from again.
  Future<void> _onClosed(
    OcptOnSetTagsClosedEvent event,
    Emitter<OcptOnSetTagsState> emitter,
  ) async {
    final returnPanel = state.returnPanel;
    emitter(state.copyWithClosed());
    if (modeBloc.state.panel != OcptOnSetPanel.notes) {
      return;
    }

    if (returnPanel == OcptOnSetPanel.none) {
      addToMode(const OcptOnSetPanelClosedEvent());
    } else {
      addToMode(OcptOnSetPanelToggledEvent(panel: returnPanel));
    }
  }

  /// Show the phrases of the family the event names, or the list of the families.
  Future<void> _onFamilyOpened(
    OcptOnSetTagsFamilyOpenedEvent event,
    Emitter<OcptOnSetTagsState> emitter,
  ) async {
    emitter(state.copyWithFamily(family: event.family));
  }

  /// Swap the lists for the proposals of what is typed, or the other way round.
  Future<void> _onTypingChanged(
    OcptOnSetTagsTypingChangedEvent event,
    Emitter<OcptOnSetTagsState> emitter,
  ) async {
    if (event.isTyping == state.isTyping) {
      return;
    }

    emitter(state.copyWithTyping(isTyping: event.isTyping));
  }

  /// Put the tag on the take, or ask the question it needs first.
  Future<void> _onChoiceSelected(
    OcptOnSetTagsChoiceSelectedEvent event,
    Emitter<OcptOnSetTagsState> emitter,
  ) async {
    final take = _openedTake();
    if (take == null) {
      return;
    }

    final question = questionFor(take, event.choice);
    final cameraId = state.knownCameraId;
    if (question == OcptOnSetTagQuestion.camera && cameraId != null) {
      await _add(emitter, take.id, event.choice, cameraId: cameraId);
      return;
    }
    if (question != OcptOnSetTagQuestion.none) {
      emitter(state.copyWithQuestion(choice: event.choice, question: question));
      return;
    }

    await _add(emitter, take.id, event.choice);
  }

  /// Put the typed text on the take, as typed.
  Future<void> _onTyped(OcptOnSetTagsTypedEvent event, Emitter<OcptOnSetTagsState> emitter) async {
    final take = _openedTake();
    if (take == null || event.text.trim().isEmpty) {
      return;
    }

    await _add(
      emitter,
      take.id,
      OcptTakeTagChoice.typed(event.text),
      cameraId: state.knownCameraId,
    );
  }

  /// Put the tag that was waiting for its answer on the take, naming what the answer names.
  Future<void> _onAnswered(
    OcptOnSetTagsAnsweredEvent event,
    Emitter<OcptOnSetTagsState> emitter,
  ) async {
    final take = _openedTake();
    final choice = state.pendingChoice;
    if (take == null || choice == null) {
      return;
    }

    emitter(state.copyWithQuestionDismissed());
    await _add(
      emitter,
      take.id,
      choice,
      roleId: event.roleId,
      cameraId: event.deviceId,
      inputId: event.inputId,
    );
  }

  /// Drop the question.
  Future<void> _onQuestionDismissed(
    OcptOnSetTagsQuestionDismissedEvent event,
    Emitter<OcptOnSetTagsState> emitter,
  ) async {
    emitter(state.copyWithQuestionDismissed());
  }

  /// Take the tag the event names off its take.
  Future<void> _onRemoved(
    OcptOnSetTagsRemovedEvent event,
    Emitter<OcptOnSetTagsState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    await _write(
      emitter,
      () => _tagsService.removeTag(database: project.database, tagId: event.tagId),
    );
  }

  /// Take every tag of the key the event names off the take whose sheet is open.
  Future<void> _onKeyRemoved(
    OcptOnSetTagsKeyRemovedEvent event,
    Emitter<OcptOnSetTagsState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final takeId = state.openedTakeId;
    if (project == null || takeId == null) {
      return;
    }

    for (final tag in modeBloc.state.tagsOf(takeId)) {
      if (tag.key != event.key) {
        continue;
      }

      final isWritten = await _write(
        emitter,
        () => _tagsService.removeTag(database: project.database, tagId: tag.id),
      );
      if (!isWritten) {
        return;
      }
    }
  }

  /// Dismiss the write error.
  Future<void> _onWriteErrorDismissed(
    OcptOnSetTagsWriteErrorDismissedEvent event,
    Emitter<OcptOnSetTagsState> emitter,
  ) async {
    emitter(state.copyWithWriteErrorDismissed());
  }

  /// Get the live take whose notes sheet is open, or null.
  OcptTake? _openedTake() {
    final takeId = state.openedTakeId;

    return takeId == null ? null : modeBloc.state.takeById(takeId);
  }

  /// Put [choice] on the take [takeId].
  Future<void> _add(
    Emitter<OcptOnSetTagsState> emitter,
    String takeId,
    OcptTakeTagChoice choice, {
    String? roleId,
    String? cameraId,
    String? inputId,
  }) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final _ = await _write(
      emitter,
      () => _tagsService.addTag(
        database: project.database,
        takeId: takeId,
        choice: choice,
        roleId: roleId,
        cameraId: cameraId,
        inputId: inputId,
      ),
      takeId: takeId,
    );
  }

  /// Run [write] as an immediate write, push it, read the shoot again and answer whether it all
  /// went well; a failed write makes the view tell it.
  ///
  /// [takeId] is the take the write puts a tag on: when it is the pending take, the one nobody has
  /// written yet, the take is created first in the same transaction as [write], so that a failure
  /// of either leaves neither.
  Future<bool> _write(
    Emitter<OcptOnSetTagsState> emitter,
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
}
