// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_media_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_camera_body_choice.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_media_verification.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_trailing_number.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_media_sub_sheet.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_view_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_gesture_push.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_media_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

/// The bloc of the devices view of the on-set mode: the recording devices of a take, their reels
/// and the numbers of the files they recorded.
///
/// It writes what a tap on a device card does through `OcptOnSetMediaService`, then asks the mode
/// bloc to read the data again, and pushes the gesture at once to the other devices
/// ([OcptOnSetGesturePush]). The sheet it serves is the mode's `OcptOnSetPanel.devices` panel; the
/// bloc holds what that sheet is about (the take, the short sheet open over the cards, the numbers
/// corrected since it opened, what the last verification did). A number is written as it is typed;
/// the question about the takes that follow a corrected number is asked once, when the sheet
/// closes. The view holds no typed edit, so it has nothing to flush.
class OcptOnSetMediaBloc
    extends AbsOcptViewBloc<OcptOnSetMediaState, OcptOnSetState, OcptOnSetBloc> {
  /// The manager used to access the project currently open.
  final OcptProjectsManager _projectsManager;

  /// The service writing the devices, the reels and the lines.
  final OcptOnSetMediaService _mediaService;

  /// The service creating the first take of a shot along with the gesture made on it.
  final OcptOnSetService _onSetService;

  /// The service creating a camera body the catalogue does not have yet.
  final OcptElementsService _elementsService;

  /// The push of a gesture to the other devices once it is written.
  final OcptOnSetGesturePush _gesturePush;

  /// Class constructor, taking the mode bloc this view belongs to; each other collaborator
  /// defaulting to the one the global manager registered. [syncManager] is the one the gestures
  /// push through.
  OcptOnSetMediaBloc({
    required super.modeBloc,
    OcptProjectsManager? projectsManager,
    OcptOnSetMediaService? mediaService,
    OcptSyncManager? syncManager,
  }) : _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _mediaService =
           mediaService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetMediaService,
       _onSetService = (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetService,
       _elementsService =
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).elementsService,
       _gesturePush = OcptOnSetGesturePush(syncManager: syncManager),
       super(const OcptOnSetMediaState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptOnSetMediaSheetOpenedEvent>(_onSheetOpened);
    on<OcptOnSetMediaSheetScopeWidenedEvent>(_onSheetScopeWidened);
    on<OcptOnSetMediaSheetCloseRequestedEvent>(_onSheetCloseRequested);
    on<OcptOnSetMediaSheetLeftEvent>(_onSheetLeft);
    on<OcptOnSetMediaSubSheetOpenedEvent>(_onSubSheetOpened);
    on<OcptOnSetMediaSubSheetClosedEvent>(_onSubSheetClosed);
    on<OcptOnSetMediaNumberSteppedEvent>(_onNumberStepped);
    on<OcptOnSetMediaNumberTypedEvent>(_onNumberTyped);
    on<OcptOnSetMediaVerificationToggledEvent>(_onVerificationToggled);
    on<OcptOnSetMediaVerificationUndoneEvent>(_onVerificationUndone);
    on<OcptOnSetMediaVerdictSelectedEvent>(_onVerdictSelected);
    on<OcptOnSetMediaLensSetEvent>(_onLensSet);
    on<OcptOnSetMediaCameraBodySetEvent>(_onCameraBodySet);
    on<OcptOnSetMediaCameraBodyCreatedEvent>(_onCameraBodyCreated);
    on<OcptOnSetMediaCameraAddedEvent>(_onCameraAdded);
    on<OcptOnSetMediaCameraCreatedEvent>(_onCameraCreated);
    on<OcptOnSetMediaDeviceRenamedEvent>(_onDeviceRenamed);
    on<OcptOnSetMediaRemovedFromTakeEvent>(_onRemovedFromTake);
    on<OcptOnSetMediaNewReelStartedEvent>(_onNewReelStarted);
    on<OcptOnSetMediaShiftAnsweredEvent>(_onShiftAnswered);
    on<OcptOnSetMediaRecorderAddedEvent>(_onRecorderAdded);
    on<OcptOnSetMediaRecorderCreatedEvent>(_onRecorderCreated);
    on<OcptOnSetMediaNumberingSetEvent>(_onNumberingSet);
    on<OcptOnSetMediaTakeSoundSetEvent>(_onTakeSoundSet);
    on<OcptOnSetMediaInputSavedEvent>(_onInputSaved);
    on<OcptOnSetMediaInputRemovedEvent>(_onInputRemoved);
    on<OcptOnSetMediaWriteErrorDismissedEvent>(_onWriteErrorDismissed);
  }

  /// Close the sheet when the take it was about is gone. When a move of the selection leaves it,
  /// ask first what the corrected numbers owe the takes that follow, as its close button does.
  @override
  Future<void> onModeStateChanged(
    OcptViewModeStateChangedEvent<OcptOnSetState> event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final takeId = state.sheetTakeId;
    if (takeId == null) {
      return;
    }

    if (event.hasReloaded && modeBloc.state.takeById(takeId) == null) {
      _closeSheet(emitter);
      return;
    }

    if (event.hasSelectionMoved) {
      _leaveSheet(emitter);
    }
  }

  /// Open the sheet of the devices on the take the event names.
  Future<void> _onSheetOpened(
    OcptOnSetMediaSheetOpenedEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    if (state.sheetTakeId != null) {
      // An open sheet keeps the numbers corrected on it: the same take only changes its scope, and
      // another one first asks what the corrections owe the takes that follow.
      final questions = state.shiftQuestions.isNotEmpty ? state.shiftQuestions : _shiftQuestions();
      if (state.sheetTakeId == event.takeId) {
        emitter(state.copyWithSheetScope(scope: event.scope));
        _showDevicesPanel();

        return;
      }
      if (questions.isNotEmpty) {
        emitter(state.copyWithQuestions(questions: questions));
        return;
      }
    }

    emitter(state.copyWithSheetOpened(takeId: event.takeId, scope: event.scope));
    _showDevicesPanel();
  }

  /// Make the devices panel the one the mode shows.
  void _showDevicesPanel() {
    if (modeBloc.state.panel != OcptOnSetPanel.devices) {
      modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.devices));
    }
  }

  /// Show every device on the sheet, whatever kind it was narrowed to.
  Future<void> _onSheetScopeWidened(
    OcptOnSetMediaSheetScopeWidenedEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    emitter(state.copyWithSheetWidened());
  }

  /// Close the sheet, or ask first what the corrected numbers owe the takes that follow.
  Future<void> _onSheetCloseRequested(
    OcptOnSetMediaSheetCloseRequestedEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final questions = _shiftQuestions();
    if (questions.isEmpty) {
      _closeSheet(emitter);
      return;
    }

    emitter(state.copyWithQuestions(questions: questions));
  }

  /// Forget the sheet the mode stopped showing, or bring it back on what it still has to ask; a
  /// sheet its own close button closed is forgotten already.
  Future<void> _onSheetLeft(
    OcptOnSetMediaSheetLeftEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    if (state.sheetTakeId == null || modeBloc.isClosed) {
      return;
    }

    _leaveSheet(emitter);
  }

  /// Show the short sheet the event names over the cards.
  Future<void> _onSubSheetOpened(
    OcptOnSetMediaSubSheetOpenedEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    emitter(
      state.copyWithSubSheet(
        subSheet: event.subSheet,
        deviceId: event.deviceId,
        inputId: event.inputId,
      ),
    );
  }

  /// Go back from the short sheet to the cards.
  Future<void> _onSubSheetClosed(
    OcptOnSetMediaSubSheetClosedEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    emitter(state.copyWithSubSheetClosed());
  }

  /// Move the number of the line by the step of the event.
  Future<void> _onNumberStepped(
    OcptOnSetMediaNumberSteppedEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final line = modeBloc.state.mediaForTake(event.takeId).lineOf(event.takeId, event.deviceId);
    if (line == null || line.isVerified || ocptTrailingNumberOf(line.fileNumber) == null) {
      return;
    }

    await _writeNumber(
      emitter,
      takeId: event.takeId,
      deviceId: event.deviceId,
      original: line.fileNumber,
      next: ocptShiftTrailingNumber(line.fileNumber, event.step),
    );
  }

  /// Write the number the person typed on the line.
  Future<void> _onNumberTyped(
    OcptOnSetMediaNumberTypedEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final line = modeBloc.state.mediaForTake(event.takeId).lineOf(event.takeId, event.deviceId);
    final typed = event.fileNumber.trim();
    if (line == null || line.isVerified || typed == line.fileNumber) {
      return;
    }

    await _writeNumber(
      emitter,
      takeId: event.takeId,
      deviceId: event.deviceId,
      original: line.fileNumber,
      next: typed,
    );
  }

  /// Verify the number of the line, the earlier ones of its reel with it, or open the lock of a
  /// verified one: that one only.
  Future<void> _onVerificationToggled(
    OcptOnSetMediaVerificationToggledEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final line = modeBloc.state.mediaForTake(event.takeId).lineOf(event.takeId, event.deviceId);
    if (project == null || line == null) {
      return;
    }

    if (line.isVerified) {
      if (!await _write(
        emitter,
        () => _mediaService.setLinesVerified(
          database: project.database,
          lineIds: [line.id],
          isVerified: false,
        ),
      )) {
        return;
      }
      emitter(state.copyWithVerification(report: null));
      return;
    }

    var carried = <String>[];
    final isWritten = await _write(emitter, () async {
      final verified = await _mediaService.verifyLine(
        database: project.database,
        takeId: event.takeId,
        deviceId: event.deviceId,
      );
      final outcome = OcptDatabaseOutcome(status: verified.status, extraInfo: verified.extraInfo);
      if (!verified.isError) {
        carried = verified.value ?? const [];
      }

      return outcome;
    }, takeId: event.takeId);
    if (!isWritten) {
      return;
    }

    emitter(
      state.copyWithVerification(
        report: OcptOnSetVerificationReport(
          lineIds: [line.id, ...carried],
          carriedCount: carried.length,
        ),
      ),
    );
  }

  /// Take the last verification back, the lines it carried along included.
  Future<void> _onVerificationUndone(
    OcptOnSetMediaVerificationUndoneEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final report = state.verification;
    if (project == null || report == null) {
      return;
    }

    if (await _write(
      emitter,
      () => _mediaService.setLinesVerified(
        database: project.database,
        lineIds: report.lineIds,
        isVerified: false,
      ),
    )) {
      emitter(state.copyWithVerification(report: null));
    }
  }

  /// Give the opinion on the file, or take it back when the line carries it already.
  Future<void> _onVerdictSelected(
    OcptOnSetMediaVerdictSelectedEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final line = modeBloc.state.mediaForTake(event.takeId).lineOf(event.takeId, event.deviceId);
    if (project == null || line == null) {
      return;
    }

    final verdict = line.verdict == event.verdict ? OcptTakeVerdict.undecided : event.verdict;
    final _ = await _write(
      emitter,
      () => _mediaService.setVerdict(
        database: project.database,
        takeId: event.takeId,
        deviceId: event.deviceId,
        verdict: verdict,
      ),
      takeId: event.takeId,
    );
  }

  /// Write the lens mounted on the camera for the take.
  Future<void> _onLensSet(
    OcptOnSetMediaLensSetEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final _ = await _write(
      emitter,
      () => _mediaService.setLens(
        database: project.database,
        takeId: event.takeId,
        deviceId: event.deviceId,
        lens: event.lens.trim(),
      ),
      takeId: event.takeId,
    );
  }

  /// Write the camera body of the camera for the take.
  Future<void> _onCameraBodySet(
    OcptOnSetMediaCameraBodySetEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final _ = await _write(
      emitter,
      () => _mediaService.setCameraBody(
        database: project.database,
        takeId: event.takeId,
        deviceId: event.deviceId,
        elementId: event.elementId,
      ),
      takeId: event.takeId,
    );
  }

  /// Mount the camera element of the name typed, creating an owned one when the catalogue has none.
  Future<void> _onCameraBodyCreated(
    OcptOnSetMediaCameraBodyCreatedEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final name = event.name.trim();
    if (project == null || name.isEmpty) {
      return;
    }

    final known = ocptCameraBodyCalled(modeBloc.state.elements, name);
    if (known != null) {
      await _onCameraBodySet(
        OcptOnSetMediaCameraBodySetEvent(
          takeId: event.takeId,
          deviceId: event.deviceId,
          elementId: known.id,
        ),
        emitter,
      );

      return;
    }

    // The elements are read with the plan, which the new one has to reach.
    final _ = await _write(
      emitter,
      () => _mediaService.mountNewCameraBody(
        database: project.database,
        takeId: event.takeId,
        deviceId: event.deviceId,
        create: () => _createCameraBody(project.database, name),
      ),
      takeId: event.takeId,
      scopes: const {OcptOnSetReloadScope.plan, OcptOnSetReloadScope.onSet},
    );
  }

  /// Create the owned camera element called [name].
  @useResult
  Future<OcptDatabaseResult<String>> _createCameraBody(OcptProjectDatabase database, String name) =>
      _elementsService.createElement(
        database: database,
        name: name,
        category: OcptElementCategory.camera,
        sourceKind: OcptElementSourceKind.owned,
      );

  /// Give the take a line for a camera the project already knows.
  Future<void> _onCameraAdded(
    OcptOnSetMediaCameraAddedEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    if (await _write(
      emitter,
      () => _mediaService.addCameraToTake(
        database: project.database,
        takeId: event.takeId,
        deviceId: event.deviceId,
        slateCode: _slateCodeOf(event.takeId),
      ),
      takeId: event.takeId,
    )) {
      emitter(state.copyWithSubSheetClosed());
    }
  }

  /// Declare a new camera and give the take a line for it.
  Future<void> _onCameraCreated(
    OcptOnSetMediaCameraCreatedEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final label = event.label.trim();
    if (project == null || label.isEmpty) {
      return;
    }

    if (await _write(
      emitter,
      () => _mediaService.createCamera(
        database: project.database,
        takeId: event.takeId,
        label: label,
        slateCode: _slateCodeOf(event.takeId),
      ),
      takeId: event.takeId,
    )) {
      emitter(state.copyWithSubSheetClosed());
    }
  }

  /// Rename the camera for the whole project.
  Future<void> _onDeviceRenamed(
    OcptOnSetMediaDeviceRenamedEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final label = event.label.trim();
    if (project == null || label.isEmpty) {
      return;
    }

    if (await _write(
      emitter,
      () => _mediaService.renameDevice(
        database: project.database,
        deviceId: event.deviceId,
        label: label,
      ),
    )) {
      emitter(state.copyWithSubSheetClosed());
    }
  }

  /// Take the device off the take.
  Future<void> _onRemovedFromTake(
    OcptOnSetMediaRemovedFromTakeEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final _ = await _write(
      emitter,
      () => _mediaService.removeFromTake(
        database: project.database,
        takeId: event.takeId,
        deviceId: event.deviceId,
      ),
      takeId: event.takeId,
    );
  }

  /// Open the new reel for the device on the take.
  Future<void> _onNewReelStarted(
    OcptOnSetMediaNewReelStartedEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final label = event.reelLabel.trim();
    if (project == null || label.isEmpty) {
      return;
    }

    if (await _write(
      emitter,
      () => _mediaService.startNewReel(
        database: project.database,
        takeId: event.takeId,
        deviceId: event.deviceId,
        reelLabel: label,
      ),
      takeId: event.takeId,
    )) {
      emitter(state.copyWithSubSheetClosed());
    }
  }

  /// Answer the first question of the shift: move the lines that follow, or leave them.
  Future<void> _onShiftAnswered(
    OcptOnSetMediaShiftAnsweredEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (state.shiftQuestions.isEmpty) {
      return;
    }

    final question = state.shiftQuestions.first;
    if (event.isShifted && project != null) {
      final isWritten = await _write(emitter, () async {
        final shifted = await _mediaService.shiftLaterNumbers(
          database: project.database,
          takeId: question.takeId,
          deviceId: question.deviceId,
          offset: question.offset,
        );

        return OcptDatabaseOutcome(status: shifted.status, extraInfo: shifted.extraInfo);
      }, takeId: question.takeId);
      if (!isWritten) {
        return;
      }
    }

    emitter(state.copyWithQuestionAnswered());
    if (state.shiftQuestions.isEmpty) {
      _closeSheet(emitter);
    }
  }

  /// Give the take a line for a sound recorder the project already knows.
  Future<void> _onRecorderAdded(
    OcptOnSetMediaRecorderAddedEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    if (await _write(
      emitter,
      () => _mediaService.addRecorderToTake(
        database: project.database,
        takeId: event.takeId,
        deviceId: event.deviceId,
        slateCode: _slateCodeOf(event.takeId),
      ),
      takeId: event.takeId,
    )) {
      emitter(state.copyWithSubSheetClosed());
    }
  }

  /// Declare a new sound recorder and give the take a line for it.
  Future<void> _onRecorderCreated(
    OcptOnSetMediaRecorderCreatedEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final label = event.label.trim();
    if (project == null || label.isEmpty) {
      return;
    }

    if (await _write(
      emitter,
      () => _mediaService.createRecorder(
        database: project.database,
        takeId: event.takeId,
        label: label,
        slateCode: _slateCodeOf(event.takeId),
      ),
      takeId: event.takeId,
    )) {
      emitter(state.copyWithSubSheetClosed());
    }
  }

  /// Write how the device names its files, and the number it now proposes for the take.
  Future<void> _onNumberingSet(
    OcptOnSetMediaNumberingSetEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    if (modeBloc.state.mediaForTake(event.takeId).deviceOf(event.deviceId)?.numbering ==
        event.numbering) {
      emitter(state.copyWithSubSheetClosed());
      return;
    }

    if (await _write(
      emitter,
      () => _mediaService.setNumbering(
        database: project.database,
        takeId: event.takeId,
        deviceId: event.deviceId,
        numbering: event.numbering,
        slateCode: _slateCodeOf(event.takeId),
      ),
      takeId: event.takeId,
    )) {
      emitter(state.copyWithSubSheetClosed());
    }
  }

  /// Say whether the take has sound: without it, no recorder counts the take.
  Future<void> _onTakeSoundSet(
    OcptOnSetMediaTakeSoundSetEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final _ = await _write(
      emitter,
      () => _mediaService.setTakeHasSound(
        database: project.database,
        takeId: event.takeId,
        hasSound: event.hasSound,
        slateCode: _slateCodeOf(event.takeId),
      ),
      takeId: event.takeId,
    );
  }

  /// Write a microphone of a sound recorder, then go back to the list of its microphones.
  Future<void> _onInputSaved(
    OcptOnSetMediaInputSavedEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    final label = event.label.trim();
    if (project == null || label.isEmpty) {
      return;
    }

    if (await _write(
      emitter,
      () => _mediaService.saveInput(
        database: project.database,
        recorderId: event.deviceId,
        inputId: event.inputId,
        label: label,
        kind: event.kind,
        roleId: event.roleId,
      ),
    )) {
      emitter(
        state.copyWithSubSheet(
          subSheet: OcptOnSetMediaSubSheet.microphones,
          deviceId: event.deviceId,
        ),
      );
    }
  }

  /// Remove a microphone from its sound recorder, then go back to the list of its microphones.
  Future<void> _onInputRemoved(
    OcptOnSetMediaInputRemovedEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    if (await _write(
      emitter,
      () => _mediaService.removeInput(database: project.database, inputId: event.inputId),
    )) {
      emitter(
        state.copyWithSubSheet(
          subSheet: OcptOnSetMediaSubSheet.microphones,
          deviceId: state.subSheetDeviceId,
        ),
      );
    }
  }

  /// Dismiss the write error.
  Future<void> _onWriteErrorDismissed(
    OcptOnSetMediaWriteErrorDismissedEvent event,
    Emitter<OcptOnSetMediaState> emitter,
  ) async {
    emitter(state.copyWithWriteErrorDismissed());
  }

  /// Get the code of the shot of the take [takeId], which a device naming its files after the slate
  /// writes in them, or an empty text when the shot is not known.
  String _slateCodeOf(String takeId) {
    final modeState = modeBloc.state;
    final take = modeState.takeById(takeId);
    final shotId = take == null || take.isImprovisedSoundOnly ? null : take.shotId;

    return shotId == null ? '' : (modeState.plan?.shotsById[shotId]?.code ?? '');
  }

  /// Write the number [next] on the line, remembering the number it started from.
  Future<void> _writeNumber(
    Emitter<OcptOnSetMediaState> emitter, {
    required String takeId,
    required String deviceId,
    required String original,
    required String next,
  }) async {
    final project = _projectsManager.currentProject;
    final line = modeBloc.state.mediaForTake(takeId).lineOf(takeId, deviceId);
    if (project == null || line == null || next == original) {
      return;
    }

    if (!await _write(
      emitter,
      () => _mediaService.setFileNumber(
        database: project.database,
        takeId: takeId,
        deviceId: deviceId,
        fileNumber: next,
      ),
      takeId: takeId,
    )) {
      return;
    }

    emitter(
      state.copyWithCorrection(
        lineId: line.id,
        correction: OcptOnSetMediaCorrection(
          takeId: takeId,
          deviceId: deviceId,
          originalNumber: original,
        ),
      ),
    );
  }

  /// Run [write], then read the data again and push the gesture. Answers whether it was written;
  /// a failure is reported on the state.
  ///
  /// [takeId] is the take the write is about, which defaults to the one the sheet is about. When
  /// it is the pending take, the one nobody has written yet, the take is created first in the same
  /// transaction as [write], so that a failure of either leaves neither.
  Future<bool> _write(
    Emitter<OcptOnSetMediaState> emitter,
    Future<OcptDatabaseOutcome> Function() write, {
    String? takeId,
    Set<OcptOnSetReloadScope> scopes = const {OcptOnSetReloadScope.onSet},
  }) async {
    final database = _projectsManager.currentProject?.database;
    final aboutTakeId = takeId ?? state.sheetTakeId;
    final written = await writeImmediately(() async {
      if (database == null || aboutTakeId == null) {
        return write();
      }

      final pending = modeBloc.state.pendingTakeFor(aboutTakeId);
      if (pending == null && modeBloc.state.takeById(aboutTakeId) == null) {
        // The take is neither saved nor one to create: the write cannot be done, which is told.
        return const OcptDatabaseOutcome(status: OcptDatabaseStatus.databaseError);
      }

      final outcome = await _onSetService.writeOnTake(
        database: database,
        pending: pending,
        takeId: aboutTakeId,
        write: write,
      );

      return outcome;
    });
    if (written.isError) {
      emitter(state.copyToWriteFailed());
      return false;
    }
    unawaited(_gesturePush());

    return modeBloc.reload(scopes);
  }

  /// Close the sheet and forget what it held.
  void _closeSheet(Emitter<OcptOnSetMediaState> emitter) {
    final take = state.sheetTakeId == null ? null : modeBloc.state.takeById(state.sheetTakeId!);
    emitter(state.copyWithSheetClosed());
    if (modeBloc.state.panel == OcptOnSetPanel.devices) {
      // The devices of a sound-only take improvised on set are opened from its own sheet, which
      // they give back to.
      modeBloc.add(
        take?.isImprovisedSoundOnly == true
            ? const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.soundOnly)
            : const OcptOnSetPanelClosedEvent(),
      );
    }
  }

  /// Forget the sheet the person left, or bring it back on the questions its corrections still owe.
  void _leaveSheet(Emitter<OcptOnSetMediaState> emitter) {
    final questions = state.shiftQuestions.isNotEmpty ? state.shiftQuestions : _shiftQuestions();
    if (questions.isEmpty) {
      _closeSheet(emitter);
      return;
    }

    emitter(state.copyWithQuestions(questions: questions));
    if (modeBloc.state.panel != OcptOnSetPanel.devices) {
      modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.devices));
    }
  }

  /// List the questions the corrected numbers raise: for each line whose number moved, how many
  /// later lines of its reel the same shift would move.
  List<OcptOnSetShiftQuestion> _shiftQuestions() {
    final modeState = modeBloc.state;
    final media = modeState.media;
    final questions = <OcptOnSetShiftQuestion>[];
    for (final correction in state.corrections.values) {
      final line = media.lineOf(correction.takeId, correction.deviceId);
      final device = media.deviceOf(correction.deviceId);
      // A device naming its files after the slate has nothing to shift: the name follows the shot
      // and the take.
      if (line == null || device == null || device.numbering == OcptFileNumbering.slate) {
        continue;
      }

      final offset = ocptCorrectionOffset(
        original: correction.originalNumber,
        corrected: line.fileNumber,
      );
      final later = ocptLaterLinesInSequence(
        line: line,
        lines: media.lines,
        recordedAtOf: modeState.recordedAtOf,
        acrossReels: device.kind == OcptRecordingDeviceKind.soundRecorder,
      );
      if (offset != null && later.isNotEmpty) {
        questions.add(
          OcptOnSetShiftQuestion(
            takeId: correction.takeId,
            deviceId: correction.deviceId,
            offset: offset,
            laterCount: later.length,
          ),
        );
      }
    }

    return questions;
  }
}
