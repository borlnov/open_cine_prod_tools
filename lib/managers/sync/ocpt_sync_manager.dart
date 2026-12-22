// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_app_life_cycle_manager/act_app_life_cycle_manager.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_dart_value_keeper/act_dart_value_keeper.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_secrets_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_applied_changes_pipe.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_asset_transfer_hub.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_pending_edits_registry.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_file_probe_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_join_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_changeset_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_conflict_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_consistency_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_folder_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_merge_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_pairing_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_presence_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_project_pairing.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_relay_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_screenplay_merge_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_snapshot_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_sync_device_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_sync_session.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_asset_transfer_entry.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_presence_roster.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_project_sharing_probe.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_relay_invite.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_flow_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_session_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:uuid/uuid.dart';

/// Build the [OcptSyncManager] instance registered by the global manager.
class OcptSyncManagerBuilder extends AbsLifeCycleFactory<OcptSyncManager> {
  /// Class constructor
  const OcptSyncManagerBuilder() : super(OcptSyncManager.new);

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  @override
  Iterable<Type> dependsOn() => [
    AppLifeCycleManager,
    LoggerManager,
    OcptPropertiesManager,
    OcptProjectsManager,
    OcptSecretsManager,
  ];
}

/// Own a project's own side of the changeset engine (`docs/architecture/sync.md`): turning local
/// writes into changesets and applying incoming ones, per-column merge, the screenplay's own
/// three-way text merge, and the transport those changesets and snapshots travel over.
///
/// [changesetService]'s **inbound** half sits on top of its outbound one: [OcptMergeService], the
/// per-column resolver [changesetService].`pullAndApply` hands every incoming changeset to, is what
/// actually makes two replicas pointed at the same [OcptRemoteStorage] converge — plus the
/// [OcptRemoteStorage] seam and [OcptFolderRemoteStorage], the directory transport that exercises
/// the whole engine with no network at all and stays as the desktop fallback
/// (`docs/adr/0009-offline-first-sync-through-a-domain-blind-relay.md`) — and
/// [OcptScreenplayMergeService], the one column [OcptMergeService] hands off instead of resolving
/// generically: the merge of a screenplay's text, which the replicas exchange as revisions.
///
/// This manager depends on [OcptPropertiesManager] (the device id a changeset — and a screenplay
/// merge's own write — is stamped with) and [OcptProjectsManager] (the open project a changeset is
/// generated from and applied to, and the very [OcptProjectsManager.screenplayService] instance a
/// screenplay merge reruns its reconciliation through, so scenes/cast/coverage/breakdown stay in
/// step with whichever project is actually open) for exactly that reason, ahead of the code that
/// reads either one.
class OcptSyncManager extends AbsWithLifeCycle {
  /// The logger category linked to this manager.
  static const _loggerCategory = "sync";

  /// The service turning a replica's own un-pushed local edits into a changeset, appending it to a
  /// relay, and applying every changeset a relay holds that this replica hasn't seen yet.
  final OcptChangesetService changesetService;

  /// What the open modes hold unsaved, flushed before each changeset of another replica is
  /// applied.
  final OcptPendingEditsRegistry pendingEdits = OcptPendingEditsRegistry();

  /// The service turning a project into snapshot bytes and back — what [publishSnapshot] and
  /// [joinFromRelay] build on.
  final OcptSnapshotService snapshotService;

  /// The logger this manager writes to, and the parent of every service's and session's own.
  final LogsHelper _logger;

  /// The projects manager the conflict service borrows the screenplay save path from, when one was
  /// handed in: the registered one is resolved on first use otherwise.
  final OcptProjectsManager? _projectsManagerOverride;

  /// The properties manager the device name and id are read from, when one was handed in.
  final OcptPropertiesManager? _propertiesManagerOverride;

  /// The conflict service, built on first use and exposed through [conflictService].
  OcptConflictService? _conflictService;

  /// The consistency service, built on first use and exposed through [consistencyService].
  OcptConsistencyService? _consistencyService;

  /// The device name service, built on first use and exposed through [deviceService].
  OcptSyncDeviceService? _deviceService;

  /// The pairing service, built on first use and exposed through [pairingService].
  OcptPairingService? _pairingService;

  /// The running sync session, or null when none is running.
  OcptSyncSession? _syncSession;

  /// The transport the running session syncs over, or null when none is running.
  OcptRemoteStorage? _sessionStorage;

  /// The manager telling when the app leaves and returns to the foreground, or null to resolve the
  /// registered one when this manager starts (and to do without when there is none).
  final AppLifeCycleManager? _appLifeCycleManager;

  /// The subscription to the app's life cycle, open from [initLifeCycle] to [disposeLifeCycle].
  StreamSubscription<AppLifecycleState?>? _lifeCycleSubscription;

  /// Whether the app went to the background since it was last in the foreground: only a return
  /// after that one recovers the sync, since a window merely losing focus leaves the socket alive.
  bool _wasBackgrounded = false;

  /// This project's current presence service, or null when none is running — see
  /// [startSyncSession].
  OcptPresenceService? _presenceService;

  /// Emits this manager's sync status across the whole session lifecycle — see [syncStatusChanges].
  ///
  /// A session's own [OcptSyncSession.statusStream] only exists while that session does, so a
  /// caller reading it off the session sees nothing when a session starts or stops *after* it
  /// subscribed. This manager-level stream outlives any one session: [startSyncSession] pipes
  /// the new session's status onto it (seeded with the current one), and [stopSyncSession] closes
  /// it out with a null.
  ///
  /// It emits every value it is given, even one equal to the previous: a session reporting the
  /// same status again is still reported.
  final ValueKeeperWithStream<OcptSyncStatus?> _syncStatus;

  /// The subscription piping the running session's [OcptSyncSession.statusStream] onto
  /// [_syncStatus], cancelled when the session stops.
  StreamSubscription<OcptSyncStatus>? _sessionStatusForwarder;

  /// Carries what the sessions applied and what this replica decided itself, across the whole
  /// session lifecycle — see [appliedChanges].
  final OcptAppliedChangesPipe _appliedChanges;

  /// Emits when this replica saved something the person edited, see [localEdits].
  final StreamController<void> _localEdits = StreamController<void>.broadcast();

  /// The subscription piping the running session's [OcptSyncSession.appliedChangesStream] onto
  /// [_appliedChanges], cancelled when the session stops.
  StreamSubscription<OcptAppliedChanges>? _appliedChangesForwarder;

  /// Emits this manager's presence roster across the whole session lifecycle — the presence
  /// counterpart of [_syncStatus], for the same reason.
  final ValueKeeperWithStream<OcptPresenceRoster?> _presenceRoster;

  /// The subscription piping the running presence service's [OcptPresenceService.rosterStream] onto
  /// [_presenceRoster], cancelled when the service stops.
  StreamSubscription<OcptPresenceRoster>? _presenceRosterForwarder;

  /// The transfer of the files of owned assets beside the running session.
  late final OcptAssetTransferHub _assetTransfers = OcptAssetTransferHub(
    logger: _logger.createSubLogger(subCategory: 'asset_transfers'),
  );

  /// Get the service reading the conflicts of the open project and writing the decisions about
  /// them, built on first use for the same reason [pairingService] is: a caller with no conflict
  /// to show never needs the managers it is wired to.
  OcptConflictService get conflictService => _conflictService ??= OcptConflictService(
    logger: _logger.createSubLogger(subCategory: 'conflicts'),
    screenplayService:
        (_projectsManagerOverride ?? globalGetIt().get<OcptProjectsManager>()).screenplayService,
    deviceId: (_propertiesManagerOverride ?? globalGetIt().get<OcptPropertiesManager>())
        .loadOrCreateDeviceId,
  );

  /// Get the service reading the consistency alerts of the open project and acting on them, built
  /// on first use like [conflictService].
  OcptConsistencyService get consistencyService => _consistencyService ??= OcptConsistencyService(
    logger: _logger.createSubLogger(subCategory: 'consistency'),
    roleIndexService:
        (_projectsManagerOverride ?? globalGetIt().get<OcptProjectsManager>()).roleIndexService,
    deviceId: (_propertiesManagerOverride ?? globalGetIt().get<OcptPropertiesManager>())
        .loadOrCreateDeviceId,
  );

  /// Get the service writing this device's name into a project and reading everyone's, built on
  /// first use.
  OcptSyncDeviceService get deviceService => _deviceService ??= OcptSyncDeviceService(
    logger: _logger.createSubLogger(subCategory: 'devices'),
  );

  /// Get the service reading and writing a project's own relay pairing — what [pairProjectToRelay]
  /// saves the freshly minted pairing through before it ever talks to the relay.
  ///
  /// Built lazily, from `globalGetIt()`'s own [OcptSecretsManager], the first time it is actually
  /// read rather than in the constructor — exactly what makes that call optional: a caller with no
  /// reason to ever pair a project (most of this manager's own tests included) never needs
  /// [OcptSecretsManager] registered at all, precisely as passing [changesetService] in directly
  /// sidesteps the very same kind of `globalGetIt()` call for [OcptProjectsManager]/
  /// [OcptPropertiesManager] above. A test that does need one hands it in through the constructor
  /// instead — built over a fake secure-storage channel, exactly as
  /// `ocpt_sync_manager_snapshot_test.dart` already does for [joinFromRelay].
  OcptPairingService get pairingService => _pairingService ??= _buildPairingService();

  /// Tell whether the system's secure storage answered the last time it was asked, which sharing,
  /// joining and syncing all need to keep a project's token.
  bool get isSecureStorageAvailable => pairingService.secretsManager.isAvailable;

  /// Get this project's current sync session, or null when none is running — see
  /// [startSyncSession].
  OcptSyncSession? get syncSession => _syncSession;

  /// Get the running session's current status, or null when no session is running. The session's
  /// own
  /// status stream never replays this to a new listener — read this first to seed a fresh
  /// subscriber, exactly as `OcptSyncSession.status`'s own doc comment says.
  OcptSyncStatus? get syncStatus => _syncSession?.status;

  /// Get the sync status across the whole session lifecycle: the running session's status, then
  /// null
  /// once it stops. Unlike the running session's own status stream, which is null when no session
  /// runs, it never goes null-*valued* to mean "no stream": it is one stream that outlives every
  /// session, so a widget subscribing to it once (seeded with [syncStatus]) keeps reflecting the
  /// truth as sessions start and stop underneath it. This is what the workspace's own status
  /// indicator listens to, since its session starts only *after* the workspace has already been
  /// built.
  Stream<OcptSyncStatus?> get syncStatusChanges => _syncStatus.valueStream;

  /// Get what the running sessions applied from other replicas — the tables written and the
  /// screenplays rewritten — across the whole session lifecycle, for the modes to reload on. Like
  /// [syncStatusChanges] it outlives any one session, and never replays a past value.
  Stream<OcptAppliedChanges> get appliedChanges => _appliedChanges.stream;

  /// Emit each time this replica saves an edit of the person, with no detail of what: a listener
  /// that holds a copy of values (the conflicts) reads them again if it needs to.
  Stream<void> get localEdits => _localEdits.stream;

  /// Emit when a file of an owned asset arrived, was sent or failed, and when the transfers started
  /// or stopped with the session: whoever shows them reads [describeAssetTransfers] again.
  Stream<void> get assetTransferChanges => _assetTransfers.changes;

  /// Get the running presence service's current roster, or null when none is running.
  /// [presenceRosterStream] never replays this to a new listener — read this first to seed a fresh
  /// subscriber, exactly as [syncStatus]'s own doc comment says.
  OcptPresenceRoster? get presenceRoster => _presenceService?.roster;

  /// Get the running presence service's own roster stream, or null when none is running.
  Stream<OcptPresenceRoster>? get presenceRosterStream => _presenceService?.rosterStream;

  /// Get the presence roster across the whole session lifecycle — the presence counterpart of
  /// [syncStatusChanges], and what the workspace's own presence indicator listens to for the same
  /// reason. Seed a fresh subscriber with [presenceRoster].
  Stream<OcptPresenceRoster?> get presenceRosterChanges => _presenceRoster.valueStream;

  /// Class constructor
  ///
  /// [projectsManager] and [propertiesManager] are the injectable seams over `globalGetIt()` a test
  /// hands in instead — `OcptScreenplayMergeService` needs a real, fully-wired
  /// `OcptScreenplayService` and a real device id getter, and [OcptProjectsManager]/
  /// [OcptPropertiesManager] are where those already live, exactly the pattern
  /// `OcptProjectsManager`'s own constructor already follows for the very same services. Passing
  /// [changesetService] directly (as this class's own tests do, with a bare
  /// `OcptChangesetService()`) skips that wiring entirely. [snapshotService] defaults to a bare
  /// `OcptSnapshotService()`, which needs no wiring at all — a test passes one built over its own
  /// temporary directory instead. [pairingService] is not read here at all — see [pairingService]'s
  /// own doc comment for why that matters.
  OcptSyncManager({
    OcptProjectsManager? projectsManager,
    OcptPropertiesManager? propertiesManager,
    OcptChangesetService? changesetService,
    OcptSnapshotService? snapshotService,
    OcptPairingService? pairingService,
    OcptConflictService? conflictService,
    OcptSyncDeviceService? deviceService,
    AppLifeCycleManager? appLifeCycleManager,
  }) : this._(
         logger: buildOcptLogsHelper(_loggerCategory),
         projectsManager: projectsManager,
         propertiesManager: propertiesManager,
         changesetService: changesetService,
         snapshotService: snapshotService,
         pairingService: pairingService,
         conflictService: conflictService,
         deviceService: deviceService,
         appLifeCycleManager: appLifeCycleManager,
       );

  /// Class constructor, taking the one logger the services built here are given sub-loggers of.
  ///
  /// A constructor initializer list cannot see `this`, so the logger is built once by the public
  /// constructor and handed down as a parameter.
  OcptSyncManager._({
    required LogsHelper logger,
    required OcptProjectsManager? projectsManager,
    required OcptPropertiesManager? propertiesManager,
    required OcptChangesetService? changesetService,
    required OcptSnapshotService? snapshotService,
    required this._pairingService,
    required this._conflictService,
    required this._deviceService,
    required this._appLifeCycleManager,
  }) : _logger = logger,
       _projectsManagerOverride = projectsManager,
       _propertiesManagerOverride = propertiesManager,
       _syncStatus = ValueKeeperWithStream<OcptSyncStatus?>(value: null, emitUnchangedValue: true),
       _appliedChanges = OcptAppliedChangesPipe(
         readNameAgain: () => (projectsManager ?? globalGetIt().get<OcptProjectsManager>())
             .refreshCurrentProjectName(),
         logger: logger,
       ),
       _presenceRoster = ValueKeeperWithStream<OcptPresenceRoster?>(
         value: null,
         emitUnchangedValue: true,
       ),
       changesetService =
           changesetService ??
           OcptChangesetService(
             logger: logger.createSubLogger(subCategory: 'changeset'),
             mergeService: OcptMergeService(
               logger: logger.createSubLogger(subCategory: 'merge'),
               deviceId: (propertiesManager ?? globalGetIt().get<OcptPropertiesManager>())
                   .loadOrCreateDeviceId,
               screenplayMergeService: OcptScreenplayMergeService(
                 logger: logger.createSubLogger(subCategory: 'screenplay_merge'),
                 screenplayService: (projectsManager ?? globalGetIt().get<OcptProjectsManager>())
                     .screenplayService,
                 deviceId: (propertiesManager ?? globalGetIt().get<OcptPropertiesManager>())
                     .loadOrCreateDeviceId,
               ),
             ),
           ),
       snapshotService =
           snapshotService ??
           OcptSnapshotService(logger: logger.createSubLogger(subCategory: 'snapshot'));

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  ///
  /// Initialises the services this manager owns: the changeset service (which initialises the merge
  /// services it owns), the snapshot service, and the pairing service when one was handed in. A
  /// pairing service built lazily is initialised when it is built.
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    await changesetService.initLifeCycle();
    await snapshotService.initLifeCycle();
    await _pairingService?.initLifeCycle();
    _lifeCycleSubscription = (_appLifeCycleManager ?? _registeredLifeCycleManager())
        ?.lifeCycleStream
        .listen(_onLifeCycleChanged);

    _logger.i("The sync manager started");
  }

  /// Get the registered [AppLifeCycleManager], or null when there is none, as in a test that
  /// registers no manager at all.
  AppLifeCycleManager? _registeredLifeCycleManager() {
    if (AbsGlobalManager.instance == null || !globalGetIt().isRegistered<AppLifeCycleManager>()) {
      return null;
    }

    return globalGetIt().get<AppLifeCycleManager>();
  }

  /// Recover the running session when the app is back in the foreground after having been in the
  /// background.
  ///
  /// A locked phone suspends the app: the relay's `events` socket then dies, often without ever
  /// reporting it, and nothing but the session's own timer would notice. A mere `inactive`, which
  /// a desktop emits on every window focus change, is not a return and leaves a healthy socket
  /// alone.
  void _onLifeCycleChanged(AppLifecycleState? lifeCycleState) {
    switch (lifeCycleState) {
      case AppLifecycleState.paused || AppLifecycleState.hidden:
        _wasBackgrounded = true;
      case AppLifecycleState.resumed:
        if (_wasBackgrounded) {
          _wasBackgrounded = false;
          unawaited(_recoverSession());
        }
      case AppLifecycleState.inactive || AppLifecycleState.detached || null:
        break;
    }
  }

  /// Open the relay's events socket again, tell the peers this replica is back, then push and pull
  /// at once. Does nothing when no session runs.
  Future<void> _recoverSession() async {
    final storage = _sessionStorage;
    if (_syncSession == null || storage == null) {
      return;
    }

    _logger.i("The app is back in the foreground, recovering the sync");
    if (storage is OcptRelayRemoteStorage) {
      storage.reconnectEventsSocket();
    }
    _presenceService?.beatNow();
    try {
      await syncNow();
    } on Object catch (error, stackTrace) {
      _logger.w("The sync on the app's return failed", null, stackTrace);
      _logger.d("${error.runtimeType}");
    }
  }

  /// Open the relay transport [pairing] describes, for [projectId].
  ///
  /// [enrolmentSecret] is only ever needed the first time [projectId] is pushed to a relay that
  /// has never heard of it — see [OcptRelayRemoteStorage]'s own constructor doc comment for why a
  /// previously paired project simply does not pass one.
  OcptRemoteStorage openRelayRemoteStorage(
    OcptProjectPairing pairing,
    String projectId, {
    String? enrolmentSecret,
  }) => OcptRelayRemoteStorage(
    logger: _logger.createSubLogger(subCategory: 'relay_storage'),
    relayBaseUri: pairing.relayBaseUri,
    projectId: projectId,
    token: pairing.token,
    enrolmentSecret: enrolmentSecret,
  );

  /// Pair [projectId] to the relay at [relayBaseUri], push this replica's own edits to create it
  /// there, publish a first snapshot so a joiner can bootstrap, and start the ongoing sync
  /// session — the create-and-share orchestration the Partager screen's "pair and create on the
  /// relay" action calls, returning the invite that screen renders as a QR code.
  ///
  /// In order:
  ///
  /// 1. Mints a fresh project token — full-entropy machine output (a plain `Uuid().v4()`), never
  ///    typed by a human, as a project token always is (as opposed to [enrolmentSecret], the
  ///    instance-wide secret handed to this call, never minted by it).
  /// 2. Saves [projectId]'s pairing to [relayBaseUri] with that token through [pairingService],
  ///    before the relay has even heard of the project — so a failure past this point still leaves
  ///    the pairing recorded, exactly as a real pairing that a later retry (or a manual re-pair)
  ///    can reuse rather than minting a second token.
  /// 3. Opens the relay transport with [openRelayRemoteStorage], carrying [enrolmentSecret] so the
  ///    very first append below is allowed to create [projectId] on that relay.
  /// 4. Forgets what this replica exchanged with the same relay address before
  ///    ([OcptChangesetService.forgetRelay]), since [projectId] is new there, then pushes
  ///    [database]'s own un-pushed local edits to that transport
  ///    ([OcptChangesetService.pushLocalEdits]) — the append that actually creates the project on
  ///    the relay.
  /// 5. Reads how far this replica's file already reflects the relay's log
  ///    ([OcptChangesetService.appliedSequence]) and [publishSnapshot]s the project as of that
  ///    position, so the relay only ever prunes what the snapshot covers.
  /// 6. [startSyncSession]s against the same transport for the ongoing sync — [enrolmentSecret]
  ///    being sent again on whatever it appends from here on is harmless, per
  ///    [openRelayRemoteStorage]'s own doc comment.
  ///
  /// A step the relay refuses or cannot be reached for is answered as [OcptSyncFlowStatus.rejected]
  /// or [OcptSyncFlowStatus.unreachable] (the detail in the result's `extraInfo`), and any other
  /// failure (the database, the packaging of the snapshot) still propagates to the caller. Either
  /// way no sync session is left dangling: [startSyncSession] is the last step, so a failure
  /// anywhere before it never starts one at all.
  Future<ResultWithStatus<OcptSyncFlowStatus, OcptRelayInvite>> pairProjectToRelay({
    required OcptProjectDatabase database,
    required String projectId,
    required String projectFilePath,
    required String projectName,
    required String appVersion,
    required Uri relayBaseUri,
    required String enrolmentSecret,
    required String deviceId,
  }) async {
    final token = const Uuid().v4();

    await pairingService.savePairing(
      database: database,
      projectId: projectId,
      relayBaseUri: relayBaseUri,
      token: token,
    );

    final pairing = OcptProjectPairing(relayBaseUri: relayBaseUri, token: token);
    final relayId = relayIdFor(pairing);
    final storage = openRelayRemoteStorage(pairing, projectId, enrolmentSecret: enrolmentSecret);

    // The project id is new, so the relay holds nothing of it whatever this replica exchanged
    // with the same address before.
    await changesetService.forgetRelay(database: database, relayId: relayId);
    final pushed = await changesetService.pushLocalEdits(
      database: database,
      storage: storage,
      relayId: relayId,
      deviceId: deviceId,
    );
    if (!pushed.status.isSuccess) {
      return ResultWithStatus(
        status: OcptSyncJoinOps.flowStatusOf(pushed.status),
        extraInfo: pushed.extraInfo,
      );
    }

    final sequenceUpTo = await changesetService.appliedSequence(
      database: database,
      relayId: relayId,
    );
    final published = await publishSnapshot(
      storage: storage,
      projectFilePath: projectFilePath,
      projectName: projectName,
      appVersion: appVersion,
      sequenceUpTo: sequenceUpTo,
    );
    if (!published.status.isSuccess) {
      return ResultWithStatus(status: published.status, extraInfo: published.extraInfo);
    }

    await startSyncSession(
      projectId: projectId,
      database: database,
      deviceId: deviceId,
      relayId: relayId,
      storage: storage,
      projectFilePath: projectFilePath,
    );

    _logger.i("A project was paired with a relay: $projectId");

    return ResultWithStatus(
      status: OcptSyncFlowStatus.ok,
      value: OcptRelayInvite(relayBaseUri: relayBaseUri, projectId: projectId, token: token),
    );
  }

  /// Re-point [projectId] at a new relay (typically the on-set relay), reusing its **existing**
  /// project token, push this replica's own edits to create it there, publish a fresh snapshot so
  /// the next joiner bootstraps against [relayBaseUri], and restart the ongoing sync session —
  /// the "Changer de relais" flow's own orchestration.
  ///
  /// This is [pairProjectToRelay] with exactly one difference: it never mints a token. Where
  /// [pairProjectToRelay] creates a brand new pairing (a fresh [Uuid] token for a project never
  /// paired before), this recovers [projectId]'s current token from its existing pairing and
  /// carries that same token forward to [relayBaseUri] — a project keeps one project token for its
  /// whole life, whichever relay currently holds it. [enrolmentSecret] here is the *set relay's*
  /// own instance-wide secret (the one scanned off its `ocpt://relay` enrolment QR,
  /// `OcptRelayEnrolment`), not the token: it plays exactly the role [pairProjectToRelay]'s own
  /// [enrolmentSecret] plays for the very first relay.
  ///
  /// This returns nothing, unlike [pairProjectToRelay]: the caller already holds the enrolment
  /// information it needs to show the next QR (the operator typed or scanned [relayBaseUri] and
  /// [enrolmentSecret] to get here), so there is nothing new to hand back.
  ///
  /// In order:
  ///
  /// 1. Loads [projectId]'s current pairing through [pairingService]. A null pairing means
  ///    [projectId] was never paired to any relay — re-pointing has no existing token to reuse, so
  ///    this answers [OcptSyncFlowStatus.notPaired] rather than silently minting one (that is what
  ///    [pairProjectToRelay] is for).
  /// 2. Re-saves [projectId]'s pairing through [pairingService], to the new [relayBaseUri] but with
  ///    the very same token — [OcptPairingService.savePairing] upserts by [projectId], so this
  ///    overwrites the single `sync_pairings` row in place rather than adding a second one.
  /// 3. Opens the relay transport with [openRelayRemoteStorage], carrying [enrolmentSecret] so the
  ///    very first append below is allowed to create [projectId] on that relay, exactly as
  ///    [pairProjectToRelay] does for a brand new one.
  /// 4. Pushes [database]'s own un-pushed local edits to that transport
  ///    ([OcptChangesetService.pushLocalEdits]).
  /// 5. Reads how far this replica's file already reflects the relay's log
  ///    ([OcptChangesetService.appliedSequence]) and [publishSnapshot]s the project as of that
  ///    position, so the relay only ever prunes what the snapshot covers.
  /// 6. [startSyncSession]s against the same transport for the ongoing sync.
  ///
  /// [relayIdFor] keys a pairing's delivery cursor by relay base URL, so re-pointing to a
  /// different [relayBaseUri] deliberately starts a fresh cursor rather than reusing the old
  /// relay's — the same project living behind two relays (say, the prep relay and the set relay)
  /// keeps one delivery cursor per relay, per [relayIdFor]'s own doc comment, and re-pointing back
  /// to a relay this replica has talked to before simply resumes that relay's own cursor.
  ///
  /// Fails exactly as [pairProjectToRelay] does, and leaves no sync session dangling for the same
  /// reason.
  Future<StatusWithExtraInfo<OcptSyncFlowStatus>> repointProjectToRelay({
    required OcptProjectDatabase database,
    required String projectId,
    required String projectFilePath,
    required String projectName,
    required String appVersion,
    required Uri relayBaseUri,
    required String enrolmentSecret,
    required String deviceId,
  }) async {
    final pairing = await pairingService.loadPairing(database: database, projectId: projectId);
    if (pairing == null) {
      // Re-pointing only ever moves an already-paired project to a new relay; pairing a new one is
      // [pairProjectToRelay]'s job.
      return const StatusWithExtraInfo(status: OcptSyncFlowStatus.notPaired);
    }
    final token = pairing.token;

    await pairingService.savePairing(
      database: database,
      projectId: projectId,
      relayBaseUri: relayBaseUri,
      token: token,
    );

    final newPairing = OcptProjectPairing(relayBaseUri: relayBaseUri, token: token);
    final relayId = relayIdFor(newPairing);
    final storage = openRelayRemoteStorage(newPairing, projectId, enrolmentSecret: enrolmentSecret);

    final pushed = await changesetService.pushLocalEdits(
      database: database,
      storage: storage,
      relayId: relayId,
      deviceId: deviceId,
    );
    if (!pushed.status.isSuccess) {
      return StatusWithExtraInfo(
        status: OcptSyncJoinOps.flowStatusOf(pushed.status),
        extraInfo: pushed.extraInfo,
      );
    }

    final sequenceUpTo = await changesetService.appliedSequence(
      database: database,
      relayId: relayId,
    );
    final published = await publishSnapshot(
      storage: storage,
      projectFilePath: projectFilePath,
      projectName: projectName,
      appVersion: appVersion,
      sequenceUpTo: sequenceUpTo,
    );
    if (!published.status.isSuccess) {
      return published;
    }

    await startSyncSession(
      projectId: projectId,
      database: database,
      deviceId: deviceId,
      relayId: relayId,
      storage: storage,
      projectFilePath: projectFilePath,
    );

    _logger.i("A project was re-pointed at another relay: $projectId");

    return const StatusWithExtraInfo(status: OcptSyncFlowStatus.ok);
  }

  /// Package the project at [projectFilePath] as a snapshot and upload it to [storage].
  ///
  /// This is what lets a joiner bootstrap against an otherwise-empty relay
  /// (the first device to append uploads a snapshot) and what a restore publishes through instead
  /// of a changeset — the Partager screen and the restore flow call this rather than talking to
  /// [snapshotService] or [storage] themselves.
  ///
  /// [sequenceUpTo] is the caller's own delivery cursor at the moment it decides to publish: the
  /// position in [storage]'s changeset log this snapshot already reflects, exactly as
  /// [OcptSnapshotDescriptor.sequenceUpTo]'s own doc comment describes.
  ///
  /// Answers [OcptSyncFlowStatus.rejected] or [OcptSyncFlowStatus.unreachable] when [storage]
  /// cannot take the upload, and [OcptSyncFlowStatus.snapshotFailed] when the project cannot be
  /// packaged.
  Future<StatusWithExtraInfo<OcptSyncFlowStatus>> publishSnapshot({
    required OcptRemoteStorage storage,
    required String projectFilePath,
    required String projectName,
    required String appVersion,
    required OcptSequenceNumber sequenceUpTo,
  }) async {
    final built = await snapshotService.buildSnapshot(
      projectFilePath: projectFilePath,
      projectName: projectName,
      appVersion: appVersion,
      sequenceUpTo: sequenceUpTo,
    );
    final snapshot = built.value;
    if (!built.status.isSuccess || snapshot == null) {
      return const StatusWithExtraInfo(status: OcptSyncFlowStatus.snapshotFailed);
    }
    final (descriptor, bytes) = snapshot;

    final uploaded = await storage.uploadSnapshot(descriptor, bytes);
    if (!uploaded.status.isSuccess) {
      return StatusWithExtraInfo(
        status: OcptSyncJoinOps.flowStatusOf(uploaded.status),
        extraInfo: uploaded.extraInfo,
      );
    }

    _logger.i("A snapshot was published to the relay");

    return const StatusWithExtraInfo(status: OcptSyncFlowStatus.ok);
  }

  /// Fetch [storage]'s latest snapshot and materialise it as a new project under
  /// [parentDirectoryPath], pairing that new project with the relay [storage] talks to before
  /// handing back the `.ocpt` path it landed at.
  ///
  /// Answers [OcptSyncFlowStatus.emptyRelay] when [storage] holds no snapshot yet — an empty relay
  /// is not something to join, only to create (the Partager flow does that, by publishing the
  /// first one through [publishSnapshot]) — and [OcptSyncFlowStatus.rejected] or
  /// [OcptSyncFlowStatus.unreachable] when it cannot be asked at all. A snapshot that does not
  /// match its digest, cannot be unpacked or carries no pairing row of its own answers
  /// [OcptSyncFlowStatus.snapshotFailed].
  ///
  /// **How the project id, the relay address and the token are obtained**, since the newly
  /// materialised project has never been opened and so cannot be asked: the relay address and the
  /// token are exactly what the caller already used to build [storage] in the first place (the
  /// invite `{relayBaseUri, projectId, token}` the QR/manual-entry Rejoindre screen reads), so they
  /// are taken as plain parameters here rather than guessed back out of [storage], which — typed
  /// only as [OcptRemoteStorage] — carries neither. The **project id**, on the other hand, does not
  /// need to be carried by the invite at all: a snapshot is a package built off the sharer's own
  /// project file, and by the time anyone can publish one, the sharer's project already carries its
  /// own `sync_pairings` row — written by the very act of pairing that let them publish to this
  /// relay to begin with. That row travels inside the snapshot precisely as every other row does,
  /// so it is read back off the freshly materialised project itself, and the same value is written
  /// into this replica's own pairing, keeping every replica of the same project keyed by the same
  /// relay-side id.
  Future<ResultWithStatus<OcptSyncFlowStatus, String>> joinFromRelay({
    required OcptRemoteStorage storage,
    required String parentDirectoryPath,
    required OcptPairingService pairingService,
    required Uri relayBaseUri,
    required String token,
  }) => OcptSyncJoinOps.joinFromRelay(
    storage: storage,
    snapshotService: snapshotService,
    parentDirectoryPath: parentDirectoryPath,
    pairingService: pairingService,
    relayBaseUri: relayBaseUri,
    token: token,
    logger: _logger,
  );

  /// Tell how the project file at [projectFilePath] is shared: not at all, hosted on this machine
  /// or synced through a relay hosted elsewhere, with the project's relay-side id when it is
  /// paired.
  ///
  /// A read-only look at the file (see `OcptSyncFileProbeOps.probe` for the rule), which never
  /// opens it through the project database: a missing or unreadable file reads as not shared.
  OcptProjectSharingProbe probeProjectSharing({required String projectFilePath}) =>
      OcptSyncFileProbeOps.probe(projectFilePath, _logger);

  /// Pair the project already on this device at [projectFilePath] with the relay [relayBaseUri],
  /// saving [token] for it exactly as [joinFromRelay] does for a project it just materialised.
  ///
  /// Answers [OcptSyncFlowStatus.snapshotFailed] when the file carries no pairing row of its own to
  /// take the project id from, and [OcptSyncFlowStatus.secureStorageUnavailable] when the token
  /// cannot be kept.
  Future<StatusWithExtraInfo<OcptSyncFlowStatus>> pairExistingProject({
    required String projectFilePath,
    required OcptPairingService pairingService,
    required Uri relayBaseUri,
    required String token,
  }) => OcptSyncJoinOps.pairExistingProject(
    projectFilePath: projectFilePath,
    pairingService: pairingService,
    relayBaseUri: relayBaseUri,
    token: token,
  );

  /// Start keeping [projectId] in sync against [storage], replacing whatever session was running
  /// before ([stopSyncSession] runs first, so calling this twice in a row is always safe).
  ///
  /// This is called **explicitly** by whoever decides a project should be syncing right now — the
  /// workspace, once it opens a paired project — never implicitly from a project-open lifecycle
  /// hook: this manager has no opinion on when a project deserves a session, only on how to run
  /// one.
  ///
  /// [database] must be [projectId]'s **writable** file
  /// (`OcptOpenProjectModel.fileDatabase`), never a read-only preview — see
  /// `OcptSyncSession`'s own doc comment. [relayId] is normally [relayIdFor] against the pairing
  /// [storage] itself came from ([openRelayRemoteStorage]'s own caller already has that pairing in
  /// hand); a caller syncing over an [OcptFolderRemoteStorage] instead picks its own stable id,
  /// since a directory has no URL to derive one from.
  ///
  /// With [projectFilePath], the path of the project file, it also starts the transfers of an
  /// [OcptAssetTransferHub] over the same [storage]: the files of the owned assets (the
  /// continuity photos) move between this replica and the relay, and catch up each time the session
  /// is back in sync. See [announceAssetAdded], [prefetchAssets], [requestAssetImage] and
  /// [describeAssetTransfers].
  ///
  /// Also starts an [OcptPresenceService] over the very same [storage] and [deviceId] — see
  /// [presenceRoster]/[presenceRosterStream]/[updatePresenceMode]. [presenceHeartbeatInterval] and
  /// [presencePeerTimeout] default exactly as [pushInterval] does, for the same reason: a test
  /// hands in much shorter ones so its own timer-driven assertions do not have to wait out the real
  /// defaults.
  Future<void> startSyncSession({
    required String projectId,
    required OcptProjectDatabase database,
    required String deviceId,
    required String relayId,
    required OcptRemoteStorage storage,
    String? projectFilePath,
    Duration pushInterval = ocptDefaultSyncPushInterval,
    Duration presenceHeartbeatInterval = ocptDefaultPresenceHeartbeatInterval,
    Duration presencePeerTimeout = ocptDefaultPresencePeerTimeout,
  }) async {
    await stopSyncSession();

    final session = OcptSyncSession(
      logger: _logger.createSubLogger(subCategory: 'session'),
      projectId: projectId,
      database: database,
      deviceId: deviceId,
      relayId: relayId,
      storage: storage,
      changesetService: changesetService,
      pushInterval: pushInterval,
      deviceService: deviceService,
      deviceName: _loadDeviceName,
      beforeApply: pendingEdits.flushAll,
    );
    _syncSession = session;
    _sessionStorage = storage;

    // Listened to before the session starts: its first run may already apply what the relay
    // holds, which the modes have to reload on.
    _appliedChangesForwarder = session.appliedChangesStream.listen(_appliedChanges.add);
    final started = await session.start();
    if (!started.isSuccess) {
      // A session built a few lines above has never run, so this cannot happen; were it to, there
      // would be nothing more to set up around a session that is not ours to start.
      _logger.w("The sync session of project $projectId could not be started: $started");
      return;
    }
    // Pipe the new session's status onto the manager-level stream, seeded with the current one, so
    // an indicator built before this session started still learns about it — see
    // [_syncStatus].
    _sessionStatusForwarder = session.statusStream.listen((status) => _syncStatus.value = status);
    _syncStatus.value = session.status;

    final presenceService = OcptPresenceService(
      logger: _logger.createSubLogger(subCategory: 'presence'),
      storage: storage,
      deviceId: deviceId,
      heartbeatInterval: presenceHeartbeatInterval,
      peerTimeout: presencePeerTimeout,
    );
    _presenceService = presenceService;

    await presenceService.initLifeCycle();
    await presenceService.start();
    _presenceRosterForwarder = presenceService.rosterStream.listen(
      (roster) => _presenceRoster.value = roster,
    );
    _presenceRoster.value = presenceService.roster;

    if (projectFilePath != null) {
      await _assetTransfers.start(
        session: session,
        database: database,
        projectFilePath: projectFilePath,
        storage: storage,
        deviceId: deviceId,
      );
    }

    _logger.i("A sync session started for project $projectId");
  }

  /// Send the files of the owned asset [assetId], whose row was just written: its thumbnail, then
  /// the changesets, then its image. Answers once they went or could not. Without transfers the
  /// changesets alone are pushed, and a project that is not shared pushes nothing. It never throws.
  Future<void> announceAssetAdded(String assetId) =>
      _assetTransfers.announceAssetAdded(assetId, pushChangesets: pushLocalEditsNow);

  /// Fetch ahead the images of the owned assets [assetIds], replacing the ones named before: what a
  /// mode calls for the photos it is about to show. Does nothing for a project that is not shared.
  void prefetchAssets(Set<String> assetIds) => _assetTransfers.prefetch(assetIds);

  /// Fetch the image of the owned asset [assetId] now, and answer how it came out. A project that
  /// is not shared answers [OcptBlobStatus.unsupported].
  Future<OcptBlobStatus> requestAssetImage(String assetId) => _assetTransfers.requestImage(assetId);

  /// Describe what a device shows of the files of the owned assets of [database], the file of the
  /// project at [projectFilePath]: which are on it, which are on their way, which the relay does
  /// not hold. A project with no running session is described as not shared.
  Future<OcptAssetTransferOverview> describeAssetTransfers({
    required OcptProjectDatabase database,
    required String projectFilePath,
  }) => _assetTransfers.describe(database: database, projectFilePath: projectFilePath);

  /// Store [name] as the name of this device, once per app, and write it into the project the
  /// running session keeps in sync, when there is one. A blank [name] forgets the name.
  Future<void> setDeviceName(String name) async {
    await (_propertiesManagerOverride ?? globalGetIt().get<OcptPropertiesManager>())
        .storeDeviceName(name);
    await _syncSession?.prepareDevice();
  }

  /// Announce on [localEdits] that this replica saved something the person typed or picked, so that
  /// what shows the open conflicts reads them again, since the value in place may have moved.
  void announceLocalEdit() {
    if (!_localEdits.isClosed) {
      _localEdits.add(null);
    }
  }

  /// Announce on [appliedChanges] that this replica itself changed [changes], so that the modes
  /// that read what they show again do so for a local decision as they do for a sync.
  void announceLocalChanges(OcptAppliedChanges changes) {
    _appliedChanges.add(changes);
  }

  /// Get the name this person gave this device, or null when they gave none.
  Future<String?> loadDeviceName() => _loadDeviceName();

  /// Unpair [projectId] from whatever relay it was synced through — the Partager screen's own
  /// "stop sharing" action, once the page's own `OcptConfirmDialog` has confirmed it.
  ///
  /// [stopSyncSession] first, since a session kept running against a pairing whose token has just
  /// been deleted from secure storage would only fail on its very next push; then
  /// [pairingService].`clearPairing` removes [database]'s own `sync_pairings` row and the project
  /// token it named, leaving [projectId] exactly as unpaired as a project that never talked to a
  /// relay at all.
  Future<void> unpairProject({
    required OcptProjectDatabase database,
    required String projectId,
  }) async {
    await stopSyncSession();
    await pairingService.clearPairing(database: database, projectId: projectId);
  }

  /// Get the relay-side project id [database]'s own single `sync_pairings` row carries, or null
  /// when
  /// the project is not paired to any relay yet — the read `OcptRelayHostManager` uses to decide
  /// between re-pointing an already-paired project at its own hosted relay and pairing a
  /// never-paired one afresh.
  ///
  /// Read straight off the table, exactly as `OcptSyncJoinOps.readSnapshottedProjectId` is,
  /// rather than through [OcptPairingService.loadPairing]: that also requires the project's token
  /// to already sit in secure storage and returns no project id of its own, where here only the id
  /// is wanted, whether or not the token half is present.
  Future<String?> loadPairedProjectId(OcptProjectDatabase database) async {
    final row = await database.select(database.ocptSyncPairingsTable).getSingleOrNull();

    return row?.projectId;
  }

  /// Stop the current sync session, if any — cancels its timer and its `newWorkStream` subscription
  /// and close its status stream — and dispose the current presence service
  /// alongside it, if any (which stops it). Safe to call with no session (or presence service)
  /// running.
  ///
  /// Closes the manager-level [syncStatusChanges]/[presenceRosterChanges] out with a null, so an
  /// indicator listening to them hides again when the session ends, and stops forwarding the
  /// now-dead session's own streams onto them.
  Future<void> stopSyncSession() async {
    final hadSession = _syncSession != null;

    await _sessionStatusForwarder?.cancel();
    _sessionStatusForwarder = null;
    await _appliedChangesForwarder?.cancel();
    _appliedChangesForwarder = null;
    await _presenceRosterForwarder?.cancel();
    _presenceRosterForwarder = null;

    await _assetTransfers.stop();

    final session = _syncSession;
    _syncSession = null;
    _sessionStorage = null;
    await session?.stop();

    final presenceService = _presenceService;
    _presenceService = null;
    await presenceService?.disposeLifeCycle();

    if (hadSession) {
      _syncStatus.value = null;
      _presenceRoster.value = null;
      _logger.i("The sync session stopped");
    }
  }

  /// Run a sync right now against the running session, on demand — what the status indicator's
  /// tap calls. Answers [OcptSyncSessionStatus.notRunning] when no session is running.
  Future<OcptSyncSessionStatus> syncNow() async {
    final session = _syncSession;
    if (session == null) {
      return OcptSyncSessionStatus.notRunning;
    }

    await session.syncNow();

    return OcptSyncSessionStatus.ok;
  }

  /// Push this replica's pending local edits right now, without the delay that lets a burst of
  /// typing settle first: what a discrete gesture, whose effect the other devices have to follow
  /// within a second, calls once it wrote. Does nothing when no session is running (a project that
  /// is not paired, a read-only preview, no project open); see
  /// `OcptSyncSession.pushLocalEditsNow`.
  Future<void> pushLocalEditsNow() async {
    await _syncSession?.pushLocalEditsNow();
  }

  /// Tell the running presence service this replica's own [mode] just changed, so it reaches
  /// every peer on the very next heartbeat rather than waiting for the current one to age. Does
  /// nothing when no presence service is running.
  void updatePresenceMode(OcptWorkspaceMode mode) => _presenceService?.updateMode(mode);

  /// Get the name this person gave this device, or null when they gave none.
  Future<String?> _loadDeviceName() =>
      (_propertiesManagerOverride ?? globalGetIt().get<OcptPropertiesManager>()).loadDeviceName();

  /// Build the lazily created [pairingService] and initialise it.
  ///
  /// The getter cannot wait, so the initialisation is not awaited: the service's own
  /// `initLifeCycle()` does nothing today, and one that ever does must be built eagerly instead.
  OcptPairingService _buildPairingService() {
    final service = OcptPairingService(
      logger: _logger.createSubLogger(subCategory: 'pairing'),
      secretsManager: globalGetIt().get<OcptSecretsManager>(),
    );
    unawaited(service.initLifeCycle());
    return service;
  }

  /// Get the stable id [changesetService] keys a pairing's own delivery cursor by
  /// (`sync_relay_cursors.relayId`): [pairing]'s relay base URL, stringified.
  ///
  /// This has to stay stable for as long as a project is paired with the same relay — restarting or
  /// re-pairing to the very same address must not reset the cursor — and differ between two
  /// different relays, since a device keeps one delivery cursor per relay and the same project can
  /// live behind two relays in one day (the prep relay and the set relay). The relay base URL
  /// already has exactly that shape, so nothing further is minted or stored for it.
  static String relayIdFor(OcptProjectPairing pairing) => pairing.relayBaseUri.toString();

  /// {@macro act_life_cycle.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    _logger.i("The sync manager is being disposed");
    await _lifeCycleSubscription?.cancel();
    _lifeCycleSubscription = null;
    await stopSyncSession();
    await _syncStatus.disposeLifeCycle();
    await _appliedChanges.close();
    await _localEdits.close();
    await _assetTransfers.dispose();
    await _presenceRoster.disposeLifeCycle();
    await _pairingService?.disposeLifeCycle();
    await snapshotService.disposeLifeCycle();
    await changesetService.disposeLifeCycle();

    return super.disposeLifeCycle();
  }
}
