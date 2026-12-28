// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/constants/ocpt_asset_file_types.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_document_reader.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_people_service.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_edit_bases.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_max_daily_presence.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_pending_edits.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_owned_file_import_error.dart';
import 'package:open_cine_prod_tools/types/ocpt_pending_writes_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_person_editable_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_tab.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_announce_asset_added.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_announce_picture_rows.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_picked_owned_file.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_project_versions_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_people_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_state.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_budget_labels.dart';

/// This is the bloc class for the resources mode's people tab: the address book's person sheet.
///
/// The catalogue is the mode's data, in `OcptResourcesState.snapshot`, and which person is selected
/// is the mode's too. This bloc owns what the person sheet does with them: every write (the
/// service, then `await modeBloc.reload(…)` for the snapshot, and only then the selection of the
/// person it created) and the edits typed into the sheet's free-text fields and not yet written
/// ([OcptResourcesPeopleState.pendingFieldEdits]), which it writes
/// [OcptResourcesBloc.defaultFieldEditDebounce] after the last keystroke, on a timer of its own;
/// the mode flushes them ahead of anything that needs the database to be up to date.
///
/// A person's discrete fields (colour, birth date, transport autonomy, mileage rate, image rights
/// status and date), every sub-list (positions, skills, unavailabilities) are written the moment
/// they change. A photo or a signed release picked is copied into the project: it is read (and a
/// photo reduced), which takes long enough for the sheet to say so, written with its row, then
/// announced to the other devices. A file that cannot be taken is told why and writes nothing.
///
/// **Failing.** A write that fails raises the mode's write error (`OcptResourcesWriteFailedEvent`).
/// A flush that fails answers `failed` and keeps this view's edits pending, the mode showing the
/// error: the next flush writes them again, and the edits of the other views are untouched.
class OcptResourcesPeopleBloc
    extends AbsOcptViewBloc<OcptResourcesPeopleState, OcptResourcesState, OcptResourcesBloc> {
  /// The manager used to access the project currently open.
  final OcptProjectsManager _projectsManager;

  /// The service used to read and write the address book.
  final OcptPeopleService _peopleService;

  /// The manager used to show the native "open" dialog when a photo or a document is added, or null
  /// to resolve it through [globalGetIt] the first time one actually is.
  final FileSelectorManager? _fileSelectorManager;

  /// What reduces a picked picture to the files of a photo.
  final OcptOwnedImageEncoder _encoder;

  /// What reads a picked document.
  final OcptOwnedDocumentReader _documentReader;

  /// The sync manager a new file is announced to, or null for the registered one.
  final OcptSyncManager? _syncManager;

  /// The delay between the last field edit and its autosave write.
  final Duration _fieldEditDebounce;

  /// {@macro open_cine_prod_tools.viewBlocConstructorWithDebounce}
  OcptResourcesPeopleBloc({
    required super.modeBloc,
    OcptProjectsManager? projectsManager,
    OcptPeopleService? peopleService,
    this._fileSelectorManager,
    OcptOwnedImageEncoder? encoder,
    OcptOwnedDocumentReader? documentReader,
    this._syncManager,
    this._fieldEditDebounce = OcptResourcesBloc.defaultFieldEditDebounce,
  }) : _encoder = encoder ?? const OcptOwnedImageEncoder(),
       _documentReader = documentReader ?? const OcptOwnedDocumentReader(),
       _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _peopleService =
           peopleService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).peopleService,
       super(const OcptResourcesPeopleState.init());

  /// Tell whether the project is shared, so that deleting a person erases them on other devices
  /// too.
  Future<bool> isProjectShared() async {
    final managers = AbsGlobalManager.instance?.managers;
    final manager =
        _syncManager ??
        (managers != null && managers.isRegistered<OcptSyncManager>()
            ? managers.get<OcptSyncManager>()
            : null);
    final project = _projectsManager.currentProject;

    return manager != null &&
        project != null &&
        await manager.loadPairedProjectId(project.fileDatabase) != null;
  }

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptResourcesPersonCreationRequestedEvent>(_onPersonCreationRequested);
    on<OcptResourcesPersonDeletionRequestedEvent>(_onPersonDeletionRequested);
    on<OcptResourcesPersonFieldChangedEvent>(_onPersonFieldChanged);
    on<OcptResourcesPeopleFieldEditFlushRequestedEvent>(_onFieldEditFlushRequested);
    on<OcptResourcesPersonColorChangedEvent>(_onPersonColorChanged);
    on<OcptResourcesPersonBirthDateChangedEvent>(_onPersonBirthDateChanged);
    on<OcptResourcesPersonTransportAutonomyChangedEvent>(_onPersonTransportAutonomyChanged);
    on<OcptResourcesPersonImageRightsStatusChangedEvent>(_onPersonImageRightsStatusChanged);
    on<OcptResourcesPersonImageRightsDateChangedEvent>(_onPersonImageRightsDateChanged);
    on<OcptResourcesPersonMileageRateChangedEvent>(_onPersonMileageRateChanged);
    on<OcptResourcesPositionAddedEvent>(_onPositionAdded);
    on<OcptResourcesPositionUpdatedEvent>(_onPositionUpdated);
    on<OcptResourcesPositionRemovedEvent>(_onPositionRemoved);
    on<OcptResourcesSkillAddedEvent>(_onSkillAdded);
    on<OcptResourcesSkillUpdatedEvent>(_onSkillUpdated);
    on<OcptResourcesSkillRemovedEvent>(_onSkillRemoved);
    on<OcptResourcesUnavailabilityAddedEvent>(_onUnavailabilityAdded);
    on<OcptResourcesUnavailabilityUpdatedEvent>(_onUnavailabilityUpdated);
    on<OcptResourcesUnavailabilityRemovedEvent>(_onUnavailabilityRemoved);
    on<OcptResourcesPersonPhotoPickRequestedEvent>(_onPersonPhotoPickRequested);
    on<OcptResourcesPersonPhotoClearedEvent>(_onPersonPhotoCleared);
    on<OcptResourcesImageRightsDocumentPickRequestedEvent>(_onImageRightsDocumentPickRequested);
    on<OcptResourcesImageRightsDocumentClearedEvent>(_onImageRightsDocumentCleared);
    on<OcptResourcesPersonFileImportErrorDismissedEvent>(_onFileImportErrorDismissed);
  }

  /// Write every pending field edit immediately: cancels the debounce timer (a no-op if it already
  /// fired or there was none), writes each one through `OcptPeopleService.updatePerson`, then has
  /// the mode read the catalogue again so every derived aggregate reflects what the database now
  /// says, and only then forgets what it wrote, so what a field shows never falls back to a stale
  /// stored value between the two. A no-op while nothing is pending.
  /// Answers `nothingToWrite` when nothing was pending.
  ///
  /// A write that fails raises the mode's write error and answers `failed`: the edits stay pending
  /// (so do those of every other view) and the snapshot is not read again. A read after a write
  /// that landed which fails only raises the write error: what was written is forgotten. When the
  /// write landed and the `Versions` tab is the one showing, also asks the mode to refresh its
  /// working-copy card.
  ///
  /// Called by the debounce firing, and by the mode ahead of every action that needs the database
  /// to be up to date.
  @override
  Future<OcptPendingWritesStatus> onFlushRequested(
    Emitter<OcptResourcesPeopleState> emitter,
  ) async {
    cancelDebounce();

    final pending = state.pendingFieldEdits;
    if (pending.isEmpty) {
      return OcptPendingWritesStatus.nothingToWrite;
    }

    final project = _projectsManager.currentProject;
    if (project == null) {
      emitter(state.copyWithFieldEditsCleared());
      return OcptPendingWritesStatus.ok;
    }

    final written = await _writeAllPendingFields(database: project.database, pending: pending);
    if (written.isError) {
      return _reportFailedFlush();
    }

    // A read that fails changes nothing here: the write landed, so what was written is forgotten
    // all the same, and the mode has already raised the write error.
    await modeBloc.reload({OcptResourcesReloadScope.snapshot});

    emitter(
      state.copyWithFieldEditsWritten(
        pendingFieldEdits: ocptPendingEditsAfterWrite(
          current: state.pendingFieldEdits,
          written: pending,
        ),
      ),
    );

    // The other of the two moments the working-copy card needs a fresh read for (see
    // `OcptResourcesBloc._onRightDockTabSelected`): a field edit landing while the tab showing it
    // is already open.
    if (modeBloc.state.rightDockTab == OcptResourcesRightDockTab.versions) {
      addToMode(const OcptProjectWorkingCopyRefreshRequestedEvent());
    }

    return OcptPendingWritesStatus.ok;
  }

  /// Write every pending field edit directly to the database, bypassing the debounce timer, the
  /// bloc's own event queue and its state.
  ///
  /// Called by the mode's own `deactivate()` (through the flushers it registered), mirroring
  /// `OcptShotListBloc.flushPendingFieldEdits`: `deactivate()` runs before `dispose()` for every
  /// removal from the tree (a mode switch swaps this whole subtree out, and so does the workspace's
  /// own back navigation), so triggering the write here — rather than dispatching an event, which
  /// would only be processed on a later microtask this widget might not survive to see — is what
  /// guarantees the last [OcptResourcesBloc.defaultFieldEditDebounce] worth of typing isn't lost.
  ///
  /// Unlike [onFlushRequested], this never touches [state]: `emit` may only be called from inside
  /// a registered `on<Event>` handler, and by the time this runs the widget tree that would show a
  /// fresh state is already gone anyway. A failure is logged by the service that failed, and
  /// leaves the edits to be written again by the next flush.
  @override
  Future<void> flushPendingWritesWithoutState() async {
    cancelDebounce();

    final pending = state.pendingFieldEdits;
    if (pending.isEmpty) {
      return;
    }

    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final _ = await flushEditsWithoutState(
      pending,
      (edits) => _writeAllPendingFields(database: project.database, pending: edits),
    );
  }

  /// Create a new, blank person at the end of the address book, read the catalogue again and select
  /// the new person.
  ///
  /// The freshly created person is immediately given an avatar colour derived from their rank in
  /// the address book — `peopleCount` read *before* the insert, so the first person is 0, the
  /// second 1, and so on — rather than being left at `people.colorIndex`'s own table default of 0,
  /// which would otherwise make every new person share the same avatar tint.
  /// `OcptPerson.colorIndex` is read back through `ocptCoverageColorAt` wherever a person's avatar
  /// is painted (`OcptPeopleList`, `OcptPersonSheet`), the same way a shot's colour is derived from
  /// its rank within its sequence.
  ///
  /// Writes whatever is pending first, so adding a person right after typing never loses it.
  Future<void> _onPersonCreationRequested(
    OcptResourcesPersonCreationRequestedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) async {
    if (!await modeBloc.flushAllPendingWrites()) {
      return;
    }

    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final rank = modeBloc.state.peopleCount;
    final created = await _peopleService.createPerson(database: project.database);
    if (created.isError) {
      addToMode(const OcptResourcesWriteFailedEvent());
      return;
    }

    // The write was refused (a version is being previewed read-only); the shell already
    // withholds the button that dispatches this event, so this is only ever a race.
    final personId = created.value;
    if (personId == null) {
      return;
    }

    final coloured = await _peopleService.updatePerson(
      database: project.database,
      personId: personId,
      colorIndex: Value(rank),
    );
    if (coloured.isError) {
      addToMode(const OcptResourcesWriteFailedEvent());
      return;
    }

    if (await modeBloc.reload({OcptResourcesReloadScope.snapshot})) {
      await addToModeAndWait(
        OcptResourcesRecordCreatedEvent(tab: OcptResourcesTab.people, recordId: personId),
      );
    }
  }

  /// Erase person `event.personId`, clearing the selection when it was the selected person, and
  /// dropping any pending field edit that still targeted it (the person it would have written to
  /// no longer holds any personal data).
  Future<void> _onPersonDeletionRequested(
    OcptResourcesPersonDeletionRequestedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    if (_pendingWithoutPerson(event.personId).isEmpty) {
      cancelDebounce();
    }

    final erased = await _peopleService.deletePerson(
      database: project.database,
      personId: event.personId,
    );
    if (erased.isError) {
      addToMode(const OcptResourcesWriteFailedEvent());
      return;
    }

    // Their files go now; what the disk refuses goes at the next opening.
    unawaited(_projectsManager.sweepErasedFiles());

    if (await modeBloc.reload({OcptResourcesReloadScope.snapshot})) {
      emitter(state.copyWithPersonErased(pendingFieldEdits: _pendingWithoutPerson(event.personId)));
      await addToModeAndWait(
        OcptResourcesRecordDroppedEvent(tab: OcptResourcesTab.people, recordId: event.personId),
      );
    }
  }

  /// Get the pending field edits of this bloc without those that target person [personId].
  Map<(String, OcptPersonField), String> _pendingWithoutPerson(String personId) =>
      Map<(String, OcptPersonField), String>.of(state.pendingFieldEdits)
        ..removeWhere((key, _) => key.$1 == personId);

  /// Record the raw text just typed into `event.field` of person `event.personId` as a pending
  /// edit, visible immediately, and (re)starts the field-edit debounce that eventually writes it.
  Future<void> _onPersonFieldChanged(
    OcptResourcesPersonFieldChangedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) async {
    // A presence or a commute is typed as text but stored as a number, which is what its base is.
    rememberEditBase(
      (event.personId, event.field),
      table: 'people',
      rowId: event.personId,
      column: event.field.name,
      stored: () => _storedValue(
        modeBloc.state.people.firstWhereOrNull((person) => person.id == event.personId),
        event.field,
      ),
    );
    final pending = Map<(String, OcptPersonField), String>.of(state.pendingFieldEdits)
      ..[(event.personId, event.field)] = event.rawValue;
    emitter(state.copyWithFieldEditTyped(pendingFieldEdits: pending));

    restartDebounce(_fieldEditDebounce, const OcptResourcesPeopleFieldEditFlushRequestedEvent());
  }

  /// Write every pending field edit once the field-edit debounce timer fires.
  Future<void> _onFieldEditFlushRequested(
    OcptResourcesPeopleFieldEditFlushRequestedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) async {
    await onFlushRequested(emitter);
  }

  /// Raise the mode's write error for a flush whose write failed, and answer that it failed: the
  /// edits this view holds stay pending, to be written again by the next flush.
  OcptPendingWritesStatus _reportFailedFlush() {
    addToMode(const OcptResourcesWriteFailedEvent());
    return OcptPendingWritesStatus.failed;
  }

  /// Write a discrete change to the address book through [action], a service call that answers an
  /// outcome, and have the mode read the catalogue again, so every derived aggregate (a person's
  /// positions summary, the status bar's counts) reflects what the database now says. A no-op while
  /// no project is open; a failed outcome raises the mode's write error and reads nothing.
  Future<void> _writeCatalogueChange({
    required Future<OcptDatabaseOutcome> Function(OcptOpenProjectModel project) action,
    OcptEditBases editBases = const {},
  }) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final written = await writeImmediately(
      () => ocptRunWithEditBases(editBases, () => action(project)),
    );
    if (written.isError) {
      addToMode(const OcptResourcesWriteFailedEvent());
      return;
    }

    await modeBloc.reload({OcptResourcesReloadScope.snapshot});
  }

  /// Set person `event.personId`'s avatar colour index, written immediately.
  Future<void> _onPersonColorChanged(
    OcptResourcesPersonColorChangedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) => _writeCatalogueChange(
    action: (project) => _peopleService.updatePerson(
      database: project.database,
      personId: event.personId,
      colorIndex: Value(event.colorIndex),
    ),
  );

  /// Set person `event.personId`'s date of birth, written immediately.
  Future<void> _onPersonBirthDateChanged(
    OcptResourcesPersonBirthDateChangedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) => _writeCatalogueChange(
    action: (project) => _peopleService.updatePerson(
      database: project.database,
      personId: event.personId,
      birthDate: Value(event.date),
    ),
  );

  /// Set whether person `event.personId` can travel to set on their own, written immediately.
  Future<void> _onPersonTransportAutonomyChanged(
    OcptResourcesPersonTransportAutonomyChangedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) => _writeCatalogueChange(
    action: (project) => _peopleService.updatePerson(
      database: project.database,
      personId: event.personId,
      isTransportAutonomous: Value(event.isTransportAutonomous),
    ),
  );

  /// Set person `event.personId`'s image rights status, written immediately.
  Future<void> _onPersonImageRightsStatusChanged(
    OcptResourcesPersonImageRightsStatusChangedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) => _writeCatalogueChange(
    action: (project) => _peopleService.updatePerson(
      database: project.database,
      personId: event.personId,
      imageRightsStatus: Value(event.status),
    ),
  );

  /// Set the date person `event.personId`'s image rights status last changed, written
  /// immediately.
  Future<void> _onPersonImageRightsDateChanged(
    OcptResourcesPersonImageRightsDateChangedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) => _writeCatalogueChange(
    action: (project) => _peopleService.updatePerson(
      database: project.database,
      personId: event.personId,
      imageRightsDate: Value(event.date),
    ),
  );

  /// Set person `event.personId`'s mileage rate, written immediately.
  Future<void> _onPersonMileageRateChanged(
    OcptResourcesPersonMileageRateChangedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) => _writeCatalogueChange(
    action: (project) => _peopleService.updatePerson(
      database: project.database,
      personId: event.personId,
      mileageRateId: Value(event.mileageRateId),
    ),
  );

  /// Add a crew position assignment to person `event.personId`, written immediately.
  Future<void> _onPositionAdded(
    OcptResourcesPositionAddedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) => _writeCatalogueChange(
    action: (project) async {
      final added = await _peopleService.addPosition(
        database: project.database,
        personId: event.personId,
        positionId: event.positionId,
        customLabel: event.customLabel,
      );

      return OcptDatabaseOutcome(status: added.status, extraInfo: added.extraInfo);
    },
  );

  /// Update position assignment `event.id`, written immediately.
  Future<void> _onPositionUpdated(
    OcptResourcesPositionUpdatedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) => _writeCatalogueChange(
    editBases: {('person_positions', event.id): event.bases},
    action: (project) => _peopleService.updatePosition(
      database: project.database,
      id: event.id,
      positionId: Value(event.positionId),
      customLabel: Value(event.customLabel),
    ),
  );

  /// Remove position assignment `event.id`, written immediately.
  Future<void> _onPositionRemoved(
    OcptResourcesPositionRemovedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) => _writeCatalogueChange(
    action: (project) => _peopleService.removePosition(database: project.database, id: event.id),
  );

  /// Add a skill to person `event.personId`, written immediately.
  Future<void> _onSkillAdded(
    OcptResourcesSkillAddedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) => _writeCatalogueChange(
    action: (project) async {
      final added = await _peopleService.addSkill(
        database: project.database,
        personId: event.personId,
        label: event.label,
      );

      return OcptDatabaseOutcome(status: added.status, extraInfo: added.extraInfo);
    },
  );

  /// Update skill `event.id`'s label, written immediately.
  Future<void> _onSkillUpdated(
    OcptResourcesSkillUpdatedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) => _writeCatalogueChange(
    action: (project) =>
        _peopleService.updateSkill(database: project.database, id: event.id, label: event.label),
  );

  /// Remove skill `event.id`, written immediately.
  Future<void> _onSkillRemoved(
    OcptResourcesSkillRemovedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) => _writeCatalogueChange(
    action: (project) => _peopleService.removeSkill(database: project.database, id: event.id),
  );

  /// Add an unavailability to person `event.personId`, written immediately.
  Future<void> _onUnavailabilityAdded(
    OcptResourcesUnavailabilityAddedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) => _writeCatalogueChange(
    action: (project) async {
      final added = await _peopleService.addUnavailability(
        database: project.database,
        personId: event.personId,
        startDate: event.startDate,
        endDate: event.endDate,
        slot: event.slot,
        startMinute: event.startMinute,
        endMinute: event.endMinute,
        reason: event.reason,
      );

      return OcptDatabaseOutcome(status: added.status, extraInfo: added.extraInfo);
    },
  );

  /// Update unavailability `event.id`, written immediately.
  Future<void> _onUnavailabilityUpdated(
    OcptResourcesUnavailabilityUpdatedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) => _writeCatalogueChange(
    editBases: {('person_unavailabilities', event.id): event.bases},
    action: (project) => _peopleService.updateUnavailability(
      database: project.database,
      id: event.id,
      startDate: Value(event.startDate),
      endDate: Value(event.endDate),
      slot: Value(event.slot),
      startMinute: Value(event.startMinute),
      endMinute: Value(event.endMinute),
      reason: Value(event.reason),
    ),
  );

  /// Remove unavailability `event.id`, written immediately.
  Future<void> _onUnavailabilityRemoved(
    OcptResourcesUnavailabilityRemovedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) => _writeCatalogueChange(
    action: (project) =>
        _peopleService.removeUnavailability(database: project.database, id: event.id),
  );

  /// Ask for a picture through the native picker and make it person `event.personId`'s photo,
  /// copied into the project. A cancelled dialog, or a picture that cannot be read, leaves the
  /// photo they have alone. Nothing is picked for a photo already being added.
  Future<void> _onPersonPhotoPickRequested(
    OcptResourcesPersonPhotoPickRequestedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) async {
    final personId = event.personId;
    final project = _projectsManager.currentProject;
    if (project == null || state.importingPhotoPersonIds.contains(personId)) {
      return;
    }

    // What the user saw when asking: the photo another device may change meanwhile.
    final editBases = _basesOfPerson(personId, {'photoAssetId': (person) => person.photoAssetId});
    final file = await ocptPickFile(
      fileSelectorManager: _fileSelectorManager,
      allowedExtensions: ocptImageFileExtensions,
      label: event.fileTypeLabel,
      isExtensionChecked: false,
    );
    if (file == null || state.importingPhotoPersonIds.contains(personId)) {
      return;
    }

    emitter(state.copyWithPhotoImport(personId: personId, isImporting: true));
    final read = await ocptReadPickedPhoto(file, encoder: _encoder);
    final image = read.image;
    if (image != null) {
      await _addPersonFile(
        project: project,
        editBases: editBases,
        action: () => _peopleService.setPersonPhoto(
          database: project.database,
          personId: personId,
          projectFilePath: project.path,
          image: image,
          label: file.name,
        ),
      );
    }

    // One emit, so that what listens for an error sees it once.
    emitter(
      state
          .copyWithPhotoImport(personId: personId, isImporting: false)
          .copyWithImportError(_errorIfOpen(project, read.error)),
    );
  }

  /// Drop person `event.personId`'s reference to their photo, written immediately.
  Future<void> _onPersonPhotoCleared(
    OcptResourcesPersonPhotoClearedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) => _writeCatalogueChange(
    editBases: _basesOfPerson(event.personId, {'photoAssetId': (person) => person.photoAssetId}),
    action: (project) =>
        _peopleService.clearPersonPhoto(database: project.database, personId: event.personId),
  );

  /// Ask for person `event.personId`'s signed image rights release through the native picker and
  /// copy the file picked into the project. A cancelled dialog, or a file that cannot be taken,
  /// leaves the document they have alone, and neither outcome touches `imageRightsStatus`.
  Future<void> _onImageRightsDocumentPickRequested(
    OcptResourcesImageRightsDocumentPickRequestedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) async {
    final personId = event.personId;
    final project = _projectsManager.currentProject;
    if (project == null || state.importingDocumentPersonIds.contains(personId)) {
      return;
    }

    final editBases = _basesOfPerson(personId, {
      'imageRightsAssetId': (person) => person.imageRightsAssetId,
    });
    final file = await ocptPickFile(
      fileSelectorManager: _fileSelectorManager,
      allowedExtensions: ocptDocumentFileExtensions,
      label: event.fileTypeLabel,
      isExtensionChecked: false,
    );
    if (file == null || state.importingDocumentPersonIds.contains(personId)) {
      return;
    }

    emitter(state.copyWithDocumentImport(personId: personId, isImporting: true));
    final read = await ocptReadPickedDocument(file, reader: _documentReader);
    final document = read.document;
    if (document != null) {
      await _addPersonFile(
        project: project,
        editBases: editBases,
        action: () => _peopleService.setImageRightsDocument(
          database: project.database,
          personId: personId,
          projectFilePath: project.path,
          document: document,
        ),
      );
    }

    emitter(
      state
          .copyWithDocumentImport(personId: personId, isImporting: false)
          .copyWithImportError(_errorIfOpen(project, read.error)),
    );
  }

  /// Write through [action] a file read for [project], unless the project is no longer the one
  /// open (reading takes long enough to close it, or to start previewing one of its versions),
  /// then announce it to the other devices and have the mode read the catalogue again.
  Future<void> _addPersonFile({
    required OcptOpenProjectModel project,
    required OcptEditBases editBases,
    required Future<OcptDatabaseResult<String>> Function() action,
  }) async {
    if (!_isStillOpen(project)) {
      return;
    }

    String? assetId;
    final written = await writeImmediately(
      () => ocptRunWithEditBases(editBases, () async {
        final added = await action();
        assetId = added.value;

        return OcptDatabaseOutcome(status: added.status, extraInfo: added.extraInfo);
      }),
    );
    if (written.isError) {
      addToMode(const OcptResourcesWriteFailedEvent());
      return;
    }

    final newAssetId = assetId;
    if (newAssetId == null) {
      return;
    }
    ocptAnnounceAssetAdded(newAssetId, syncManager: _syncManager);

    if (!isClosing && !modeBloc.isClosing) {
      await modeBloc.reload({OcptResourcesReloadScope.snapshot});
    }
    // Left meanwhile: the mode that opened since may have read before the write landed.
    if (isClosing || modeBloc.isClosing) {
      ocptAnnouncePictureRows(const {'people'}, syncManager: _syncManager);
    }
  }

  /// Tell whether [project] is still the one open, its database included.
  bool _isStillOpen(OcptOpenProjectModel project) =>
      identical(_projectsManager.currentProject?.database, project.database);

  /// Get [error] while [project] is still the one open, else that it no longer is: nothing was
  /// added, which is to be said should the view still be on screen.
  OcptOwnedFileImportError? _errorIfOpen(
    OcptOpenProjectModel project,
    OcptOwnedFileImportError? error,
  ) => _isStillOpen(project) ? error : OcptOwnedFileImportError.projectNotOpen;

  /// Forget the reason a picked file was not added, once it was shown.
  Future<void> _onFileImportErrorDismissed(
    OcptResourcesPersonFileImportErrorDismissedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) async {
    emitter(state.copyWithImportErrorDismissed());
  }

  /// Drop person `event.personId`'s reference to their signed image rights release, written
  /// immediately.
  Future<void> _onImageRightsDocumentCleared(
    OcptResourcesImageRightsDocumentClearedEvent event,
    Emitter<OcptResourcesPeopleState> emitter,
  ) => _writeCatalogueChange(
    editBases: _basesOfPerson(event.personId, {
      'imageRightsAssetId': (person) => person.imageRightsAssetId,
    }),
    action: (project) => _peopleService.clearImageRightsDocument(
      database: project.database,
      personId: event.personId,
    ),
  );

  /// Write every entry of [pending] through [_writeField].
  ///
  /// Stops at the first write that fails and answers its failure; the entries after it are not
  /// written.
  @useResult
  Future<OcptDatabaseOutcome> _writeAllPendingFields({
    required OcptProjectDatabase database,
    required Map<(String, OcptPersonField), String> pending,
  }) => writeEachEdit<(String, OcptPersonField), String>(pending, (key, value) {
    final (personId, field) = key;

    return _writeField(database: database, personId: personId, field: field, rawValue: value);
  });

  /// Write a single field edit through `OcptPeopleService.updatePerson`, translating [field] into
  /// the matching named argument (see `OcptPersonField`'s own doc comment for the mapping).
  @useResult
  Future<OcptDatabaseOutcome> _writeField({
    required OcptProjectDatabase database,
    required String personId,
    required OcptPersonField field,
    required String rawValue,
  }) async {
    switch (field) {
      case OcptPersonField.firstName:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          firstName: Value(rawValue),
        );
      case OcptPersonField.lastName:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          lastName: Value(rawValue),
        );
      case OcptPersonField.email:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          email: Value(rawValue),
        );
      case OcptPersonField.phone:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          phone: Value(rawValue),
        );
      case OcptPersonField.addressLine1:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          addressLine1: Value(rawValue),
        );
      case OcptPersonField.addressLine2:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          addressLine2: Value(rawValue),
        );
      case OcptPersonField.postalCode:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          postalCode: Value(rawValue),
        );
      case OcptPersonField.city:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          city: Value(rawValue),
        );
      case OcptPersonField.region:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          region: Value(rawValue),
        );
      case OcptPersonField.country:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          country: Value(rawValue),
        );
      case OcptPersonField.minorNotes:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          minorNotes: Value(rawValue),
        );
      case OcptPersonField.maxDailyPresenceMinutes:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          maxDailyPresenceMinutes: Value(ocptMaxDailyPresenceMinutesOf(rawValue)),
        );
      case OcptPersonField.commuteKmMilli:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          commuteKmMilli: Value(ocptBudgetQuantityMilliOf(rawValue)),
        );
      case OcptPersonField.accommodationNotes:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          accommodationNotes: Value(rawValue),
        );
      case OcptPersonField.travelNotes:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          travelNotes: Value(rawValue),
        );
      case OcptPersonField.dietaryNotes:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          dietaryNotes: Value(rawValue),
        );
      case OcptPersonField.allergies:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          allergies: Value(rawValue),
        );
      case OcptPersonField.measurementHeight:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          measurementHeight: Value(rawValue),
        );
      case OcptPersonField.measurementChest:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          measurementChest: Value(rawValue),
        );
      case OcptPersonField.measurementWaist:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          measurementWaist: Value(rawValue),
        );
      case OcptPersonField.measurementHips:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          measurementHips: Value(rawValue),
        );
      case OcptPersonField.sizeTop:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          sizeTop: Value(rawValue),
        );
      case OcptPersonField.sizeBottom:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          sizeBottom: Value(rawValue),
        );
      case OcptPersonField.sizeShoes:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          sizeShoes: Value(rawValue),
        );
      case OcptPersonField.hmcNotes:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          hmcNotes: Value(rawValue),
        );
      case OcptPersonField.notes:
        return _peopleService.updatePerson(
          database: database,
          personId: personId,
          notes: Value(rawValue),
        );
    }
  }

  /// Get the bases of the columns [columns] of person [personId] as the mode shows them: what a
  /// document is chosen over, and what a peer may have written over since.
  OcptEditBases _basesOfPerson(
    String personId,
    Map<String, Object? Function(OcptPerson person)> columns,
  ) {
    final person = modeBloc.state.people.firstWhereOrNull((person) => person.id == personId);

    return {
      if (person != null)
        ('people', personId): {for (final entry in columns.entries) entry.key: entry.value(person)},
    };
  }

  /// Get the value [person] holds for [field]: the text, or the number of the two fields that are
  /// numbers; null for a person the data no longer has.
  static Object? _storedValue(OcptPerson? person, OcptPersonField field) => switch (field) {
    _ when person == null => null,
    OcptPersonField.firstName => person.firstName,
    OcptPersonField.lastName => person.lastName,
    OcptPersonField.email => person.email,
    OcptPersonField.phone => person.phone,
    OcptPersonField.addressLine1 => person.addressLine1,
    OcptPersonField.addressLine2 => person.addressLine2,
    OcptPersonField.postalCode => person.postalCode,
    OcptPersonField.city => person.city,
    OcptPersonField.region => person.region,
    OcptPersonField.country => person.country,
    OcptPersonField.minorNotes => person.minorNotes,
    OcptPersonField.maxDailyPresenceMinutes => person.maxDailyPresenceMinutes,
    OcptPersonField.commuteKmMilli => person.commuteKmMilli,
    OcptPersonField.accommodationNotes => person.accommodationNotes,
    OcptPersonField.travelNotes => person.travelNotes,
    OcptPersonField.dietaryNotes => person.dietaryNotes,
    OcptPersonField.allergies => person.allergies,
    OcptPersonField.measurementHeight => person.measurementHeight,
    OcptPersonField.measurementChest => person.measurementChest,
    OcptPersonField.measurementWaist => person.measurementWaist,
    OcptPersonField.measurementHips => person.measurementHips,
    OcptPersonField.sizeTop => person.sizeTop,
    OcptPersonField.sizeBottom => person.sizeBottom,
    OcptPersonField.sizeShoes => person.sizeShoes,
    OcptPersonField.hmcNotes => person.hmcNotes,
    OcptPersonField.notes => person.notes,
  };
}
