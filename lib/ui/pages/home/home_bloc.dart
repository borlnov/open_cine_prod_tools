// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/managers/ocpt_file_selector_extension.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_relay_host_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_manifest.dart';
import 'package:open_cine_prod_tools/models/ocpt_recent_project_model.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_relay_host_state.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_file_verdict.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_package_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_route.dart';
import 'package:open_cine_prod_tools/types/ocpt_screenplay_import_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/ui/pages/home/home_event.dart';
import 'package:open_cine_prod_tools/ui/pages/home/home_recent_project_entry.dart';
import 'package:open_cine_prod_tools/ui/pages/home/home_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mixin_ocpt_project_package_bloc.dart';
import 'package:path/path.dart' as p;

/// This is the bloc class for the home page.
///
/// It refreshes the recent projects list from [OcptPropertiesManager] (flagging every entry
/// whose file has gone missing since), and orchestrates the "New project"/"Open…"/card-tap/
/// remove-from-list actions: "New project" and importing a screenplay each show the native
/// save-file dialog on desktop ([OcptExportManager.saveLocationService]) so the user picks where
/// the new project itself lands, and resolve a free file path with no dialog at all on mobile
/// ([OcptProjectsManager.freeNewProjectFilePath] — `file_selector`'s `getSaveLocation` has no
/// Android/iOS implementation); "Open…" shows the native open-file dialog through
/// [FileSelectorManager], and every one of them delegates the actual create/open work to
/// [OcptProjectsManager] and navigates to the workspace through [OcptRouterManager]
/// (navigation only via the router manager) once it succeeds.
///
/// It is also where the app's **compatibility gate** stands: every path that opens a project file
/// runs through here, so every one of them is probed before it is opened, and a file from another
/// build is raised as a question or a refusal rather than migrated behind the user's back.
///
/// It mixes in [MixinOcptProjectPackageBloc] for a project card's own `Export…`: the same flow
/// every production mode's toolbar `Export` panel runs, over a target the card names rather than
/// an open project — nothing has to be open for it, which is the point (see
/// `MixinOcptProjectPackageBloc`'s own doc comment).
///
/// The header's `Import…` action's other card — a whole project rather than a screenplay — is
/// [_onImportProjectPackageRequested]: it unpacks the picked package and stops, leaving the page
/// to state the skipped files (if any) and dispatch the open itself, which is what runs the
/// unpacked `.ocpt` through the very same compatibility gate this bloc puts every other project
/// file through.
class OcptHomeBloc extends BlocForMixin<OcptHomeState>
    with MixinOcptProjectPackageBloc<OcptHomeState>, MixinAsyncInitBloc<OcptHomeState> {
  /// The logger category linked to this BLoC.
  static const _loggerCategory = "home_bloc";

  /// The logger this BLoC writes to.
  final LogsHelper _logger;

  /// The properties manager used to read/update the recent projects list.
  final OcptPropertiesManager _propertiesManager;

  /// The manager used to create, open and close projects.
  final OcptProjectsManager _projectsManager;

  /// The router manager used to navigate to the editor once a project is open.
  final OcptRouterManager _routerManager;

  /// The manager used to show the "Open…" open-file dialog.
  final FileSelectorManager _fileSelectorManager;

  /// The manager used to pick and read a screenplay file when importing one, to show
  /// the native save dialog for a project card's own `Export…`
  /// ([MixinOcptProjectPackageBloc.exportManager]), and to show the native folder picker for a
  /// project package import's destination folder.
  final OcptExportManager _exportManager;

  /// The manager used to read how each project file is shared.
  final OcptSyncManager _syncManager;

  /// The manager of the relay this computer hosts, whose state lights a hosted card's dot.
  final OcptRelayHostManager _relayHostManager;

  /// The subscription to the host manager's state stream, cancelled in [disposeLifeCycle].
  StreamSubscription<OcptRelayHostState>? _relayHostSubscription;

  /// The subscription to the recent-projects list's own change stream, cancelled in
  /// [disposeLifeCycle].
  ///
  /// It refreshes this page whenever the stored list changes from *anywhere*, not just the flows
  /// this bloc drives itself. Joining a shared project is the case that needs it: the join replaces
  /// the Rejoindre screen with the workspace (`OcptJoiningBloc`), so leaving that workspace pops
  /// back to this page without ever completing the push this page awaited to refresh on — while the
  /// home page itself has sat alive underneath the whole time, its one-shot startup load long since
  /// run. `OcptProjectsManager.openProject` has already added the joined project to the list, so
  /// reacting to that write is what puts its card on the grid.
  StreamSubscription<dynamic>? _recentProjectsSubscription;

  /// {@macro open_cine_prod_tools.MixinOcptProjectPackageBloc.projectsManager}
  @protected
  @override
  OcptProjectsManager get projectsManager => _projectsManager;

  /// {@macro open_cine_prod_tools.MixinOcptProjectPackageBloc.exportManager}
  @protected
  @override
  OcptExportManager get exportManager => _exportManager;

  /// Class constructor
  OcptHomeBloc({
    OcptPropertiesManager? propertiesManager,
    OcptProjectsManager? projectsManager,
    OcptRouterManager? routerManager,
    FileSelectorManager? fileSelectorManager,
    OcptExportManager? exportManager,
    OcptSyncManager? syncManager,
    OcptRelayHostManager? relayHostManager,
  }) : _logger = buildOcptLogsHelper(_loggerCategory),
       _propertiesManager = propertiesManager ?? globalGetIt().get<OcptPropertiesManager>(),
       _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _routerManager = routerManager ?? globalGetIt().get<OcptRouterManager>(),
       _fileSelectorManager = fileSelectorManager ?? globalGetIt().get<FileSelectorManager>(),
       _exportManager = exportManager ?? globalGetIt().get<OcptExportManager>(),
       _syncManager = syncManager ?? globalGetIt().get<OcptSyncManager>(),
       _relayHostManager = relayHostManager ?? globalGetIt().get<OcptRelayHostManager>(),
       super(const OcptHomeState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptHomeCreateProjectRequestedEvent>(_onCreateProjectRequested);
    on<OcptHomeOpenProjectRequestedEvent>(_onOpenProjectRequested);
    on<OcptHomeShareProjectRequestedEvent>(_onShareProjectRequested);
    on<OcptHomeJoinSharedProjectRequestedEvent>(_onJoinSharedProjectRequested);
    on<OcptHomeRemoveRecentProjectRequestedEvent>(_onRemoveRecentProjectRequested);
    on<OcptHomeRelayHostChangedEvent>(_onRelayHostChanged);
    on<OcptHomeFileCompatibilityStatedEvent>(_onFileCompatibilityStated);
    on<OcptHomeImportedFolderStatedEvent>(_onImportedFolderStated);
    on<OcptHomeErrorDismissedEvent>(_onErrorDismissed);
    on<OcptHomeImportScreenplayRequestedEvent>(_onImportScreenplayRequested);
    on<OcptHomeImportProjectPackageRequestedEvent>(_onImportProjectPackageRequested);
    on<OcptHomeProjectPackageImportErrorDismissedEvent>(_onProjectPackageImportErrorDismissed);
    on<OcptHomeProjectPackageImportReportDismissedEvent>(_onProjectPackageImportReportDismissed);
    on<OcptHomeScreenplayImportErrorDismissedEvent>(_onScreenplayImportErrorDismissed);
    _recentProjectsSubscription = _propertiesManager.recentProjects.updateStream.listen(
      (_) => add(const AsyncInitEvent()),
    );
    _relayHostSubscription = _relayHostManager.stateStream.listen(
      (_) => add(OcptHomeRelayHostChangedEvent(onlineProjectId: _onlineHostedProjectId())),
    );
  }

  /// Do nothing: no project is open from the home page, so there is no debounced field edit or
  /// pending autosave a mode would otherwise still be holding outside the database.
  @protected
  @override
  Future<bool> flushPendingProjectWrites(Emitter<OcptHomeState> emitter) async => true;

  /// {@macro act_flutter_utility.MixinAsyncInitBloc.initAsyncBloc}
  ///
  /// Loads the recent projects list for the first time, see [_refreshRecentProjects]; adding an
  /// [AsyncInitEvent] again reloads it.
  @protected
  @override
  Future<void> initAsyncBloc({required Emitter<OcptHomeState> emit}) async {
    await super.initAsyncBloc(emit: emit);
    await _refreshRecentProjects(emit);
  }

  /// Get the relay-side id of the project the host manager serves right now, or null when its relay
  /// is not online.
  String? _onlineHostedProjectId() =>
      _relayHostManager.state is OcptRelayHostOnline ? _relayHostManager.hostedProjectId : null;

  /// Show the project the host manager now serves, if any, on its card.
  Future<void> _onRelayHostChanged(
    OcptHomeRelayHostChangedEvent event,
    Emitter<OcptHomeState> emitter,
  ) async {
    emitter(state.copyWithOnlineHostedProject(onlineHostedProjectId: event.onlineProjectId));
  }

  /// Reload the recent projects list, recompute which of them still exist on disk, and probe
  /// the format of every one that does.
  ///
  /// The probe is the same read-only header check [_stopsOnFileFormat] runs before an open — see
  /// [OcptProjectsManager.probeProjectFile] — run here purely to state, on the card itself, the
  /// two verdicts an open would refuse outright ([OcptProjectFileVerdict.newer] and
  /// [OcptProjectFileVerdict.foreignDevBuild]); a migratable [OcptProjectFileVerdict.older] file is
  /// not a problem to flag ahead of time, and is left to the open flow to offer as it always has.
  ///
  /// The same pass reads how each file is shared ([OcptSyncManager.probeProjectSharing], read-only
  /// too), and takes the project the host manager serves right now, so a hosted card shows whether
  /// its relay is running.
  Future<void> _refreshRecentProjects(Emitter<OcptHomeState> emitter) async {
    final projects = await _propertiesManager.recentProjects.loadOr(const []);
    final entries = [
      for (final project in projects)
        if (File(project.path).existsSync())
          _probedEntry(project)
        else
          OcptHomeRecentProjectEntry(project: project, exists: false),
    ];

    emitter(
      state.copyWithRecentProjects(
        recentProjects: entries,
        onlineHostedProjectId: _onlineHostedProjectId(),
      ),
    );
  }

  /// Build the entry of [project], whose file exists, with what the read-only probes found.
  OcptHomeRecentProjectEntry _probedEntry(OcptRecentProjectModel project) {
    final sharing = _syncManager.probeProjectSharing(projectFilePath: project.path);

    return OcptHomeRecentProjectEntry(
      project: project,
      exists: true,
      verdict: _projectsManager.probeProjectFile(filePath: project.path).verdict,
      sharing: sharing.sharing,
      relayProjectId: sharing.relayProjectId,
    );
  }

  /// Navigate to [route] (the workspace, the project settings or the Partager screen, all reached
  /// with a project already open), then reload the recent projects list once it pops back here.
  ///
  /// The push only completes when the user leaves [route], and what they did there is exactly
  /// what this page shows: leaving the workspace closes the current project, and
  /// `OcptProjectsManager.closeCurrentProject` writes back its episode count on the way out, its
  /// entry having just been moved to the top of the list with a fresh `lastOpenedAt`; leaving the
  /// Partager screen or the project settings only pops back, the project still open behind it. A
  /// name typed in the settings and committed as the page is left may be written after this
  /// refresh: the subscription to the recent-projects list is what shows it then. This page stays
  /// in the navigator's stack while [route] sits on top of it, so nothing else would ever re-read
  /// any of that.
  ///
  /// The emitter is checked before it is used again: an app closing while [route] is on screen
  /// closes this bloc too, and emitting into a closed one throws.
  Future<void> _pushRouteAndRefreshOnReturn(OcptRoute route, Emitter<OcptHomeState> emitter) async {
    await _routerManager.push(route);

    if (emitter.isDone) {
      return;
    }

    await _refreshRecentProjects(emitter);
  }

  /// Show the native save-file dialog on desktop (or resolves a free file path with no dialog on
  /// mobile — see this class's own doc comment), create the project there, then navigate to the
  /// editor. A cancelled desktop dialog is a silent no-op: nothing is created.
  Future<void> _onCreateProjectRequested(
    OcptHomeCreateProjectRequestedEvent event,
    Emitter<OcptHomeState> emitter,
  ) async {
    emitter(state.copyWithBusy());

    final filePath = await _resolveNewProjectFilePath(
      name: event.name,
      fileTypeLabel: event.fileTypeLabel,
    );
    if (filePath == null) {
      // The user cancelled the desktop save-file dialog.
      emitter(state.copyWithIdle());
      return;
    }

    final result = await _projectsManager.createProject(name: event.name, filePath: filePath);
    if (!result.status.isSuccess) {
      emitter(state.copyWithFailure(error: result.status));
      return;
    }

    await _refreshRecentProjects(emitter);
    emitter(state.copyWithIdle());
    await _pushRouteAndRefreshOnReturn(OcptRoute.workspace, emitter);
  }

  /// Resolve the file path a fresh project named [name] is created at: the native save-file
  /// dialog's own pick on desktop, suggested `<name>.ocpt` inside
  /// [OcptProjectsManager.suggestedProjectsDirectory] and labelled [fileTypeLabel] — or null when
  /// the user cancelled it — or [OcptProjectsManager.freeNewProjectFilePath], with no dialog at
  /// all, on mobile.
  Future<String?> _resolveNewProjectFilePath({
    required String name,
    required String fileTypeLabel,
  }) async {
    if (_exportManager.isMobile) {
      return _projectsManager.freeNewProjectFilePath(name);
    }

    final suggestedDirectory = await _projectsManager.suggestedProjectsDirectory();
    return _exportManager.saveLocationService.pickSaveLocation(
      suggestedFileName: "$name.${OcptProjectsManager.projectFileExtension}",
      fileTypeLabel: fileTypeLabel,
      extensions: [OcptProjectsManager.projectFileExtension],
      initialDirectory: suggestedDirectory,
    );
  }

  /// Open [OcptHomeOpenProjectRequestedEvent.filePath], or show an open-file dialog first if it's
  /// null, then navigate to the editor, or to [OcptHomeOpenProjectRequestedEvent.destination] when
  /// it names another screen (a project card's own "Project settings").
  ///
  /// Every project file this page opens goes through the compatibility gate first, the picked one
  /// and the tapped card alike: a file from another build stops here, and what the probe found is
  /// raised through the state for the page to state — the migration to confirm, or the refusal to
  /// report. The open itself is only reached for a file this build can take as it is, or for one
  /// the user has just answered the migration question for.
  Future<void> _onOpenProjectRequested(
    OcptHomeOpenProjectRequestedEvent event,
    Emitter<OcptHomeState> emitter,
  ) async {
    // An answered migration question opens the very project it was asked about, which keeps the
    // folder its import named and the screen it was going to; any other open forgets them.
    final destination =
        event.destination ?? (event.allowMigration ? state.openDestination : OcptRoute.workspace);
    // On a phone or a tablet a package lands in the app's own folder, which nobody chose and whose
    // path says nothing: it is not stated there.
    final importedFolder = _exportManager.isMobile
        ? null
        : event.importedFolder ?? (event.allowMigration ? state.importedFolder : null);
    // There it is the project itself which is remembered, to be taken back if it does not open.
    final broughtProjectPath = event.importedFolder != null && _exportManager.isMobile
        ? event.filePath
        : (event.allowMigration ? state.broughtProjectPath : null);
    emitter(
      state.copyWithOpening(
        importedFolder: importedFolder,
        broughtProjectPath: broughtProjectPath,
        destination: destination,
      ),
    );

    final filePath = event.filePath ?? await _pickProjectFile(event.fileTypeLabel, emitter);
    if (filePath == null) {
      return;
    }

    if (!event.allowMigration && _stopsOnFileFormat(filePath, emitter)) {
      return;
    }

    final result = await _projectsManager.openProject(
      filePath: filePath,
      allowMigration: event.allowMigration,
    );
    if (!result.status.isSuccess) {
      await _takeBackBroughtProject(emitter);
      emitter(state.copyWithFailure(error: result.status));
      return;
    }

    await _refreshRecentProjects(emitter);
    emitter(state.copyWithOpened());
    await _pushRouteAndRefreshOnReturn(destination, emitter);
  }

  /// Show the open-file dialog, and get the path of the project file to open, or null when there is
  /// none: the dialog was cancelled, or a failure was raised through the state.
  ///
  /// On a phone or a tablet, the picked file is a copy in the app's cache whose extension the
  /// platform may have changed. A file this build can open is first copied into the app's own
  /// folder ([OcptProjectsManager.copyIntoNewProjectsDirectory]); one it refuses is not, and a
  /// shared project the device already has opens from there instead of being copied.
  Future<String?> _pickProjectFile(String fileTypeLabel, Emitter<OcptHomeState> emitter) async {
    final isMobile = _exportManager.isMobile;
    final selection = await _fileSelectorManager.openSelectorIgnoringCase(
      allowedExtensions: [OcptProjectsManager.projectFileExtension],
      label: fileTypeLabel,
      isExtensionReliable: !isMobile,
    );
    if (!selection.status.isSuccess) {
      emitter(state.copyWithFailure(error: OcptProjectStatus.ioError));
      return null;
    }

    final pickedPath = selection.value?.path;
    if (pickedPath == null) {
      // The user cancelled the dialog.
      emitter(state.copyWithIdle());
      return null;
    }
    if (!isMobile) {
      return pickedPath;
    }

    switch (_projectsManager.probeProjectFile(filePath: pickedPath).verdict) {
      case OcptProjectFileVerdict.newer:
      case OcptProjectFileVerdict.foreignDevBuild:
        return pickedPath;
      case OcptProjectFileVerdict.unreadable:
        emitter(state.copyWithFailure(error: OcptProjectStatus.corruptedFile));
        return null;
      case OcptProjectFileVerdict.current:
      case OcptProjectFileVerdict.older:
        final existingPath = await _sameSharedProjectPath(pickedPath);
        if (existingPath != null) {
          emitter(state.copyWithAlreadyOnDevice());
          return existingPath;
        }

        final copyPath = await _copyOntoDevice(pickedPath);
        emitter(
          copyPath == null
              ? state.copyWithFailure(error: OcptProjectStatus.ioError)
              : state.copyWithBroughtProject(path: copyPath),
        );

        return copyPath;
    }
  }

  /// Copy the picked project file at [pickedPath] into the app's own folder, and get the path of
  /// the copy, or null when that failed, which is logged.
  Future<String?> _copyOntoDevice(String pickedPath) async {
    String? copyPath;
    try {
      copyPath = await _projectsManager.copyIntoNewProjectsDirectory(pickedPath);
    } catch (error, stackTrace) {
      _logger.e(
        "The picked project file can't be copied into the app's own folder: ${error.runtimeType}",
        null,
        stackTrace,
      );
    }

    return copyPath;
  }

  /// Get the path of the recent project which is the very shared project the file at [filePath]
  /// holds, or null when that project is not shared or not on this device.
  ///
  /// Two copies of one shared project must not live on one device: both would number their edits
  /// under its one identity, and the other devices could not tell them apart.
  Future<String?> _sameSharedProjectPath(String filePath) async {
    final relayProjectId = _syncManager
        .probeProjectSharing(projectFilePath: filePath)
        .relayProjectId;
    if (relayProjectId == null) {
      return null;
    }

    final recentProjects = await _propertiesManager.recentProjects.loadOrNull() ?? const [];
    for (final recentProject in recentProjects) {
      final probe = _syncManager.probeProjectSharing(projectFilePath: recentProject.path);
      if (probe.relayProjectId == relayProjectId) {
        return recentProject.path;
      }
    }

    return null;
  }

  /// Take the project an open or an import has just brought onto this phone or tablet back off it,
  /// if there is one: it is not going to be opened (see [OcptHomeState.broughtProjectPath]).
  Future<void> _takeBackBroughtProject(Emitter<OcptHomeState> emitter) async {
    final path = state.broughtProjectPath;
    if (path == null) {
      return;
    }

    await _deleteUnopenedProject(path);
    emitter(state.copyWithBroughtProjectForgotten());
  }

  /// Delete the project at [path], which was brought onto the device and never opened, logging a
  /// failure rather than raising it.
  Future<void> _deleteUnopenedProject(String path) async {
    try {
      await _projectsManager.deleteProjectCopy(path);
    } catch (error, stackTrace) {
      _logger.w(
        "A project that was not opened can't be taken off the device: ${error.runtimeType}",
        null,
        stackTrace,
      );
    }
  }

  /// Open the project at [OcptHomeShareProjectRequestedEvent.filePath], then navigate to its
  /// Partager screen instead of the workspace — a project card's own "Partager / Synchroniser…"
  /// overflow menu action.
  ///
  /// Unlike [_onOpenProjectRequested], this runs no compatibility gate: the card only offers this
  /// action while its entry's file exists, so there is no dialog to show before opening it. A
  /// mismatched file still fails through [OcptProjectsManager.openProject]'s own status, which
  /// lands in [OcptHomeState.error] exactly like a plain open's own failure would.
  Future<void> _onShareProjectRequested(
    OcptHomeShareProjectRequestedEvent event,
    Emitter<OcptHomeState> emitter,
  ) async {
    emitter(state.copyWithBusy());

    final result = await _projectsManager.openProject(filePath: event.filePath);
    if (!result.status.isSuccess) {
      emitter(state.copyWithFailure(error: result.status));
      return;
    }

    await _refreshRecentProjects(emitter);
    emitter(state.copyWithIdle());
    await _pushRouteAndRefreshOnReturn(OcptRoute.sharing, emitter);
  }

  /// Navigate to the "Rejoindre un projet partagé" screen, then reload the recent projects list
  /// once it pops back here — joining creates a new project card that was not there before.
  ///
  /// Opens no project first, unlike [_onShareProjectRequested]: joining is how a project comes to
  /// exist on this replica in the first place.
  Future<void> _onJoinSharedProjectRequested(
    OcptHomeJoinSharedProjectRequestedEvent event,
    Emitter<OcptHomeState> emitter,
  ) async {
    await _pushRouteAndRefreshOnReturn(OcptRoute.joining, emitter);
  }

  /// Tell whether opening [filePath] has to stop and be stated to the user first, raising what the
  /// probe found through the state when it does.
  ///
  /// The manager refuses these two verdicts on its own as well, and would report them as statuses:
  /// asking here rather than reacting there is what gets the *numbers* to the dialog — which format
  /// the file is in, which one this build writes, and which build made it — instead of a status
  /// that could only say that something is wrong.
  bool _stopsOnFileFormat(String filePath, Emitter<OcptHomeState> emitter) {
    final compatibility = _projectsManager.probeProjectFile(filePath: filePath);

    switch (compatibility.verdict) {
      case OcptProjectFileVerdict.older:
      case OcptProjectFileVerdict.newer:
      case OcptProjectFileVerdict.foreignDevBuild:
        emitter(state.copyWithPendingFileCompatibility(compatibility: compatibility));
        return true;
      case OcptProjectFileVerdict.current:
      case OcptProjectFileVerdict.unreadable:
        return false;
    }
  }

  /// Clear the compatibility verdict the page has just stated, if any.
  Future<void> _onFileCompatibilityStated(
    OcptHomeFileCompatibilityStatedEvent event,
    Emitter<OcptHomeState> emitter,
  ) async {
    emitter(state.copyWithFileCompatibilityStated());
  }

  /// State the folder an import landed in, once the dialog that stood between it and the user has
  /// closed without the project being opened; on a phone or a tablet, take that project back.
  Future<void> _onImportedFolderStated(
    OcptHomeImportedFolderStatedEvent event,
    Emitter<OcptHomeState> emitter,
  ) async {
    await _takeBackBroughtProject(emitter);
    emitter(state.copyWithImportedFolderStated());
  }

  /// Remove a recent project from the list and refresh it.
  Future<void> _onRemoveRecentProjectRequested(
    OcptHomeRemoveRecentProjectRequestedEvent event,
    Emitter<OcptHomeState> emitter,
  ) async {
    await _propertiesManager.removeRecentProject(event.path);
    await _refreshRecentProjects(emitter);
  }

  /// Clear the transient error currently shown, if any.
  Future<void> _onErrorDismissed(
    OcptHomeErrorDismissedEvent event,
    Emitter<OcptHomeState> emitter,
  ) async {
    emitter(state.copyWithErrorDismissed());
  }

  /// Pick a screenplay file, create a new project for it, import its text, then navigate to
  /// the editor.
  ///
  /// Mirrors [_onCreateProjectRequested] step for step, with two differences: resolving the new
  /// project's file path is preceded by an open-file dialog picking the screenplay (its title page,
  /// or else its file name, suggesting the new project's own name), and the new project's
  /// screenplay is seeded with the picked file's text instead of staying empty. The picked file may
  /// be a `.fountain`, an `.fdx` or a `.celtx`; the conversion happens as it is read, so what is
  /// seeded is Fountain either way.
  ///
  /// On desktop, the project's own name is taken from whichever file name the save-file dialog was
  /// actually given — `p.basenameWithoutExtension`, since the user may have renamed it there —
  /// rather than the screenplay's own suggested name; on mobile, where there is no such dialog,
  /// that suggested name is used directly.
  ///
  /// A file that cannot be read as a screenplay stops the flow right there — no project is
  /// created — and lands in [OcptHomeState.screenplayImportError] for the page to word.
  Future<void> _onImportScreenplayRequested(
    OcptHomeImportScreenplayRequestedEvent event,
    Emitter<OcptHomeState> emitter,
  ) async {
    emitter(state.copyWithScreenplayImportStarted());

    final read = await _exportManager.pickAndReadScreenplay(
      fileTypeLabel: event.screenplayFileTypeLabel,
    );
    final imported = read.value;
    if (!read.status.isSuccess || imported == null) {
      // A cancelled dialog is a silent no-op; a file that could not be picked or read as a
      // screenplay is stated.
      emitter(
        state.copyWithScreenplayImportRead(
          screenplayImportError: read.status == OcptScreenplayImportStatus.cancelled
              ? null
              : read.status,
        ),
      );
      return;
    }

    final suggestedName = _exportManager.fountainIoService.suggestedProjectName(
      fountainText: imported.fountainText,
      sourceFileName: imported.sourceFileName,
    );

    final String filePath;
    final String projectName;
    if (_exportManager.isMobile) {
      filePath = await _projectsManager.freeNewProjectFilePath(suggestedName);
      projectName = suggestedName;
    } else {
      final suggestedDirectory = await _projectsManager.suggestedProjectsDirectory();
      final pickedPath = await _exportManager.saveLocationService.pickSaveLocation(
        suggestedFileName: "$suggestedName.${OcptProjectsManager.projectFileExtension}",
        fileTypeLabel: event.projectFileTypeLabel,
        extensions: [OcptProjectsManager.projectFileExtension],
        initialDirectory: suggestedDirectory,
      );
      if (pickedPath == null) {
        // The user cancelled the desktop save-file dialog.
        emitter(state.copyWithIdle());
        return;
      }
      filePath = pickedPath;
      projectName = p.basenameWithoutExtension(filePath);
    }

    final result = await _projectsManager.createProject(name: projectName, filePath: filePath);
    if (!result.status.isSuccess) {
      emitter(state.copyWithFailure(error: result.status));
      return;
    }

    final project = result.value!;
    final saved = await _projectsManager.screenplayService.saveScreenplayText(
      database: project.database,
      screenplayId: project.primaryScreenplayId,
      fountainText: imported.fountainText,
      snapshotReason: OcptSnapshotReason.import,
    );
    if (saved.isError) {
      emitter(state.copyWithFailure(error: OcptProjectStatus.ioError));
      return;
    }

    await _refreshRecentProjects(emitter);
    emitter(state.copyWithIdle());
    await _pushRouteAndRefreshOnReturn(OcptRoute.workspace, emitter);
  }

  /// Pick a `.ocptz` file, then a parent folder to unpack it into, and raise what landed through
  /// the state.
  ///
  /// On a phone or a tablet no folder is asked for: the app may write in its own folder only, which
  /// is where the package lands, numbered when one of its name is already there. The extension of
  /// the picked file, which the platform may have changed, is not looked at there either: a file
  /// that is no package is refused for its content.
  ///
  /// A shared project the device already has is not brought a second time: the package just
  /// unpacked is dropped, and the one already there opens.
  ///
  /// A cancelled open dialog or a cancelled folder picker are both silent no-ops, exactly as every
  /// other import/export of this app treats one; a selection that failed is stated. **This does not
  /// open the project it unpacks, and does not navigate anywhere** — see
  /// [OcptHomeImportProjectPackageRequestedEvent]'s own doc comment for why: the page is what
  /// finishes the landing, once it has stated the skipped files (if any) from the report this
  /// raises.
  Future<void> _onImportProjectPackageRequested(
    OcptHomeImportProjectPackageRequestedEvent event,
    Emitter<OcptHomeState> emitter,
  ) async {
    emitter(state.copyWithProjectPackageImportStarted());

    final isMobile = _exportManager.isMobile;
    final selection = await _fileSelectorManager.openSelectorIgnoringCase(
      allowedExtensions: [ocptPackageFileExtension],
      label: event.packageFileTypeLabel,
      isExtensionReliable: !isMobile,
    );
    if (!selection.status.isSuccess) {
      emitter(
        state.copyWithProjectPackageImportFailed(
          projectPackageImportError: OcptProjectPackageStatus.unreadableArchive,
        ),
      );
      return;
    }

    final selectedFile = selection.value;
    if (selectedFile == null) {
      // The user cancelled the dialog.
      emitter(state.copyWithIdle());
      return;
    }

    final parentDirectoryPath = isMobile
        ? (await _projectsManager.newProjectsDirectory()).path
        : await _exportManager.saveLocationService.pickDirectory(
            confirmButtonText: event.destinationConfirmButtonText,
          );
    if (parentDirectoryPath == null) {
      // The user cancelled the folder picker.
      emitter(state.copyWithIdle());
      return;
    }

    final result = await _projectsManager.importProjectPackage(
      packageFilePath: selectedFile.path,
      parentDirectoryPath: parentDirectoryPath,
      numberIfTaken: isMobile,
    );

    final report = result.value;
    if (!result.status.isSuccess || report == null) {
      emitter(state.copyWithProjectPackageImportFailed(projectPackageImportError: result.status));
      return;
    }

    final existingPath = isMobile ? await _sameSharedProjectPath(report.projectFilePath) : null;
    if (existingPath != null) {
      await _deleteUnopenedProject(report.projectFilePath);
      emitter(state.copyWithIdle().copyWithAlreadyOnDevice());
      add(
        OcptHomeOpenProjectRequestedEvent(
          filePath: existingPath,
          fileTypeLabel: event.packageFileTypeLabel,
        ),
      );
      return;
    }

    emitter(state.copyWithProjectPackageImported(projectPackageImportReport: report));
  }

  /// Clear the transient project package import error currently shown, if any.
  Future<void> _onProjectPackageImportErrorDismissed(
    OcptHomeProjectPackageImportErrorDismissedEvent event,
    Emitter<OcptHomeState> emitter,
  ) async {
    emitter(state.copyWithProjectPackageImportErrorDismissed());
  }

  /// Clear the project package import report the page has just read, if any.
  Future<void> _onProjectPackageImportReportDismissed(
    OcptHomeProjectPackageImportReportDismissedEvent event,
    Emitter<OcptHomeState> emitter,
  ) async {
    emitter(state.copyWithProjectPackageImportReportDismissed());
  }

  /// Clear the transient screenplay import error currently shown, if any.
  Future<void> _onScreenplayImportErrorDismissed(
    OcptHomeScreenplayImportErrorDismissedEvent event,
    Emitter<OcptHomeState> emitter,
  ) async {
    emitter(state.copyWithScreenplayImportErrorDismissed());
  }

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    await _recentProjectsSubscription?.cancel();
    await _relayHostSubscription?.cancel();
    return super.disposeLifeCycle();
  }
}
