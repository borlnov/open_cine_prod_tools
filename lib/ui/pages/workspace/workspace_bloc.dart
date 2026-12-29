// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart' show useResult;
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_relay_host_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_episode.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_phone_mode_order.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_relay_host_state.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_adopt_referenced_files.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_state.dart';

/// This is the bloc class for the workspace page.
///
/// It owns three things: which production mode is active, which of the open project's episodes is
/// selected, and the order of the modes in the bottom bar of a phone, a preference of this device
/// that is never written in the project. Each mode keeps its own bloc and state (including its own
/// dock geometry); this bloc never reaches into them. The active mode always starts on
/// [OcptWorkspaceMode.screenplay] when a project opens — a fresh [OcptWorkspaceBloc] is built every
/// time (`workspace_page.dart`), so there is no "last mode" to resume — while switching between the
/// open project's own episodes leaves whichever mode is active untouched: the selected episode is
/// not persisted either (see [OcptWorkspaceState.selectedEpisodeId]).
///
/// This bloc subscribes to [OcptProjectsManager.currentProjectStream] rather than reading
/// [OcptProjectsManager.currentProject] once, because previewing or leaving a project version
/// swaps the database every mode reads through, and the previewed version may hold a different set
/// of episodes than the working copy did — the very case
/// [OcptWorkspaceEpisodesReloadRequestedEvent] exists to re-read.
///
/// It is also where the open project's own sync session is started, once, the very first time the
/// workspace opens: [_startSyncSessionIfPaired] reads the project's own `sync_pairings` row (there
/// is at most one, exactly as `OcptSharingBloc._loadCurrentInvite` already finds it with no id in
/// hand), and — only when both halves of the pairing are still there (`OcptPairingService`'s own
/// doc comment) — hands [OcptSyncManager.startSyncSession] the transport
/// [OcptSyncManager.openRelayRemoteStorage] builds from it. [disposeLifeCycle] stops it: the
/// workspace closing is the one signal this bloc has for "nobody needs this session running any
/// more", as `docs/architecture/sync.md` describes. An unpaired project starts nothing at all, and
/// [OcptSyncManager.startSyncSession] itself is never called again after that first attempt — the
/// workspace bloc lives exactly as long as one project stays open, so there is nothing later to
/// react to.
///
/// The same open also copies the pictures and documents the project still references into files the
/// app owns ([ocptAdoptReferencedFiles]), without the workspace waiting for it.
///
/// It is likewise where a project that asked to be re-hosted on launch has its own relay brought
/// back up: [_maybeAutoStartHosting] runs [OcptRelayHostManager.maybeAutoStartHosting] on the same
/// open, and — when that **freshly** starts hosting — its own self-seed has already started the
/// sync session against this machine's hosted relay, so [_startSyncSessionIfPaired] is then skipped
/// rather than starting a second one. Reopening a project whose relay was already up from before
/// self-seeds nothing, so the paired start does seed a session against the local relay it stays
/// paired to. Hosting itself is **not** torn down by [disposeLifeCycle] — it is owned by
/// [OcptRelayHostManager] across every navigation and stops only through the hosting panel or app
/// shutdown, since restarting it on a fresh port would strand connected peers; the sync session,
/// tied to the project's database, is stopped there whether or not hosting is running (see
/// [disposeLifeCycle]).
class OcptWorkspaceBloc extends BlocForMixin<OcptWorkspaceState>
    with MixinAsyncInitBloc<OcptWorkspaceState> {
  /// The logger category linked to this BLoC.
  static const _loggerCategory = "workspace_bloc";

  /// The logger this BLoC writes to.
  final LogsHelper _logger;

  /// The manager used to read this replica's own device id (see [_startSyncSessionIfPaired]) and
  /// to keep the order of the modes on a phone. The active workspace mode is not persisted.
  final OcptPropertiesManager _propertiesManager;

  /// The manager used to read the open project and its episodes, and to watch it change.
  final OcptProjectsManager _projectsManager;

  /// The manager owning the pairing/sync engine this bloc starts and stops a session against, when
  /// a test hands one in directly — see [_syncManager]'s own doc comment for why this is not
  /// resolved through `globalGetIt()` here the way [_propertiesManager]/[_projectsManager] are.
  final OcptSyncManager? _syncManagerOverride;

  /// The manager owning the in-process relay hosting engine [_maybeAutoStartHosting] re-hosts the
  /// open project through and [disposeLifeCycle] tears down — resolved lazily and tolerant of its
  /// absence exactly as [_syncManager] is, see [_hostManager]'s own doc comment.
  final OcptRelayHostManager? _hostManagerOverride;

  /// The subscription to [OcptProjectsManager.currentProjectStream], cancelled in
  /// [disposeLifeCycle].
  StreamSubscription<OcptOpenProjectModel?>? _currentProjectSubscription;

  /// Get [_syncManagerOverride], or the one `globalGetIt()` holds when there is an app-wide manager
  /// environment that actually registered one, or null otherwise.
  ///
  /// Unlike [_propertiesManager]/[_projectsManager], this is resolved lazily, on every access,
  /// rather than eagerly in the constructor: every other mode's own widget test (and most of this
  /// bloc's own) builds a bare `OcptWorkspaceBloc()` with no reason to ever register a sync
  /// manager of their own — this feature is not what they are testing — and an eager
  /// `globalGetIt().get<OcptSyncManager>()` would make its absence their problem anyway, exactly
  /// the failure mode `OcptSyncManager.pairingService`'s own doc comment already describes for the
  /// very same reason. [_startSyncSessionIfPaired] and [disposeLifeCycle] both simply do nothing
  /// when this is null.
  OcptSyncManager? get _syncManager {
    final override = _syncManagerOverride;
    if (override != null) {
      return override;
    }
    if (AbsGlobalManager.instance == null) {
      return null;
    }

    final managers = globalGetIt();
    return managers.isRegistered<OcptSyncManager>() ? managers.get<OcptSyncManager>() : null;
  }

  /// Get [_hostManagerOverride], or the one `globalGetIt()` holds when an app-wide manager
  /// environment
  /// actually registered one, or null otherwise — resolved lazily on every access for exactly the
  /// reasons [_syncManager]'s own doc comment gives: every other mode's widget test builds a bare
  /// [OcptWorkspaceBloc] with no reason to register a host manager, and [_maybeAutoStartHosting]
  /// and [disposeLifeCycle] both simply do nothing when this is null.
  OcptRelayHostManager? get _hostManager {
    final override = _hostManagerOverride;
    if (override != null) {
      return override;
    }
    if (AbsGlobalManager.instance == null) {
      return null;
    }

    final managers = globalGetIt();
    return managers.isRegistered<OcptRelayHostManager>()
        ? managers.get<OcptRelayHostManager>()
        : null;
  }

  /// Class constructor
  OcptWorkspaceBloc({
    OcptPropertiesManager? propertiesManager,
    OcptProjectsManager? projectsManager,
    OcptSyncManager? syncManager,
    OcptRelayHostManager? hostManager,
  }) : _logger = buildOcptLogsHelper(_loggerCategory),
       _propertiesManager = propertiesManager ?? globalGetIt().get<OcptPropertiesManager>(),
       _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _syncManagerOverride = syncManager,
       _hostManagerOverride = hostManager,
       super(const OcptWorkspaceState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptWorkspaceModeSelectedEvent>(_onModeSelected);
    on<OcptWorkspaceRevealRequestConsumedEvent>(_onRevealRequestConsumed);
    on<OcptWorkspaceEpisodeSelectedEvent>(_onEpisodeSelected);
    on<OcptWorkspaceEpisodesReloadRequestedEvent>(_onEpisodesReloadRequested);
    on<OcptWorkspacePhoneModeOrderChangedEvent>(_onPhoneModeOrderChanged);

    _currentProjectSubscription = _projectsManager.currentProjectStream.listen(
      (_) => add(const OcptWorkspaceEpisodesReloadRequestedEvent()),
    );
  }

  /// {@macro act_flutter_utility.MixinAsyncInitBloc.initAsyncBloc}
  ///
  /// Always starts the workspace on [OcptWorkspaceMode.screenplay] — a fresh [OcptWorkspaceBloc]
  /// is built every time a project opens (`workspace_page.dart`), so there is no "last mode" to
  /// resume, unlike switching between the project's own episodes, which leaves the active mode
  /// untouched (see [_onEpisodeSelected]) — and loads the open project's episodes, landing the
  /// selection on the first one (see [OcptWorkspaceState.selectedEpisodeId]'s own doc comment for
  /// why it is never restored from anywhere instead). Once [_startSyncSessionIfPaired] has had its
  /// chance to start a presence service for a paired project, this replica's resolved mode is
  /// reported to it too, so a peer already on the project sees which mode this replica opened into.
  @protected
  @override
  Future<void> initAsyncBloc({required Emitter<OcptWorkspaceState> emit}) async {
    await super.initAsyncBloc(emit: emit);

    const mode = OcptWorkspaceMode.screenplay;
    // Read before the episodes, so that nothing is awaited between reading those and showing them.
    final phoneModeOrder = ocptPhoneModeOrderOf(
      await _propertiesManager.phoneModeOrder.loadOrNull(),
    );
    final episodesRead = await _loadEpisodes();
    if (episodesRead.isError) {
      return;
    }

    emit(
      state.copyToLoaded(mode: mode, episodes: episodesRead.value!, phoneModeOrder: phoneModeOrder),
    );

    // Re-host first: a *fresh* host start's own self-seed has already started the sync session (and
    // presence) against this machine's hosted relay, so the ordinary paired-project start is
    // skipped rather than starting a second one over the same project. Re-opening a project that
    // was *already* being hosted (its relay kept running across the trip to the home screen while
    // its session was stopped with the closing database) does not self-seed again — there
    // [_maybeAutoStartHosting] reports "not freshly hosted", and the paired start below seeds a new
    // session against the local relay the project is paired to. After starting whichever session,
    // not before: `updatePresenceMode` does nothing while no presence service is running yet.
    final freshlyHosted = await _maybeAutoStartHosting();
    if (!freshlyHosted) {
      await _startSyncSessionIfPaired();
    }
    _syncManager?.updatePresenceMode(mode);

    // Not awaited: reducing pictures and copying documents takes seconds, and the workspace is
    // already usable. Asked for once the session had its chance to start, so that each copy goes to
    // the other devices.
    unawaited(
      ocptAdoptReferencedFiles(projectsManager: _projectsManager, syncManager: _syncManager),
    );
  }

  /// Re-host the open project when its own "host on launch" preference asks for it, returning
  /// whether hosting was **freshly** started by this call —
  /// [OcptRelayHostManager.maybeAutoStartHosting] itself no-ops on an unpaired project, an unset
  /// flag, or on mobile, and this additionally no-ops when no host manager is registered (every
  /// mode's own widget test) or no project is open.
  ///
  /// The return value is *fresh start*, not merely *now online*: only a fresh start's self-seed
  /// starts the sync session against the hosted relay, which is why [initAsyncBloc] then skips
  /// [_startSyncSessionIfPaired] for it. A project reopened while its relay was still up from
  /// before is already online on entry and self-seeds nothing, so this returns false and lets the
  /// ordinary paired start seed a session against the local relay. Any failure is swallowed for the
  /// very reason [_startSyncSessionIfPaired]'s is: this bloc has nothing to report it to, and
  /// hosting simply stays off, leaving the ordinary session start to take over.
  Future<bool> _maybeAutoStartHosting() async {
    final hostManager = _hostManager;
    final project = _projectsManager.currentProject;
    if (hostManager == null || project == null) {
      return false;
    }

    final wasOnline = hostManager.state is OcptRelayHostOnline;
    var isFreshStart = false;
    try {
      await hostManager.maybeAutoStartHosting(
        database: project.fileDatabase,
        projectFilePath: project.path,
        projectName: project.name,
        appVersion: _projectsManager.appVersion,
        deviceId: await _propertiesManager.loadOrCreateDeviceId(),
      );

      isFreshStart = !wasOnline && hostManager.state is OcptRelayHostOnline;
    } catch (error, stackTrace) {
      _logger.w(
        "Could not auto-start hosting for the open project: ${error.runtimeType}",
        null,
        stackTrace,
      );
    }

    return isFreshStart;
  }

  /// Start the open project's own sync session when it is paired to a relay, and do nothing at
  /// all otherwise — see this class's own doc comment for when this runs and why once is enough.
  ///
  /// A project counts as paired only when **both** halves of its pairing are still there (its own
  /// `sync_pairings` row, and the project token [OcptSyncManager.pairingService] can still read
  /// back for it) — `OcptPairingService.loadPairing`'s own doc comment. Any failure along the way
  /// (the relay unreachable, most likely) is swallowed rather than left to escape as an unhandled
  /// error: this bloc has nothing further to report it to, and the sync indicator itself already
  /// renders nothing while no session is running.
  Future<void> _startSyncSessionIfPaired() async {
    final syncManager = _syncManager;
    final project = _projectsManager.currentProject;
    if (syncManager == null || project == null) {
      return;
    }

    try {
      final database = project.fileDatabase;
      final row = await database.select(database.ocptSyncPairingsTable).getSingleOrNull();
      if (row != null) {
        final pairing = await syncManager.pairingService.loadPairing(
          database: database,
          projectId: row.projectId,
        );

        if (pairing != null) {
          final deviceId = await _propertiesManager.loadOrCreateDeviceId();
          await syncManager.startSyncSession(
            projectId: row.projectId,
            database: database,
            deviceId: deviceId,
            relayId: OcptSyncManager.relayIdFor(pairing),
            storage: syncManager.openRelayRemoteStorage(pairing, row.projectId),
            projectFilePath: project.path,
          );
        }
      }
    } catch (error, stackTrace) {
      _logger.w(
        "Could not start the sync session for the open project: ${error.runtimeType}",
        null,
        stackTrace,
      );
    }
  }

  /// Re-read the open project's episodes after [OcptProjectsManager.currentProjectStream] emits
  /// (entering or leaving a project version preview swaps the database every mode reads through).
  ///
  /// The current selection is kept when it still names one of the freshly read episodes, and falls
  /// back to the first one otherwise — the keyed remount (`OcptWorkspacePage._buildActiveMode`)
  /// then takes care of the mode itself, which is exactly right for a database that just changed
  /// under it. A read failing here is swallowed rather than left to escape as an unhandled error,
  /// most likely because the project closed while this was still queued.
  Future<void> _onEpisodesReloadRequested(
    OcptWorkspaceEpisodesReloadRequestedEvent event,
    Emitter<OcptWorkspaceState> emitter,
  ) async {
    final episodesRead = await _loadEpisodes();
    if (episodesRead.isError) {
      return;
    }

    final episodes = episodesRead.value!;
    final currentSelection = state.selectedEpisodeId;
    final stillLive = episodes.any((episode) => episode.id == currentSelection);
    final selectedEpisodeId = stillLive
        ? currentSelection
        : (episodes.isEmpty ? null : episodes.first.id);

    emitter(
      state.copyWithReloadedEpisodes(episodes: episodes, selectedEpisodeId: selectedEpisodeId),
    );
  }

  /// Apply the episode picked from the toolbar's episode selector. Nothing else about the state
  /// changes, and nothing is persisted — see [OcptWorkspaceState.selectedEpisodeId]'s own doc
  /// comment.
  Future<void> _onEpisodeSelected(
    OcptWorkspaceEpisodeSelectedEvent event,
    Emitter<OcptWorkspaceState> emitter,
  ) async {
    emitter(state.copyWithSelectedEpisode(selectedEpisodeId: event.episodeId));
  }

  /// Show the chosen order of the modes on a phone, and keep it.
  ///
  /// It is shown first: moves made in a row then show in the order they were made, and one that
  /// could not be written still holds for the session.
  Future<void> _onPhoneModeOrderChanged(
    OcptWorkspacePhoneModeOrderChangedEvent event,
    Emitter<OcptWorkspaceState> emitter,
  ) async {
    final order = event.order;
    emitter(state.copyWithPhoneModeOrder(phoneModeOrder: ocptPhoneModeOrderOf(order)));

    final isStored = order == null
        ? await _propertiesManager.phoneModeOrder.delete()
        : await _propertiesManager.phoneModeOrder.store(order);
    if (!isStored) {
      _logger.w("The order of the modes on a phone couldn't be written");
    }
  }

  /// Get the open project's live episodes, in `sortKey` order, or empty while no project is open.
  @useResult
  Future<OcptDatabaseResult<List<OcptEpisode>>> _loadEpisodes() async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return const OcptDatabaseResult(status: OcptDatabaseStatus.ok, value: []);
    }

    return _projectsManager.screenplayService.loadEpisodes(database: project.database);
  }

  /// Apply the mode selected from the bottom mode switcher, or by another mode sending the user
  /// there. Not persisted: only a project switch resets the active mode, back to
  /// [OcptWorkspaceMode.screenplay] (see [initAsyncBloc]); nothing here needs to remember what
  /// this switch picked.
  ///
  /// `event.revealRequest` is carried into the state untouched and never read here: what a mode
  /// should land on is that mode's own business, and this bloc only owns which one is active
  /// (ADR 0006). A switch that names nothing — every switch the mode switcher itself makes —
  /// clears whatever an earlier one left behind, so a request can never outlive the switch it was
  /// made for.
  ///
  /// Also reports the new mode to the running presence service, when there is one, so a peer's
  /// popover reflects it on its very next heartbeat rather than the current mode going stale until
  /// then.
  Future<void> _onModeSelected(
    OcptWorkspaceModeSelectedEvent event,
    Emitter<OcptWorkspaceState> emitter,
  ) async {
    emitter(
      state.copyWithMode(
        mode: event.mode,
        revealRequest: event.revealRequest,
        episodeId: event.episodeId,
      ),
    );
    _syncManager?.updatePresenceMode(event.mode);
  }

  /// Clear the reveal request the mode that was just opened reports having taken into account.
  ///
  /// Nothing is persisted here: a reveal is a one-shot handover between two modes of one session,
  /// not a preference. Only the mode itself is ever persisted.
  Future<void> _onRevealRequestConsumed(
    OcptWorkspaceRevealRequestConsumedEvent event,
    Emitter<OcptWorkspaceState> emitter,
  ) async => emitter(state.copyWithRevealRequestConsumed());

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    await _currentProjectSubscription?.cancel();
    // Hosting (the in-process relay) is deliberately NOT stopped here. This bloc is disposed
    // whenever the workspace page is left for the home screen, so tying hosting to its dispose made
    // simply leaving and re-entering tear the relay down and rebind it on a fresh port — dropping
    // every connected peer. Hosting is owned by `OcptRelayHostManager` across the whole time a
    // project is hosted, and stops through the hosting panel's own switch, a different project
    // being hosted, or app shutdown (`OcptRelayHostManager.disposeLifeCycle`) — never on a
    // navigation away.
    //
    // The sync session, though, is **always** stopped, even while hosting. This bloc is disposed
    // only when the open project itself is closed (the mode's back action runs
    // `OcptProjectsManager.closeCurrentProject`, which closes the project's database), and a
    // session reads and writes that database on every tick: one left running against it only throws
    // "Can't re-open a database after closing it" every push interval. The relay keeps serving
    // peers from its own store regardless, and re-opening the project seeds a fresh session against
    // it ([initAsyncBloc]).
    await _syncManager?.stopSyncSession();

    return super.disposeLifeCycle();
  }
}
