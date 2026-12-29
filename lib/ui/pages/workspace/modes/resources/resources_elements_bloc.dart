// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart' show useResult;
import 'package:open_cine_prod_tools/constants/ocpt_asset_file_types.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_cost_amount.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_edit_bases.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_pending_edits.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_editable_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_tracking_flag.dart';
import 'package:open_cine_prod_tools/types/ocpt_owned_file_import_error.dart';
import 'package:open_cine_prod_tools/types/ocpt_pending_writes_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_tab.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_announce_asset_added.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_announce_picture_rows.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_picked_owned_file.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_project_versions_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_elements_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_state.dart';

/// This is the bloc class for the resources mode's elements tab: the element sheet, its scene
/// links and the role links the role sheet adds.
///
/// The catalogue is the mode's data, in `OcptResourcesState.snapshot`, and which element is
/// selected is the mode's too. This bloc owns what the element sheet does with them: every write
/// (the service, then `await modeBloc.reload(…)` for the snapshot, and only then the selection of
/// the element it created) and the edits typed into the element's free-text fields and not yet
/// written ([OcptResourcesElementsState.pendingElementFieldEdits]), which it writes
/// [OcptResourcesBloc.defaultFieldEditDebounce] after the last keystroke, on a timer of its own;
/// the mode flushes them ahead of anything that needs the database to be up to date.
///
/// An element's category, provenance, owner, bringer, tracking flags, return, photo, scene links
/// and role links are written the moment they change. The role links are written here although the
/// role sheet is where they are added: the row is a link onto an element, written by
/// `OcptElementsService`, and the sheets only ever read it back. A photo is picked
/// through a native dialog, read, and copied into the project.
///
/// **Failing.** A write that fails raises the mode's write error (`OcptResourcesWriteFailedEvent`).
/// A flush that fails answers `failed` and keeps this view's edits pending, the mode showing the
/// error: the next flush writes them again, and the edits of the other views are untouched.
class OcptResourcesElementsBloc
    extends AbsOcptViewBloc<OcptResourcesElementsState, OcptResourcesState, OcptResourcesBloc> {
  /// The manager used to access the project currently open.
  final OcptProjectsManager _projectsManager;

  /// The service used to read, and write, the physical elements catalogue.
  final OcptElementsService _elementsService;

  /// The manager used to show the native "open" dialog when a photo is added, or null to
  /// resolve it through [globalGetIt] the first time one actually is.
  final FileSelectorManager? _fileSelectorManager;

  /// What reduces the picture picked for a photo.
  final OcptOwnedImageEncoder _encoder;

  /// What the files of a new asset are sent through, or null for the registered sync manager.
  final OcptSyncManager? _syncManager;

  /// The delay between the last field edit and its autosave write.
  final Duration _fieldEditDebounce;

  /// {@macro open_cine_prod_tools.viewBlocConstructorWithDebounce}
  OcptResourcesElementsBloc({
    required super.modeBloc,
    OcptProjectsManager? projectsManager,
    OcptElementsService? elementsService,
    this._fileSelectorManager,
    OcptOwnedImageEncoder? encoder,
    this._syncManager,
    this._fieldEditDebounce = OcptResourcesBloc.defaultFieldEditDebounce,
  }) : _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _elementsService =
           elementsService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).elementsService,
       _encoder = encoder ?? const OcptOwnedImageEncoder(),
       super(const OcptResourcesElementsState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptResourcesElementCreationRequestedEvent>(_onElementCreationRequested);
    on<OcptResourcesElementDeletionRequestedEvent>(_onElementDeletionRequested);
    on<OcptResourcesElementFieldChangedEvent>(_onElementFieldChanged);
    on<OcptResourcesElementsFieldEditFlushRequestedEvent>(_onFieldEditFlushRequested);
    on<OcptResourcesElementCategoryChangedEvent>(_onElementCategoryChanged);
    on<OcptResourcesElementSourceKindChangedEvent>(_onElementSourceKindChanged);
    on<OcptResourcesElementOwnerChangedEvent>(_onElementOwnerChanged);
    on<OcptResourcesElementBringerChangedEvent>(_onElementBringerChanged);
    on<OcptResourcesElementTrackingFlagChangedEvent>(_onElementTrackingFlagChanged);
    on<OcptResourcesElementReturnChangedEvent>(_onElementReturnChanged);
    on<OcptResourcesSceneAssignedToElementEvent>(_onSceneAssignedToElement);
    on<OcptResourcesSceneElementUpdatedEvent>(_onSceneElementUpdated);
    on<OcptResourcesSceneElementRemovedEvent>(_onSceneElementRemoved);
    on<OcptResourcesElementLinkedToRoleEvent>(_onElementLinkedToRole);
    on<OcptResourcesRoleElementUpdatedEvent>(_onRoleElementUpdated);
    on<OcptResourcesRoleElementRemovedEvent>(_onRoleElementRemoved);
    on<OcptResourcesElementPhotoPickRequestedEvent>(_onElementPhotoPickRequested);
    on<OcptResourcesElementPhotoClearedEvent>(_onElementPhotoCleared);
    on<OcptResourcesElementFileImportErrorDismissedEvent>(_onFileImportErrorDismissed);
  }

  /// Write every pending field edit immediately: cancels the debounce timer (a no-op if it already
  /// fired or there was none), writes each one through `OcptElementsService.updateElement`, then
  /// has the mode read the catalogue again so every derived aggregate reflects what the database
  /// now says, and only then forgets what it wrote, so what a field shows never falls back to a
  /// stale stored value between the two. A no-op while nothing is pending.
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
    Emitter<OcptResourcesElementsState> emitter,
  ) async {
    cancelDebounce();

    final pending = state.pendingElementFieldEdits;
    if (pending.isEmpty) {
      return OcptPendingWritesStatus.nothingToWrite;
    }

    final project = _projectsManager.currentProject;
    if (project == null) {
      emitter(state.copyWithFieldEditsCleared());
      return OcptPendingWritesStatus.ok;
    }

    final written = await _writeAllPendingElementFields(
      database: project.database,
      pending: pending,
    );
    if (written.isError) {
      return _reportFailedFlush();
    }

    // A read that fails changes nothing here: the write landed, so what was written is forgotten
    // all the same, and the mode has already raised the write error.
    await modeBloc.reload({OcptResourcesReloadScope.snapshot});

    emitter(
      state.copyWithFieldEditsWritten(
        pendingElementFieldEdits: ocptPendingEditsAfterWrite(
          current: state.pendingElementFieldEdits,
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
  /// fresh state is already gone anyway. A failure is logged by the service that
  /// failed, and leaves the edits to be written again by the next flush.
  @override
  Future<void> flushPendingWritesWithoutState() async {
    cancelDebounce();

    final pending = state.pendingElementFieldEdits;
    if (pending.isEmpty) {
      return;
    }

    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final _ = await flushEditsWithoutState(
      pending,
      (edits) => _writeAllPendingElementFields(database: project.database, pending: edits),
    );
  }

  /// Create a new, blank element of `event.category` at the end of the catalogue, read the
  /// catalogue again and select the new element so it can be named straight away.
  ///
  /// Unlike a person or a location, it is given no colour of its own: an element is told apart in a
  /// list by the category heading it sits under and by its code, and the palette is what a person,
  /// a location and a shot already share.
  ///
  /// Writes whatever is pending first, so adding an element right after typing never loses it.
  Future<void> _onElementCreationRequested(
    OcptResourcesElementCreationRequestedEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) async {
    if (!await modeBloc.flushAllPendingWrites()) {
      return;
    }

    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    final created = await _elementsService.createElement(
      database: project.database,
      name: "",
      category: event.category,
      sourceKind: OcptElementSourceKind.owned,
    );
    if (created.isError) {
      addToMode(const OcptResourcesWriteFailedEvent());
      return;
    }

    // The write was refused (a version is being previewed read-only); the shell already
    // withholds the button that dispatches this event, so this is only ever a race.
    final elementId = created.value;
    if (elementId != null) {
      if (await modeBloc.reload({OcptResourcesReloadScope.snapshot})) {
        await addToModeAndWait(
          OcptResourcesRecordCreatedEvent(tab: OcptResourcesTab.elements, recordId: elementId),
        );
      }
    }
  }

  /// Delete element `event.elementId`, clearing the selection when it was the selected one, and
  /// dropping any pending field edit that still targeted it.
  Future<void> _onElementDeletionRequested(
    OcptResourcesElementDeletionRequestedEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return;
    }

    if (_pendingWithoutElement(event.elementId).isEmpty) {
      cancelDebounce();
    }

    final deleted = await _elementsService.deleteElement(
      database: project.database,
      elementId: event.elementId,
    );
    if (deleted.isError) {
      addToMode(const OcptResourcesWriteFailedEvent());
      return;
    }

    if (await modeBloc.reload({OcptResourcesReloadScope.snapshot})) {
      emitter(
        state.copyWithElementDeleted(
          pendingElementFieldEdits: _pendingWithoutElement(event.elementId),
        ),
      );
      await addToModeAndWait(
        OcptResourcesRecordDroppedEvent(tab: OcptResourcesTab.elements, recordId: event.elementId),
      );
    }
  }

  /// Get the pending element field edits of this bloc without those that target element
  /// [elementId].
  Map<(String, OcptElementField), String> _pendingWithoutElement(String elementId) =>
      Map<(String, OcptElementField), String>.of(state.pendingElementFieldEdits)
        ..removeWhere((key, _) => key.$1 == elementId);

  /// Record the raw text just typed into `event.field` of element `event.elementId` as a pending
  /// edit, visible immediately, and (re)starts the field-edit debounce that eventually writes it.
  Future<void> _onElementFieldChanged(
    OcptResourcesElementFieldChangedEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) async {
    // A cost is typed as text but stored as a number of cents, which is what its base is.
    rememberEditBase(
      (event.elementId, event.field),
      table: 'elements',
      rowId: event.elementId,
      column: event.field.name,
      stored: () {
        final element = modeBloc.state.elements.firstWhereOrNull(
          (element) => element.id == event.elementId,
        );

        return switch (event.field) {
          _ when element == null => null,
          OcptElementField.name => element.name,
          OcptElementField.subCategory => element.subCategory,
          OcptElementField.quantity => element.quantity,
          OcptElementField.ownerNotes => element.ownerNotes,
          OcptElementField.storageNotes => element.storageNotes,
          OcptElementField.cost => element.cost,
          OcptElementField.purposeNotes => element.purposeNotes,
          OcptElementField.notes => element.notes,
        };
      },
    );
    final pending = Map<(String, OcptElementField), String>.of(state.pendingElementFieldEdits)
      ..[(event.elementId, event.field)] = event.rawValue;
    emitter(state.copyWithFieldEditTyped(pendingElementFieldEdits: pending));

    restartDebounce(_fieldEditDebounce, const OcptResourcesElementsFieldEditFlushRequestedEvent());
  }

  /// Write every pending field edit once the field-edit debounce timer fires.
  Future<void> _onFieldEditFlushRequested(
    OcptResourcesElementsFieldEditFlushRequestedEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) async {
    await onFlushRequested(emitter);
  }

  /// Raise the mode's write error for a flush whose write failed, and answer that it failed: the
  /// edits this view holds stay pending, to be written again by the next flush.
  OcptPendingWritesStatus _reportFailedFlush() {
    addToMode(const OcptResourcesWriteFailedEvent());
    return OcptPendingWritesStatus.failed;
  }

  /// Write a discrete change to the elements catalogue through [action] and have the mode read the
  /// catalogue again, so every derived aggregate (the roles an element concerns, the status bar's
  /// counts) reflects what the database now says. A no-op while no project is open; a failure
  /// [action] answers raises the mode's write error and reads nothing.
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

  /// Get what a write that answered [result] answers once it is read as an outcome.
  @useResult
  OcptDatabaseOutcome _outcomeOf(OcptDatabaseResult<Object> result) =>
      OcptDatabaseOutcome(status: result.status, extraInfo: result.extraInfo);

  /// Set element `event.elementId`'s category, written immediately.
  Future<void> _onElementCategoryChanged(
    OcptResourcesElementCategoryChangedEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) async {
    await _writeCatalogueChange(
      editBases: _basesOfElement(event.elementId, {'category': (element) => element.category}),
      action: (project) => _elementsService.updateElement(
        database: project.database,
        elementId: event.elementId,
        category: Value(event.category),
      ),
    );
  }

  /// Set where element `event.elementId` comes from, written immediately.
  Future<void> _onElementSourceKindChanged(
    OcptResourcesElementSourceKindChangedEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) => _writeCatalogueChange(
    editBases: _basesOfElement(event.elementId, {'sourceKind': (element) => element.sourceKind}),
    action: (project) => _elementsService.updateElement(
      database: project.database,
      elementId: event.elementId,
      sourceKind: Value(event.sourceKind),
    ),
  );

  /// Set who owns element `event.elementId`, written immediately.
  Future<void> _onElementOwnerChanged(
    OcptResourcesElementOwnerChangedEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) => _writeCatalogueChange(
    editBases: _basesOfElement(event.elementId, {
      'ownerPersonId': (element) => element.ownerPersonId,
    }),
    action: (project) => _elementsService.updateElement(
      database: project.database,
      elementId: event.elementId,
      ownerPersonId: Value(event.personId),
    ),
  );

  /// Set who brings element `event.elementId` to set, written immediately.
  Future<void> _onElementBringerChanged(
    OcptResourcesElementBringerChangedEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) => _writeCatalogueChange(
    editBases: _basesOfElement(event.elementId, {
      'broughtByPersonId': (element) => element.broughtByPersonId,
    }),
    action: (project) => _elementsService.updateElement(
      database: project.database,
      elementId: event.elementId,
      broughtByPersonId: Value(event.personId),
    ),
  );

  /// Tick or untick one of element `event.elementId`'s three tracking flags, written immediately.
  Future<void> _onElementTrackingFlagChanged(
    OcptResourcesElementTrackingFlagChangedEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) => _writeCatalogueChange(
    editBases: _basesOfElement(event.elementId, {
      switch (event.flag) {
        OcptElementTrackingFlag.secured => 'isSecured',
        OcptElementTrackingFlag.readyForShoot => 'isReadyForShoot',
        OcptElementTrackingFlag.returned => 'isReturned',
      }: (element) => switch (event.flag) {
        OcptElementTrackingFlag.secured => element.isSecured,
        OcptElementTrackingFlag.readyForShoot => element.isReadyForShoot,
        OcptElementTrackingFlag.returned => element.isReturned,
      },
    }),
    action: (project) => _elementsService.updateElement(
      database: project.database,
      elementId: event.elementId,
      isSecured: event.flag == OcptElementTrackingFlag.secured
          ? Value(event.value)
          : const Value.absent(),
      isReadyForShoot: event.flag == OcptElementTrackingFlag.readyForShoot
          ? Value(event.value)
          : const Value.absent(),
      isReturned: event.flag == OcptElementTrackingFlag.returned
          ? Value(event.value)
          : const Value.absent(),
    ),
  );

  /// Write when element `event.elementId` goes back, both columns at once, immediately. No day
  /// means no time either.
  Future<void> _onElementReturnChanged(
    OcptResourcesElementReturnChangedEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) => _writeCatalogueChange(
    editBases: {('elements', event.elementId): event.bases},
    action: (project) => _elementsService.updateElement(
      database: project.database,
      elementId: event.elementId,
      returnDate: Value(event.date),
      returnMinute: Value(event.date == null ? null : event.minute),
    ),
  );

  /// Say element `event.elementId` is needed in scene `event.sceneId`, written immediately.
  Future<void> _onSceneAssignedToElement(
    OcptResourcesSceneAssignedToElementEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) => _writeCatalogueChange(
    action: (project) async => _outcomeOf(
      await _elementsService.addSceneElement(
        database: project.database,
        sceneId: event.sceneId,
        elementId: event.elementId,
      ),
    ),
  );

  /// Update the quantity and the notes of the scene ↔ element link `event.id`, written
  /// immediately.
  Future<void> _onSceneElementUpdated(
    OcptResourcesSceneElementUpdatedEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) => _writeCatalogueChange(
    editBases: {('scene_elements', event.id): event.bases},
    action: (project) => _elementsService.updateSceneElement(
      database: project.database,
      id: event.id,
      quantity: event.quantity == null ? const Value.absent() : Value(event.quantity!),
      notes: event.notes == null ? const Value.absent() : Value(event.notes!),
    ),
  );

  /// Remove the scene ↔ element link `event.id`, written immediately.
  Future<void> _onSceneElementRemoved(
    OcptResourcesSceneElementRemovedEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) => _writeCatalogueChange(
    action: (project) =>
        _elementsService.removeSceneElement(database: project.database, id: event.id),
  );

  /// Link role `event.roleId` to element `event.elementId`, written immediately.
  Future<void> _onElementLinkedToRole(
    OcptResourcesElementLinkedToRoleEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) => _writeCatalogueChange(
    action: (project) async => _outcomeOf(
      await _elementsService.addRoleElement(
        database: project.database,
        roleId: event.roleId,
        elementId: event.elementId,
      ),
    ),
  );

  /// Update the notes of the role ↔ element link `event.id`, written immediately.
  Future<void> _onRoleElementUpdated(
    OcptResourcesRoleElementUpdatedEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) => _writeCatalogueChange(
    editBases: {('role_elements', event.id): event.bases},
    action: (project) => _elementsService.updateRoleElement(
      database: project.database,
      id: event.id,
      notes: event.notes,
    ),
  );

  /// Remove the role ↔ element link `event.id`, written immediately.
  Future<void> _onRoleElementRemoved(
    OcptResourcesRoleElementRemovedEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) => _writeCatalogueChange(
    action: (project) =>
        _elementsService.removeRoleElement(database: project.database, id: event.id),
  );

  /// Ask for a picture through the native picker and make it element `event.elementId`'s photo,
  /// copied into the project. A cancelled dialog, or a picture that cannot be read, leaves the
  /// photo it has alone. Nothing is picked for a photo already being added.
  Future<void> _onElementPhotoPickRequested(
    OcptResourcesElementPhotoPickRequestedEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) async {
    final elementId = event.elementId;
    final project = _projectsManager.currentProject;
    if (project == null || state.importingPhotoElementIds.contains(elementId)) {
      return;
    }

    // What the user saw when asking: the photo another device may change meanwhile.
    final editBases = _basesOfElement(elementId, {
      'photoAssetId': (element) => element.photoAssetId,
    });
    final file = await ocptPickFile(
      fileSelectorManager: _fileSelectorManager,
      allowedExtensions: ocptImageFileExtensions,
      label: event.fileTypeLabel,
      isExtensionChecked: false,
    );
    if (file == null || state.importingPhotoElementIds.contains(elementId)) {
      return;
    }

    emitter(state.copyWithPhotoImport(elementId: elementId, isImporting: true));
    final read = await ocptReadPickedPhoto(file, encoder: _encoder);
    final image = read.image;
    var isOpen = _isStillOpen(project);
    if (image != null) {
      isOpen = await _addElementFile(
        project: project,
        editBases: editBases,
        action: () => _elementsService.setElementPhoto(
          database: project.database,
          elementId: elementId,
          projectFilePath: project.path,
          image: image,
          label: file.name,
        ),
      );
    }

    // One emit, so that what listens for an error sees it once.
    emitter(
      state
          .copyWithPhotoImport(elementId: elementId, isImporting: false)
          .copyWithImportError(isOpen ? read.error : OcptOwnedFileImportError.projectNotOpen),
    );
  }

  /// Write through [action] a file read for [project], unless the project is no longer the one
  /// open (reading takes long enough to close it, or to start previewing one of its versions),
  /// then announce it to the other devices and have the mode read the catalogue again. Answer
  /// whether the project was still the one open to write into: one left afterwards has the file.
  Future<bool> _addElementFile({
    required OcptOpenProjectModel project,
    required OcptEditBases editBases,
    required Future<OcptDatabaseResult<String>> Function() action,
  }) async {
    if (!_isStillOpen(project)) {
      return false;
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
      return true;
    }

    final newAssetId = assetId;
    if (newAssetId == null) {
      return true;
    }
    ocptAnnounceAssetAdded(newAssetId, syncManager: _syncManager);

    if (!isClosing && !modeBloc.isClosing) {
      await modeBloc.reload({OcptResourcesReloadScope.snapshot});
    }
    // Left meanwhile: the mode that opened since may have read before the write landed.
    if (isClosing || modeBloc.isClosing) {
      ocptAnnouncePictureRows(const {'elements'}, syncManager: _syncManager);
    }

    return true;
  }

  /// Tell whether [project] is still the one open, its database included.
  bool _isStillOpen(OcptOpenProjectModel project) =>
      identical(_projectsManager.currentProject?.database, project.database);

  /// Forget the reason a picked file was not added, once it was shown.
  Future<void> _onFileImportErrorDismissed(
    OcptResourcesElementFileImportErrorDismissedEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) async {
    emitter(state.copyWithImportErrorDismissed());
  }

  /// Drop element `event.elementId`'s reference to its photo, written immediately.
  Future<void> _onElementPhotoCleared(
    OcptResourcesElementPhotoClearedEvent event,
    Emitter<OcptResourcesElementsState> emitter,
  ) => _writeCatalogueChange(
    editBases: _basesOfElement(event.elementId, {
      'photoAssetId': (element) => element.photoAssetId,
    }),
    action: (project) =>
        _elementsService.clearElementPhoto(database: project.database, elementId: event.elementId),
  );

  /// Write every entry of [pending] through [_writeElementField].
  ///
  /// Stops at the first write that fails and answers its failure; the entries after it are not
  /// written.
  @useResult
  Future<OcptDatabaseOutcome> _writeAllPendingElementFields({
    required OcptProjectDatabase database,
    required Map<(String, OcptElementField), String> pending,
  }) => writeEachEdit<(String, OcptElementField), String>(pending, (key, value) {
    final (elementId, field) = key;

    return _writeElementField(
      database: database,
      elementId: elementId,
      field: field,
      rawValue: value,
    );
  });

  /// Write a single element field edit through `OcptElementsService.updateElement`, translating
  /// [field] into the matching named argument (see `OcptElementField`'s own doc comment for the
  /// mapping).
  ///
  /// The cost is the only one not written as typed: what cannot be read as an amount of money is
  /// written as null rather than refused, so a `gratuit` costs nothing and a cleared field clears
  /// the price. Saying so is the sheet's job, not this one's — the same trade the two coordinate
  /// fields of a location make.
  @useResult
  Future<OcptDatabaseOutcome> _writeElementField({
    required OcptProjectDatabase database,
    required String elementId,
    required OcptElementField field,
    required String rawValue,
  }) async {
    switch (field) {
      case OcptElementField.name:
        return _elementsService.updateElement(
          database: database,
          elementId: elementId,
          name: Value(rawValue),
        );
      case OcptElementField.subCategory:
        return _elementsService.updateElement(
          database: database,
          elementId: elementId,
          subCategory: Value(rawValue),
        );
      case OcptElementField.quantity:
        return _elementsService.updateElement(
          database: database,
          elementId: elementId,
          quantity: Value(rawValue),
        );
      case OcptElementField.ownerNotes:
        return _elementsService.updateElement(
          database: database,
          elementId: elementId,
          ownerNotes: Value(rawValue),
        );
      case OcptElementField.storageNotes:
        return _elementsService.updateElement(
          database: database,
          elementId: elementId,
          storageNotes: Value(rawValue),
        );
      case OcptElementField.cost:
        return _elementsService.updateElement(
          database: database,
          elementId: elementId,
          cost: Value(ocptCostCentsOf(rawValue)),
        );
      case OcptElementField.purposeNotes:
        return _elementsService.updateElement(
          database: database,
          elementId: elementId,
          purposeNotes: Value(rawValue),
        );
      case OcptElementField.notes:
        return _elementsService.updateElement(
          database: database,
          elementId: elementId,
          notes: Value(rawValue),
        );
    }
  }

  /// Get the bases of the columns [columns] of element [elementId] as the mode shows them: what a
  /// pick or a document is chosen from, and what a peer may have written over since.
  OcptEditBases _basesOfElement(
    String elementId,
    Map<String, Object? Function(OcptElement element)> columns,
  ) {
    final element = modeBloc.state.elements.firstWhereOrNull((element) => element.id == elementId);

    return {
      if (element != null)
        ('elements', elementId): {
          for (final entry in columns.entries) entry.key: entry.value(element),
        },
    };
  }
}
