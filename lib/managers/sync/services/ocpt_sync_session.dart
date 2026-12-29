// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_dart_value_keeper/act_dart_value_keeper.dart';
import 'package:drift/drift.dart' show TableUpdate, TableUpdateQuery;
import 'package:flutter/foundation.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/ocpt_diagnostics_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_changeset_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_history_erasure_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_sync_device_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_merge_failure.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_parked.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_status.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_sync_transport_failure.dart';
import 'package:open_cine_prod_tools/types/ocpt_diagnostics_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_diagnostics_level.dart';
import 'package:open_cine_prod_tools/types/ocpt_remote_storage_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_session_status.dart';

/// How often [OcptSyncSession] runs [OcptChangesetService.syncOnce] on its own timer, with no
/// [OcptRemoteStorage.newWorkStream] ping and no [OcptSyncSession.syncNow] call from the user — the
/// long-interval fallback that gets this replica's own edits to the relay should the watch on its
/// own writes miss one, now that a local write and the `newWorkStream` ping are what drive an
/// ordinary sync rather than this timer.
const ocptDefaultSyncPushInterval = Duration(seconds: 60);

/// How long [OcptSyncSession] waits after the last local write before it pushes, so that a burst of
/// typing goes out once it pauses rather than once per keystroke.
const ocptDefaultLocalEditPushDelay = Duration(seconds: 2);

/// The longest [OcptSyncSession] holds a local write back from the relay while writes keep coming,
/// so that continuous typing still goes out every few seconds.
const ocptDefaultLocalEditPushMaxWait = Duration(seconds: 5);

/// Keep one project's replica converging against one relay for as long as it runs — the driver
/// `OcptSyncManager.startSyncSession` hands back so a paired project keeps itself in sync for as
/// long as it is open, with no further attention from anything above it. This class does not decide
/// *when* a project should be syncing — the workspace does that explicitly, once it opens or closes
/// a paired project.
///
/// [OcptChangesetService.syncOnce] — its existing push-then-pull, unchanged — runs three ways
/// against the very same [database], [relayId] and [deviceId]: once immediately from [start];
/// again every time [storage]'s [OcptRemoteStorage.newWorkStream] pings, since that is another
/// replica saying it just pushed something (though that path runs
/// [OcptChangesetService.pullAndApply] alone — there is nothing of this replica's own left to push
/// that the ping itself would know about); shortly after this replica itself writes to [database]
/// — [localEditPushDelay] after the last write of a burst, and no later than
/// [localEditPushMaxWait] after its first — so a local edit reaches the relay within seconds; and
/// on its own timer, every [pushInterval], the fallback that gets this replica's own edits to the
/// relay whatever happened to the watch on [database]. [syncNow] runs a fifth, on demand — what the
/// status indicator's tap calls. What a run itself writes into [database] while it applies another
/// replica's changes never schedules a push.
///
/// [database] is always the project's **writable** file (`OcptOpenProjectModel.fileDatabase`),
/// never a read-only preview: an incoming merge must land on the working copy even while the user
/// reads an old version, as the sync design requires (`docs/architecture/sync.md`). This class
/// never reads [database] itself beyond what [changesetService] already does — it only ever hands
/// it along.
///
/// Every run updates [status] and broadcasts it on [statusStream]: [OcptSyncStatusSyncing] while it
/// runs, then [OcptSyncStatusInSync] on success. A run never lets its exception escape this class:
/// an [OcptSyncError] — the relay itself rejecting the request, a bad token or a stale cursor —
/// becomes [OcptSyncStatusError] carrying its message; anything else (a refused connection, a
/// timeout, a dropped socket) is read as a reachability problem and becomes
/// [OcptSyncStatusOffline], carrying how many of this replica's own edits are still waiting to be
/// pushed when [OcptChangesetService.countUnpushedEdits] can say so. [statusStream] never replays
/// its current value to a late subscriber — no ACT stream does (`CLAUDE.md`'s own pitfalls list) —
/// so a caller seeds its own first render from [status] before it ever listens.
///
/// Whatever a run applied from another replica is announced on [appliedChangesStream], for the
/// modes to reload on. What a merge set aside is not kept here: it is written to `sync_conflicts`,
/// a synchronised table, so it survives the session. This class builds no UI of its own.
class OcptSyncSession extends AbsOcptService {
  /// The project this session keeps in sync.
  final String projectId;

  /// The project's own writable file — see this class's own doc comment for why this may never be
  /// a preview.
  final OcptProjectDatabase database;

  /// This replica's own id, the same one every changeset it pushes is stamped with.
  final String deviceId;

  /// The id [OcptChangesetService] keys this session's own delivery cursor by
  /// (`sync_relay_cursors.relayId`) — stable for as long as [storage] points at the same relay, and
  /// different from any other relay's own id, since a device keeps one delivery cursor per relay
  /// and the same project can live behind two relays in one day (the prep relay and the set relay).
  /// `OcptSyncManager.relayIdFor` is how a caller derives this for a real pairing.
  final String relayId;

  /// The transport this session pushes to and pulls from.
  final OcptRemoteStorage storage;

  /// The engine actually doing the push and the pull; `OcptSyncManager` hands this session its own
  /// instance, already wired to a real screenplay merge service and device id getter.
  final OcptChangesetService changesetService;

  /// How often this session runs [OcptChangesetService.syncOnce] on its own timer, as a fallback.
  final Duration pushInterval;

  /// How long after the last local write this session pushes.
  final Duration localEditPushDelay;

  /// How long after the first write of a burst this session pushes at the latest.
  final Duration localEditPushMaxWait;

  /// The service writing this replica's name into the project, or null for a session that does
  /// not name its device.
  final OcptSyncDeviceService? deviceService;

  /// Resolves the name this replica's person gave their device, or null when there is none.
  final Future<String?> Function()? deviceName;

  /// Called before each changeset is applied, to write what the person has typed and not saved
  /// yet, or null when nothing needs it.
  final Future<void> Function()? beforeApply;

  /// Publishes the full copy of the project that replaces the one held while the history is
  /// cleaned, or null for a session that cannot, which then never cleans it.
  final OcptHistoryCopyPublisher? publishHistoryCopy;

  /// What cleans the history the transport keeps of the data of the deleted people.
  final OcptHistoryErasureService _historyErasure;

  /// The cleaning of the history in flight, or null when none is.
  Future<void>? _historyPass;

  /// The current status, exposed through [status] and [statusStream].
  ///
  /// It emits every value it is given, even one equal to the previous: a run reporting the same
  /// status again is still reported.
  final ValueKeeperWithStream<OcptSyncStatus> _status;

  /// Whether [_status] has been disposed by [stop], after which it must not be written to.
  bool _isStatusClosed;

  /// What the runs applied, announced through [appliedChangesStream].
  final StreamController<OcptAppliedChanges> _appliedChanges;

  /// The subscription to the new work the storage announces, or null while the session is stopped.
  StreamSubscription<void>? _newWorkSubscription;

  /// The timer of the periodic sync, or null while the session is stopped.
  Timer? _pushTimer;

  /// The subscription to the writes made to [database], or null while the session is stopped.
  StreamSubscription<Set<TableUpdate>>? _localWritesSubscription;

  /// The timer that pushes once the writes have paused, or null when none is waiting.
  Timer? _localEditDelayTimer;

  /// The timer that pushes at the latest when writes keep coming, or null when none is waiting.
  Timer? _localEditMaxWaitTimer;

  /// How many of this session's own runs are in flight: what they write is not a local edit.
  int _runsInFlight;

  /// The runs in flight, so that [pushLocalEditsNow] can wait for them to settle.
  final Set<Future<void>> _runs;

  /// The run [pushLocalEditsNow] started and that has not settled yet, or null when none is.
  Future<void>? _pushNowRun;

  /// Whether [pushLocalEditsNow] was called while [_pushNowRun] was in flight, so that one more
  /// run is due once it settles.
  bool _isPushAgainWanted;

  /// Whether [database] was written while one of this session's own runs was in flight.
  bool _wroteDuringRun;

  /// Whether the session is started.
  bool _isRunning;

  /// Whether the last run that settled left this session offline, and no run has since settled
  /// in sync or on a relay error.
  ///
  /// It is a flag of its own because every run starts by moving [_status] to syncing, so by the
  /// time a failure is told the status no longer says whether the session was offline before it.
  bool _wasOffline;

  /// Get this session's current status. [statusStream] never replays it to a new listener — read
  /// this
  /// first to seed a fresh subscriber, exactly as this class's own doc comment says.
  OcptSyncStatus get status => _status.value;

  /// Emit every status this session moves through from the moment a listener subscribes onward —
  /// never its current value at subscription time (see [status] and this class's own doc comment).
  Stream<OcptSyncStatus> get statusStream => _status.valueStream;

  /// Emit what each run applied from another replica, when it applied anything: the tables it
  /// wrote and the screenplays it rewrote. Never replays a past value to a new listener.
  Stream<OcptAppliedChanges> get appliedChangesStream => _appliedChanges.stream;

  /// Tell whether [start] has run and [stop] has not been called since.
  bool get isRunning => _isRunning;

  /// Get the future of the cleaning of the history in flight, completed when none is.
  @visibleForTesting
  Future<void> get historyPassSettled => _historyPass ?? Future<void>.value();

  /// Get how long the cleaning of the history first waits after a relay out of reach; a test
  /// hands in a much shorter one.
  @visibleForTesting
  Duration get historyRetryDelay => _historyErasure.retryDelay;

  /// Set [historyRetryDelay].
  @visibleForTesting
  set historyRetryDelay(Duration value) => _historyErasure.retryDelay = value;

  /// Class constructor
  ///
  /// [pushInterval] defaults to [ocptDefaultSyncPushInterval]; a test hands in a much shorter one
  /// so its own timer-driven assertions do not have to wait out the real default.
  OcptSyncSession({
    required super.logger,
    required this.projectId,
    required this.database,
    required this.deviceId,
    required this.relayId,
    required this.storage,
    required this.changesetService,
    this.pushInterval = ocptDefaultSyncPushInterval,
    this.localEditPushDelay = ocptDefaultLocalEditPushDelay,
    this.localEditPushMaxWait = ocptDefaultLocalEditPushMaxWait,
    this.deviceService,
    this.deviceName,
    this.beforeApply,
    this.publishHistoryCopy,
  }) : _historyErasure = OcptHistoryErasureService(logger: logger),
       _status = ValueKeeperWithStream<OcptSyncStatus>(
         value: const OcptSyncStatusInSync(),
         emitUnchangedValue: true,
       ),
       _isStatusClosed = false,
       _appliedChanges = StreamController<OcptAppliedChanges>.broadcast(),
       _runsInFlight = 0,
       _runs = {},
       _isPushAgainWanted = false,
       _wroteDuringRun = false,
       _isRunning = false,
       _wasOffline = false;

  /// Run an initial sync, then subscribe to [storage]'s [OcptRemoteStorage.newWorkStream] and start
  /// the [pushInterval] timer.
  ///
  /// The initial sync runs and settles first, so a listener attached right after this returns
  /// never races it: [status] already reflects that first run's own outcome, subscribing and
  /// arming the timer only happen once it is done. Answers [OcptSyncSessionStatus.alreadyRunning],
  /// and does nothing, when this session is already running — call [stop] first to restart it.
  Future<OcptSyncSessionStatus> start() async {
    if (_isRunning) {
      return OcptSyncSessionStatus.alreadyRunning;
    }
    _isRunning = true;

    await _upgradeScenes();
    await _syncErasureFacts();
    await prepareDevice();
    await _runSyncOnce(retriesEveryParked: true);

    _newWorkSubscription = storage.newWorkStream.listen((_) => unawaited(_runPullOnly()));
    _pushTimer = Timer.periodic(pushInterval, (_) => unawaited(_runSyncOnce()));
    _localWritesSubscription = database
        .tableUpdates(
          TableUpdateQuery.onAllTables([
            database.ocptRowFieldVersionsTable,
            database.ocptScreenplayRevisionsTable,
          ]),
        )
        .listen((_) => _onLocalWrite());

    return OcptSyncSessionStatus.ok;
  }

  /// Cancel the [pushInterval] timer and the [OcptRemoteStorage.newWorkStream] subscription, and
  /// close [statusStream] — nothing this session holds outlives this call. Safe to call more than
  /// once, and safe to call before [start] ever ran.
  Future<void> stop() async {
    _isRunning = false;
    await _newWorkSubscription?.cancel();
    _newWorkSubscription = null;
    _pushTimer?.cancel();
    _pushTimer = null;
    await _localWritesSubscription?.cancel();
    _localWritesSubscription = null;
    _cancelLocalEditTimers();
    if (!_isStatusClosed) {
      _isStatusClosed = true;
      await _status.disposeLifeCycle();
      await _appliedChanges.close();
    }
  }

  /// Run [OcptChangesetService.syncOnce] once, on demand — what the status indicator's tap calls.
  Future<void> syncNow() => _runSyncOnce();

  /// Push this replica's pending local edits right now, without waiting for [localEditPushDelay]
  /// or [localEditPushMaxWait]: the call for a discrete gesture whose effect the other devices
  /// have to follow within a second, such as the shot the script supervisor designates.
  ///
  /// The timers waiting to push the edits are cancelled, since this push carries what they were
  /// waiting for. It runs [OcptChangesetService.syncOnce] like any other push, after the runs
  /// already in flight have settled so that two of them never overlap; calls made while it waits
  /// or runs share one more run, started once it settles, which carries what they wrote.
  /// Completes when that run settled, and does nothing when the session is not running. It never
  /// throws: a run settles on [status].
  Future<void> pushLocalEditsNow() {
    _cancelLocalEditTimers();
    if (!_isRunning) {
      return Future<void>.value();
    }

    final running = _pushNowRun;
    if (running != null) {
      _isPushAgainWanted = true;
      return running;
    }

    return _pushNowRun = _pushNowUntilSettled();
  }

  /// Write this replica's name into the project: what a session does at its start, and again when
  /// the name changes. A failure
  /// is logged, never raised.
  Future<void> prepareDevice() async {
    try {
      final name = await deviceName?.call();
      if (deviceName != null) {
        final written = await deviceService?.writeOwnName(
          database: database,
          deviceId: deviceId,
          name: name ?? '',
        );
        if (written != null && !written.isSuccess) {
          logger.w('The name of this device could not be written: $written');
        }
      }
    } catch (error, stackTrace) {
      logger.w(
        'The device preparation of project $projectId failed: ${error.runtimeType}',
        null,
        stackTrace,
      );
    }
  }

  /// Schedule a push for a write made to [database], unless one of this session's own runs is in
  /// flight, whose writes are not local edits.
  ///
  /// The push goes out [localEditPushDelay] after the last write, and [localEditPushMaxWait] after
  /// the first one at the latest.
  void _onLocalWrite() {
    if (!_isRunning) {
      return;
    }
    if (_runsInFlight > 0) {
      // The run's own writes and a save landing meanwhile look alike: the end of the run tells
      // them apart (see [_asOwnRun]).
      _wroteDuringRun = true;
      return;
    }

    _scheduleLocalPush();
  }

  /// Start, or push back, the timers that push the local edits.
  void _scheduleLocalPush() {
    _localEditDelayTimer?.cancel();
    _localEditDelayTimer = Timer(localEditPushDelay, _pushLocalEdits);
    _localEditMaxWaitTimer ??= Timer(localEditPushMaxWait, _pushLocalEdits);
  }

  /// Push the local edits now, ending the burst that was waiting.
  void _pushLocalEdits() {
    _cancelLocalEditTimers();
    if (_isRunning) {
      unawaited(_runSyncOnce());
    }
  }

  /// Run the push [pushLocalEditsNow] asked for, then once more for as long as it was asked again
  /// meanwhile.
  Future<void> _pushNowUntilSettled() async {
    try {
      do {
        _isPushAgainWanted = false;
        while (_runs.isNotEmpty) {
          await Future.wait(_runs.toList());
        }
        if (_isRunning) {
          await _runSyncOnce();
        }
      } while (_isPushAgainWanted && _isRunning);
    } finally {
      _pushNowRun = null;
      _isPushAgainWanted = false;
    }
  }

  /// Cancel the timers waiting to push local edits.
  void _cancelLocalEditTimers() {
    _localEditDelayTimer?.cancel();
    _localEditDelayTimer = null;
    _localEditMaxWaitTimer?.cancel();
    _localEditMaxWaitTimer = null;
  }

  /// Run [body] as one of this session's own runs: the writes it makes to [database] schedule no
  /// push, including those the table updates report a turn of the event loop after it settled.
  ///
  /// A local edit saved while the run was in flight cannot be told from the run's own writes when
  /// it lands, so once the last run settles, a write seen meanwhile schedules a push when this
  /// replica still holds edits the relay has not been sent.
  Future<void> _asOwnRun(Future<void> Function() body) async {
    _runsInFlight++;
    final run = body();
    _runs.add(run);
    try {
      await run;
    } finally {
      _runs.remove(run);
      await Future<void>.delayed(Duration.zero);
      _runsInFlight--;
    }

    if (_runsInFlight > 0 || !_wroteDuringRun) {
      return;
    }

    _wroteDuringRun = false;
    final pending = await _pendingEditCountOrNull();
    if (_isRunning && _runsInFlight == 0 && (pending ?? 0) > 0) {
      _scheduleLocalPush();
    }
  }

  /// Bring the erasures of the project up to date: the facts of those recorded only locally, and
  /// the local record of those the facts name. A failure is logged, never raised.
  Future<void> _syncErasureFacts() async {
    try {
      await changesetService.syncErasureFacts(database: database, deviceId: deviceId);
    } catch (error, stackTrace) {
      logger.w(
        'The erasure facts of project $projectId could not be brought up to date: '
        '${error.runtimeType}',
        null,
        stackTrace,
      );
    }
  }

  /// Bring a project shared before `scenes` was synchronised up to date: apply what the relay still
  /// carries first, then stamp the scene rows nobody ever stamped, which the sync that follows
  /// pushes. A no-op, with no pull, once every scene is stamped. What that pull applied is
  /// announced like any run's. Nothing is stamped when the pull did not succeed, so the step runs
  /// again at the next start; a failure here is logged, never raised.
  Future<void> _upgradeScenes() async {
    var isPullFailed = false;
    try {
      if (await changesetService.hasUnstampedScenes(database: database)) {
        final pulled = await changesetService.pullAndApply(
          database: database,
          storage: storage,
          relayId: relayId,
          retriesEveryParked: true,
          beforeApply: beforeApply,
        );
        final changes = pulled.value;
        isPullFailed = !pulled.status.isSuccess || changes == null;
        if (!isPullFailed) {
          _announce(changes);
          await changesetService.stampUnstampedScenes(database: database, deviceId: deviceId);
        }
      }
    } catch (error, stackTrace) {
      logger.w(
        'The scene upgrade of project $projectId failed: ${error.runtimeType}',
        null,
        stackTrace,
      );
    }

    if (isPullFailed) {
      logger.w('The pull before the scene upgrade of project $projectId did not succeed');
    }
  }

  /// React to a [OcptRemoteStorage.newWorkStream] ping: only [OcptChangesetService.pullAndApply]
  /// runs, since a ping means another replica pushed something, not that this one has anything new
  /// of its own to push — the watch on [database] and [pushInterval]'s own timer are what push this
  /// replica's own edits.
  Future<void> _runPullOnly() => _asOwnRun(_pullOnly);

  /// Pull and apply once, then settle the status on the result.
  Future<void> _pullOnly() async {
    _setStatus(const OcptSyncStatusSyncing());
    try {
      final result = await changesetService.pullAndApply(
        database: database,
        storage: storage,
        relayId: relayId,
        beforeApply: beforeApply,
      );
      await _settle(result, failureLabel: 'Sync pull failed');
    } catch (error, stackTrace) {
      await _goOffline(error, stackTrace, failureLabel: 'Sync pull failed');
    }
  }

  /// Run one sync through the changeset service and settle the status on its result.
  Future<void> _runSyncOnce({bool retriesEveryParked = false}) =>
      _asOwnRun(() => _syncOnce(retriesEveryParked: retriesEveryParked));

  /// Push then pull once, then settle the status on the result.
  Future<void> _syncOnce({required bool retriesEveryParked}) async {
    _setStatus(const OcptSyncStatusSyncing());
    try {
      final result = await changesetService.syncOnce(
        database: database,
        storage: storage,
        relayId: relayId,
        deviceId: deviceId,
        retriesEveryParked: retriesEveryParked,
        beforeApply: beforeApply,
      );
      await _settle(result, failureLabel: 'Sync failed');
      if (result.status.isSuccess) {
        _startHistoryPass();
      }
    } catch (error, stackTrace) {
      // Only [database] still throws: the transport answers a status.
      await _goOffline(error, stackTrace, failureLabel: 'Sync failed');
    }
  }

  /// Clean the history the transport keeps, unless a cleaning is already running or nothing can
  /// publish a copy. Nothing waits for it: neither the run it follows nor [stop], which it notices
  /// between two of its steps.
  void _startHistoryPass() {
    final publishCopy = publishHistoryCopy;
    if (publishCopy == null || !_isRunning || _historyPass != null) {
      return;
    }

    _historyPass = _historyErasure
        .clean(
          database: database,
          storage: storage,
          changesetService: changesetService,
          relayId: relayId,
          deviceId: deviceId,
          publishCopy: publishCopy,
          isCancelled: () => !_isRunning,
        )
        .whenComplete(() => _historyPass = null);
  }

  /// Announce [changes] on [appliedChangesStream] unless they are empty or the session stopped.
  void _announce(OcptAppliedChanges changes) {
    if (!changes.isEmpty && !_appliedChanges.isClosed) {
      _appliedChanges.add(changes);
    }
  }

  /// Move this session to the status [result] stands for: in sync with what it applied announced,
  /// an error carrying the relay's own message when the relay refused the call, or offline when the
  /// transport could not reach it.
  Future<void> _settle(
    ResultWithStatus<OcptRemoteStorageStatus, OcptAppliedChanges> result, {
    required String failureLabel,
  }) async {
    final changes = result.value;
    if (result.status.isSuccess && changes != null) {
      _announce(changes);
      _setStatus(OcptSyncStatusInSync(parked: await _parkedOrNone()));
      return;
    }

    final detail = result.extraInfo;
    if (detail is OcptSyncError) {
      _setStatus(OcptSyncStatusError(detail.message));
      return;
    }

    if (detail is OcptSyncTransportFailure) {
      await _goOffline(detail.error, detail.stackTrace, failureLabel: failureLabel);
      return;
    }

    if (detail is OcptSyncMergeFailure) {
      await _goOffline(detail.error, detail.stackTrace, failureLabel: failureLabel);
      return;
    }

    await _goOffline(result.status, null, failureLabel: failureLabel);
  }

  /// Log [error] as what knocked this session offline, and move it to
  /// [OcptSyncStatusOffline] with however many edits are still waiting to be pushed.
  Future<void> _goOffline(
    Object error,
    StackTrace? stackTrace, {
    required String failureLabel,
  }) async {
    _logOfflineCause(error, failureLabel: failureLabel, stackTrace: stackTrace);
    _setStatus(
      OcptSyncStatusOffline(
        pendingEditCount: await _pendingEditCountOrNull(),
        parked: await _parkedOrNone(),
      ),
    );
  }

  /// Get [OcptChangesetService.countUnpushedEdits] against [database], or null when even that cheap
  /// read itself failed — an [OcptSyncStatusOffline] with no count is still a valid status, per its
  /// own doc comment.
  Future<int?> _pendingEditCountOrNull() async {
    int? count;
    try {
      count = await changesetService.countUnpushedEdits(
        database: database,
        relayId: relayId,
        deviceId: deviceId,
      );
    } catch (error, stackTrace) {
      logger.w(
        'Could not compute the pending edit count for project $projectId: ${error.runtimeType}',
        null,
        stackTrace,
      );
    }

    return count;
  }

  /// Get what [OcptChangesetService.parkedSummary] reports against [database], or
  /// [OcptSyncParked.none] when even that read failed: the status is still worth showing without
  /// it.
  Future<OcptSyncParked> _parkedOrNone() async {
    var parked = OcptSyncParked.none;
    try {
      final summary = await changesetService.parkedSummary(database: database);
      parked = OcptSyncParked(count: summary.count, dominantReason: summary.dominantReason);
    } catch (error, stackTrace) {
      logger.w(
        'Could not read the parked changesets of project $projectId: ${error.runtimeType}',
        null,
        stackTrace,
      );
    }

    return parked;
  }

  /// Record [status], emit it on [statusStream] unless that is closed, and log it.
  void _setStatus(OcptSyncStatus status) {
    if (status is OcptSyncStatusInSync || status is OcptSyncStatusError) {
      _wasOffline = false;
    }
    if (!_isStatusClosed) {
      _status.value = status;
    }
    _logDiagnostics(status);
  }

  /// Record the [error] that has just knocked this session offline into the device-local
  /// diagnostics buffer — the message alone, the file log getting the [failureLabel], the type of
  /// the error and its [stackTrace] — but **only on the way into** offline, not while it stays
  /// there, so the diagnostics view names *why* syncing stopped (an unreachable relay, a closed
  /// database, …) without the reason scrolling past on every retry. A failure while already
  /// offline only reaches the file log, at debug level: a warning from [logger] would be listed
  /// again as an application entry beside the one recorded here.
  void _logOfflineCause(Object error, {required String failureLabel, StackTrace? stackTrace}) {
    if (_wasOffline) {
      logger.d('$failureLabel for project $projectId: ${_typeOf(error)}', null, stackTrace);
      return;
    }

    _wasOffline = true;
    OcptDiagnosticsManager.log(
      category: OcptDiagnosticsCategory.sync,
      level: OcptDiagnosticsLevel.error,
      message: 'offline cause: project=$projectId $error',
      // An error's text can name a host or a path.
      logMessage: '$failureLabel for project $projectId: ${_typeOf(error)}',
      stackTrace: stackTrace,
    );
  }

  /// Get the type [error] stands for in a log line: [error] itself when it already is a type, as
  /// the one a service that answered a failure names what failed with, else its own type.
  Type _typeOf(Object error) => error is Type ? error : error.runtimeType;

  /// Record [status]'s own transition into the device-local diagnostics buffer — one line per
  /// status this session moves through, so a "why did syncing stop" question can be answered from
  /// the very device it stopped on.
  void _logDiagnostics(OcptSyncStatus status) {
    switch (status) {
      case OcptSyncStatusSyncing():
        OcptDiagnosticsManager.log(
          category: OcptDiagnosticsCategory.sync,
          message: 'syncing: project=$projectId',
          isRoutine: true,
        );
      case OcptSyncStatusInSync():
        OcptDiagnosticsManager.log(
          category: OcptDiagnosticsCategory.sync,
          message: 'in sync: project=$projectId',
          isRoutine: true,
        );
      case OcptSyncStatusOffline(pendingEditCount: final pendingEditCount):
        OcptDiagnosticsManager.log(
          category: OcptDiagnosticsCategory.sync,
          level: OcptDiagnosticsLevel.warning,
          message: 'offline: project=$projectId pendingEdits=${pendingEditCount ?? "?"}',
        );
      case OcptSyncStatusError(message: final message):
        OcptDiagnosticsManager.log(
          category: OcptDiagnosticsCategory.sync,
          level: OcptDiagnosticsLevel.error,
          message: 'error: project=$projectId $message',
          // The message comes from the relay's answer and is not known to be free of detail.
          logMessage: 'error: project=$projectId',
        );
    }
  }
}
