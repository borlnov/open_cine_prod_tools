// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_app_life_cycle_manager/act_app_life_cycle_manager.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart' show useResult;
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/managers/ocpt_diagnostics_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_project_pairing.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_relay_remote_storage.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_remote_storage.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_uri_query.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_relay_invite.dart';
import 'package:open_cine_prod_tools/types/ocpt_diagnostics_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_diagnostics_level.dart';
import 'package:open_cine_prod_tools/types/ocpt_route.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_flow_status.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/join_failure.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/join_step.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/joining_event.dart';
import 'package:open_cine_prod_tools/ui/pages/joining/joining_state.dart';

/// This is the bloc class for the Rejoindre (joining) screen: pairing this replica to a project
/// already shared on a relay, by scanning the Partager screen's own QR code (tablet only) or by
/// typing its connection details by hand.
///
/// Reachable with **no project open**: joining is how one comes to exist on this replica in the
/// first place, so [OcptRoute.joining] carries none of the workspace/project settings/sharing
/// routes' own open-project guard (`OcptRouterManager`).
///
/// A submission — manual or scanned — resolves to an [OcptRelayInvite], then, in order: picks
/// where the new `.ocpt` lands ([_resolveParentDirectoryPath], reported as
/// [OcptJoinStep.connecting] — the native folder-picker dialog on desktop, cancelling which cancels
/// the join with no further state change; [OcptProjectsManager.newProjectsDirectory] with no dialog
/// at all on mobile), fetches the relay's latest snapshot and materialises it there
/// ([OcptSyncManager.joinFromRelay], reported as [OcptJoinStep.downloading]), and opens the
/// freshly written project ([OcptProjectsManager.openProject], reported as
/// [OcptJoinStep.opening]). A download that cannot reach the relay is tried again
/// ([defaultRetryDelays]). Any failure along that path — an unreachable relay, a refused invite, an
/// empty relay, a corrupted snapshot, a project that fails to open, no secure storage — is surfaced
/// as an [OcptJoinFailure] in [OcptJoiningState.joinFailure] rather than propagated: this bloc has
/// no `Tr` to word it with, so the page's overlay words the reason and offers to close it or to try
/// the same invite again. A pasted or scanned text that is not an invite at all only sets
/// [OcptJoiningState.joinFailed], which the page tells with a short notice.
///
/// A successful join only sets [OcptJoiningState.joinSucceeded] — it does **not** navigate to the
/// workspace on its own. The page shows a success state for the user to confirm, and only
/// [OcptJoiningOpenRequestedEvent] pushes the workspace, through `OcptRouterManager.replace` so the
/// Rejoindre screen is replaced rather than left underneath it: pushing on top of it (as this bloc
/// used to) meant the workspace's own Home/back returned to Rejoindre instead of the real home.
class OcptJoiningBloc extends BlocForMixin<OcptJoiningState> {
  /// How long a download that failed for lack of a network waits before it is tried again, one
  /// entry per new attempt: three more tries, then the failure is shown.
  static const defaultRetryDelays = [
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
  ];

  /// The logger category linked to this BLoC.
  static const _loggerCategory = "joining_bloc";

  /// The logger this BLoC writes to.
  final LogsHelper _logger;

  /// The manager driving the actual join: opening the relay transport and fetching/materialising
  /// its latest snapshot.
  final OcptSyncManager _syncManager;

  /// The manager used to open the freshly joined project once it has landed on disk.
  final OcptProjectsManager _projectsManager;

  /// The router manager used to navigate to the workspace once the joined project is open.
  final OcptRouterManager _routerManager;

  /// The manager used to show the native folder picker [_resolveParentDirectoryPath] picks the
  /// joined project's own parent folder through on desktop, and to tell desktop from mobile
  /// ([OcptExportManager.isMobile]) — the same manager `OcptHomeBloc` reaches for the very same
  /// reason.
  final OcptExportManager _exportManager;

  /// The waits between a failed download and the next attempt, see [defaultRetryDelays].
  final Iterable<Duration> _retryDelays;

  /// The manager telling when the app leaves and returns to the foreground, or null to resolve the
  /// registered one when a join starts (and to do without when there is none).
  final AppLifeCycleManager? _appLifeCycleManager;

  /// The subscription to the app's life cycle, open for as long as a join runs, and cancelled by
  /// `_stopWatchingLifeCycle` when it ends.
  // ignore: cancel_subscriptions
  StreamSubscription<AppLifecycleState?>? _lifeCycleSubscription;

  /// The completer a download waiting to be tried again awaits, or null while none waits.
  Completer<void>? _retryWaiter;

  /// Whether the app is in the background right now.
  bool _isBackgrounded = false;

  /// Whether the app went to the background since the last attempt was waited on: a download that
  /// then fails did so because of it, and is tried again as soon as the app is back.
  bool _wasBackgrounded = false;

  /// Class constructor
  ///
  /// [_retryDelays] and [_appLifeCycleManager] are the seams a test drives the retries through.
  OcptJoiningBloc({
    OcptSyncManager? syncManager,
    OcptProjectsManager? projectsManager,
    OcptRouterManager? routerManager,
    OcptExportManager? exportManager,
    this._appLifeCycleManager,
    this._retryDelays = defaultRetryDelays,
  }) : _logger = buildOcptLogsHelper(_loggerCategory),
       _syncManager = syncManager ?? globalGetIt().get<OcptSyncManager>(),
       _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _routerManager = routerManager ?? globalGetIt().get<OcptRouterManager>(),
       _exportManager = exportManager ?? globalGetIt().get<OcptExportManager>(),
       super(const OcptJoiningState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptJoiningManualSubmittedEvent>(_onManualSubmitted);
    on<OcptJoiningInviteScannedEvent>(_onInviteScanned);
    on<OcptJoiningErrorDismissedEvent>(_onErrorDismissed);
    on<OcptJoiningFailureClosedEvent>(_onFailureClosed);
    on<OcptJoiningRetryRequestedEvent>(_onRetryRequested);
    on<OcptJoiningOpenExistingRequestedEvent>(_onOpenExistingRequested);
    on<OcptJoiningReplaceConfirmedEvent>(_onReplaceConfirmed);
    on<OcptJoiningOpenRequestedEvent>(_onOpenRequested);
    on<OcptJoiningCancelledEvent>(_onCancelled);
    on<OcptJoiningStartedEvent>(_onStarted);
  }

  /// Parse the pasted invite link into an [OcptRelayInvite], then join — or surface
  /// [OcptJoiningState.joinFailed] straight away when it isn't one at all (an empty field or some
  /// other, unrelated text).
  ///
  /// Validation happens here, not in the page: none of it needs a `Tr` (a malformed link is worded
  /// once, generically, by [OcptJoiningState.joinFailed]'s own page-side message), and keeping it
  /// here is what lets this bloc's own tests exercise "a malformed manual entry" with no widget
  /// involved at all. Delegates to [_onInviteScanned]'s own shared [_joinFromRawText]: both paths
  /// end at the exact same place, a raw string that may or may not be an [OcptRelayInvite].
  Future<void> _onManualSubmitted(
    OcptJoiningManualSubmittedEvent event,
    Emitter<OcptJoiningState> emitter,
  ) => _joinFromRawText(
    event.inviteLinkText,
    event.destinationConfirmButtonText,
    emitter,
    deviceName: event.deviceName,
  );

  /// Parse the scanned QR text into an [OcptRelayInvite], then join — or surface
  /// [OcptJoiningState.joinFailed] straight away when it isn't one at all (a QR aimed at some
  /// unrelated app).
  ///
  /// The camera keeps reading during a join, so what it reads then is ignored.
  Future<void> _onInviteScanned(
    OcptJoiningInviteScannedEvent event,
    Emitter<OcptJoiningState> emitter,
  ) async {
    if (state.isJoining) {
      return;
    }

    await _joinFromRawText(
      event.scannedText,
      event.destinationConfirmButtonText,
      emitter,
      deviceName: event.deviceName,
    );
  }

  /// Parse [rawText] — a pasted invite link or a scanned QR code's own decoded text, the manual and
  /// scan paths' shared destination — into an [OcptRelayInvite], then join, or surface
  /// [OcptJoiningState.joinFailed] when it isn't one at all.
  Future<void> _joinFromRawText(
    String rawText,
    String destinationConfirmButtonText,
    Emitter<OcptJoiningState> emitter, {
    String? deviceName,
  }) async {
    if (deviceName != null) {
      await _syncManager.setDeviceName(deviceName);
      emitter(state.copyWithDeviceNameMissing(isMissing: false));
    }

    final invite = OcptRelayInvite.parse(rawText.trim()).value;
    if (invite == null) {
      OcptDiagnosticsManager.log(
        category: OcptDiagnosticsCategory.join,
        level: OcptDiagnosticsLevel.warning,
        message: 'scanned code is not a valid join invite — ${_describeScannedText(rawText)}',
        // The description names the host of whatever was scanned, which is not logged.
        logMessage: 'scanned code is not a valid join invite',
      );
      emitter(state.copyWithInviteRejected());
      return;
    }

    await _join(invite, destinationConfirmButtonText, emitter);
  }

  /// Get a token-free description of what a rejected scan/paste actually held, for the diagnostics
  /// log:
  /// the URI scheme and host, and which of the invite's own `r`/`p`/`t` query parameters were
  /// present (never their values — a token must never reach the log). This is what tells a rejected
  /// `ocpt://relay` enrolment QR (scanned in the wrong screen) apart from a genuinely malformed
  /// `ocpt://join` invite or a QR aimed at some unrelated app.
  String _describeScannedText(String rawText) {
    final uri = Uri.tryParse(rawText.trim());
    if (uri == null) {
      return 'not a URI (${rawText.trim().length} chars)';
    }
    final query = ocptQueryParametersOrNull(uri);
    if (query == null) {
      // A percent-escape that is not valid UTF-8 parses as a URI but throws on this read.
      return 'scheme=${uri.scheme} host=${uri.host} params=[unreadable]';
    }
    final present = [
      if ((query['r'] ?? '').isNotEmpty) 'r',
      if ((query['p'] ?? '').isNotEmpty) 'p',
      if ((query['t'] ?? '').isNotEmpty) 't',
    ].join(',');
    return 'scheme=${uri.scheme} host=${uri.host} params=[$present]';
  }

  /// Run the actual join against [invite]: picks a destination folder ([OcptJoinStep.connecting]),
  /// fetches and materialises the relay's latest snapshot there ([OcptJoinStep.downloading]), and
  /// opens the result ([OcptJoinStep.opening]) — leaving [OcptJoiningState.joinSucceeded] for the
  /// page's own success state to pick up; it, not this method, is what eventually navigates
  /// (see [_onOpenRequested]).
  ///
  /// [OcptJoiningState.isCancelled] is checked after every `await`: once [_onCancelled] has set it,
  /// this bails out silently — no further state change, no navigation — rather than reporting
  /// either success or failure for a join the user has already walked away from.
  ///
  /// A cancelled destination picker is a silent no-op, exactly like every other import/export of
  /// this app treats one; any other failure — the relay unreachable, an invalid token, a corrupted
  /// snapshot, the freshly written project failing to open — surfaces as
  /// [OcptJoiningState.joinFailed].
  Future<void> _join(
    OcptRelayInvite invite,
    String destinationConfirmButtonText,
    Emitter<OcptJoiningState> emitter,
  ) async {
    emitter(state.copyWithJoinStarted(invite));
    OcptDiagnosticsManager.log(
      category: OcptDiagnosticsCategory.join,
      message: 'connecting: project=${invite.projectId} relay=${invite.relayBaseUri}',
      // The relay's address is not logged.
      logMessage: 'connecting: project=${invite.projectId}',
    );

    _startWatchingLifeCycle();
    try {
      await _runJoin(invite, destinationConfirmButtonText, emitter);
    } catch (error, stackTrace) {
      if (!state.isCancelled) {
        // The error can name the relay's address or a folder, so only its type is logged.
        OcptDiagnosticsManager.log(
          category: OcptDiagnosticsCategory.join,
          level: OcptDiagnosticsLevel.error,
          message: 'failed: project=${invite.projectId} $error',
          logMessage: 'failed: project=${invite.projectId} ${error.runtimeType}',
          stackTrace: stackTrace,
        );
        emitter(state.copyWithJoinFailed(OcptJoinFailure.unexpected));
      }
    } finally {
      await _stopWatchingLifeCycle();
    }
  }

  /// Run the steps of [_join], whose exceptions [_join] turns into [OcptJoiningState.joinFailed].
  /// Stops
  /// silently at the first step that finds [OcptJoiningState.isCancelled] set.
  Future<void> _runJoin(
    OcptRelayInvite invite,
    String destinationConfirmButtonText,
    Emitter<OcptJoiningState> emitter,
  ) async {
    final parentDirectoryPath = await _resolveParentDirectoryPath(destinationConfirmButtonText);
    if (state.isCancelled) {
      return;
    }
    if (parentDirectoryPath == null) {
      // The user cancelled the desktop folder picker.
      emitter(state.copyToIdle());
      return;
    }

    final pairing = OcptProjectPairing(relayBaseUri: invite.relayBaseUri, token: invite.token);
    final storage = _syncManager.openRelayRemoteStorage(pairing, invite.projectId);
    final ResultWithStatus<OcptSyncFlowStatus, String> joined;
    try {
      joined = await _downloadWithRetries(
        invite: invite,
        storage: storage,
        parentDirectoryPath: parentDirectoryPath,
        emitter: emitter,
      );
    } finally {
      if (storage is OcptRelayRemoteStorage) {
        storage.dispose();
      }
    }
    if (state.isCancelled) {
      return;
    }
    final projectFilePath = joined.value;
    if (joined.status == OcptSyncFlowStatus.alreadyHere && projectFilePath != null) {
      OcptDiagnosticsManager.log(
        category: OcptDiagnosticsCategory.join,
        message: 'already on this device: project=${invite.projectId}',
      );
      emitter(state.copyWithAlreadyHere(projectFilePath));
      return;
    }
    if (!joined.status.isSuccess || projectFilePath == null) {
      // The relay's answer can name its address, so only the status is logged.
      OcptDiagnosticsManager.log(
        category: OcptDiagnosticsCategory.join,
        level: OcptDiagnosticsLevel.error,
        message: 'failed: project=${invite.projectId} ${joined.extraInfo ?? joined.status}',
        logMessage: 'failed: project=${invite.projectId} ${joined.status.name}',
      );
      emitter(state.copyWithJoinFailed(_failureOf(joined.status)));
      return;
    }

    emitter(state.copyWithOpening());
    OcptDiagnosticsManager.log(
      category: OcptDiagnosticsCategory.join,
      message: 'opening: project=${invite.projectId}',
    );
    final result = await _projectsManager.openProject(filePath: projectFilePath);
    if (state.isCancelled) {
      return;
    }
    if (!result.status.isSuccess) {
      OcptDiagnosticsManager.log(
        category: OcptDiagnosticsCategory.join,
        level: OcptDiagnosticsLevel.error,
        message: 'failed to open joined project: project=${invite.projectId}',
      );
      emitter(state.copyWithJoinFailed(OcptJoinFailure.openFailed));
      return;
    }

    if (!_exportManager.isMobile) {
      await _projectsManager.rememberProjectsDirectory(parentDirectoryPath);
    }

    OcptDiagnosticsManager.log(
      category: OcptDiagnosticsCategory.join,
      message: 'succeeded: project=${invite.projectId}',
    );
    emitter(state.copyWithJoinSucceeded());
  }

  /// Fetch the relay's snapshot and materialise it, trying again when the relay cannot be reached.
  ///
  /// Only [OcptSyncFlowStatus.unreachable] is tried again — a refusal, an empty relay or a snapshot
  /// that cannot be trusted would answer the same the next time — up to once per entry of
  /// [_retryDelays], each after its delay, or as soon as the app is back in the foreground when it
  /// was in the background (a locked phone cuts the network). The downloading step stays shown
  /// throughout, flagged as trying again. Stops at once when the user cancels.
  @useResult
  Future<ResultWithStatus<OcptSyncFlowStatus, String>> _downloadWithRetries({
    required OcptRelayInvite invite,
    required OcptRemoteStorage storage,
    required String parentDirectoryPath,
    required Emitter<OcptJoiningState> emitter,
  }) async {
    var attempt = 0;
    while (true) {
      emitter(state.copyWithDownloading());
      OcptDiagnosticsManager.log(
        category: OcptDiagnosticsCategory.join,
        message: 'downloading: project=${invite.projectId} attempt=${attempt + 1}',
      );
      final joined = await _syncManager.joinFromRelay(
        storage: storage,
        parentDirectoryPath: parentDirectoryPath,
        pairingService: _syncManager.pairingService,
        relayBaseUri: invite.relayBaseUri,
        token: invite.token,
        projectId: invite.projectId,
      );
      if (state.isCancelled ||
          joined.status != OcptSyncFlowStatus.unreachable ||
          attempt >= _retryDelays.length) {
        return joined;
      }

      OcptDiagnosticsManager.log(
        category: OcptDiagnosticsCategory.join,
        level: OcptDiagnosticsLevel.warning,
        message: 'relay unreachable, trying again: project=${invite.projectId}',
      );
      emitter(state.copyWithRetrying());
      await _waitBeforeRetry(_retryDelays.elementAt(attempt));
      if (state.isCancelled) {
        return joined;
      }
      attempt++;
    }
  }

  /// Wait [delay] before the next attempt, or less: the wait ends as soon as the app returns to the
  /// foreground after having been in the background, and when the user cancels.
  ///
  /// The delay itself does not end the wait while the app is in the background, since an attempt
  /// started there would fail again for the very same reason.
  Future<void> _waitBeforeRetry(Duration delay) async {
    if (_wasBackgrounded && !_isBackgrounded) {
      _wasBackgrounded = false;
      return;
    }

    final waiter = Completer<void>();
    _retryWaiter = waiter;
    final timer = Timer(delay, () {
      if (!_isBackgrounded) {
        _endRetryWait();
      }
    });
    try {
      await waiter.future;
    } finally {
      timer.cancel();
      _retryWaiter = null;
    }
  }

  /// End the wait of the download waiting to be tried again, if there is one.
  void _endRetryWait() {
    final waiter = _retryWaiter;
    if (waiter != null && !waiter.isCompleted) {
      waiter.complete();
    }
  }

  /// Start listening to the app's life cycle for the length of a join.
  void _startWatchingLifeCycle() {
    _isBackgrounded = false;
    _wasBackgrounded = false;

    final manager = _appLifeCycleManager ?? _registeredLifeCycleManager();
    _lifeCycleSubscription = manager?.lifeCycleStream.listen(_onLifeCycleChanged);
  }

  /// Get the registered [AppLifeCycleManager], or null when there is none, as in a test that
  /// registers no manager at all.
  AppLifeCycleManager? _registeredLifeCycleManager() {
    if (AbsGlobalManager.instance == null || !globalGetIt().isRegistered<AppLifeCycleManager>()) {
      return null;
    }

    return globalGetIt().get<AppLifeCycleManager>();
  }

  /// Stop listening to the app's life cycle.
  Future<void> _stopWatchingLifeCycle() async {
    final subscription = _lifeCycleSubscription;
    _lifeCycleSubscription = null;
    await subscription?.cancel();
  }

  /// Note the app going to the background or coming back, ending the wait of a download that was
  /// held for the app's return.
  void _onLifeCycleChanged(AppLifecycleState? lifeCycleState) {
    switch (lifeCycleState) {
      case AppLifecycleState.paused || AppLifecycleState.hidden || AppLifecycleState.detached:
        _isBackgrounded = true;
        _wasBackgrounded = true;
      case AppLifecycleState.resumed:
        _isBackgrounded = false;
        if (_retryWaiter != null) {
          _wasBackgrounded = false;
          _endRetryWait();
        }
      case AppLifecycleState.inactive || null:
        break;
    }
  }

  /// Get the reason a join answering [status] failed for.
  OcptJoinFailure _failureOf(OcptSyncFlowStatus status) => switch (status) {
    OcptSyncFlowStatus.unreachable => OcptJoinFailure.unreachable,
    OcptSyncFlowStatus.rejected => OcptJoinFailure.rejected,
    OcptSyncFlowStatus.emptyRelay => OcptJoinFailure.emptyRelay,
    OcptSyncFlowStatus.snapshotFailed => OcptJoinFailure.snapshotUnreadable,
    OcptSyncFlowStatus.secureStorageUnavailable => OcptJoinFailure.secureStorageUnavailable,
    OcptSyncFlowStatus.joinNotRecorded => OcptJoinFailure.notRecorded,
    OcptSyncFlowStatus.ok ||
    OcptSyncFlowStatus.notPaired ||
    OcptSyncFlowStatus.alreadyHere => OcptJoinFailure.unexpected,
  };

  /// Tell where the joined project's `.ocpt` lands: the folder picked in the native folder-picker
  /// dialog
  /// on desktop (mirroring `OcptHomeBloc`'s own save-file dialog, suggested inside
  /// [OcptProjectsManager.suggestedProjectsDirectory] and labelled [confirmButtonText]'s own
  /// confirm button), or [OcptProjectsManager.newProjectsDirectory] with no dialog at all on
  /// mobile, where `file_selector`'s `getDirectoryPath` has no Android/iOS implementation (ADR
  /// 0009) — the application's own documents directory then.
  ///
  /// Nothing is written here: the joined project's own folder is created by the package import,
  /// which refuses to replace one already there. Returns null when the user cancelled the desktop
  /// dialog.
  Future<String?> _resolveParentDirectoryPath(String confirmButtonText) async {
    if (_exportManager.isMobile) {
      final directory = await _projectsManager.newProjectsDirectory();
      return directory.path;
    }

    final suggestedDirectory = await _projectsManager.suggestedProjectsDirectory();
    return _exportManager.saveLocationService.pickDirectory(
      confirmButtonText: confirmButtonText,
      initialDirectory: suggestedDirectory,
    );
  }

  /// Clear [OcptJoiningState.joinFailed] once the page has shown its own snack bar for it.
  Future<void> _onErrorDismissed(
    OcptJoiningErrorDismissedEvent event,
    Emitter<OcptJoiningState> emitter,
  ) async {
    emitter(state.copyWithFailureDismissed());
  }

  /// Forget the failure the overlay shows, on its "Fermer".
  Future<void> _onFailureClosed(
    OcptJoiningFailureClosedEvent event,
    Emitter<OcptJoiningState> emitter,
  ) async {
    emitter(state.copyWithFailureClosed());
  }

  /// Join the invite that just failed again, on the overlay's "Réessayer".
  Future<void> _onRetryRequested(
    OcptJoiningRetryRequestedEvent event,
    Emitter<OcptJoiningState> emitter,
  ) async {
    final invite = state.invite;
    if (invite == null || state.isJoining) {
      return;
    }

    await _join(invite, event.destinationConfirmButtonText, emitter);
  }

  /// Open the copy of the project already on this device, on the overlay's "Ouvrir": the invite's
  /// pairing is saved into it first, exactly as a fresh join saves it, so the project syncs from
  /// there on.
  Future<void> _onOpenExistingRequested(
    OcptJoiningOpenExistingRequestedEvent event,
    Emitter<OcptJoiningState> emitter,
  ) async {
    final existingProjectPath = state.existingProjectPath;
    final invite = state.invite;
    if (existingProjectPath == null || invite == null) {
      return;
    }

    emitter(state.copyWithExistingProjectOpening());
    OcptJoinFailure? failure;
    var isAbandoned = false;
    try {
      final paired = await _syncManager.pairExistingProject(
        projectFilePath: existingProjectPath,
        pairingService: _syncManager.pairingService,
        relayBaseUri: invite.relayBaseUri,
        token: invite.token,
      );
      if (state.isCancelled) {
        isAbandoned = true;
      } else if (!paired.status.isSuccess) {
        _logger.e('Pairing the project already here failed: ${paired.status.name}');
        failure = _failureOf(paired.status);
      } else {
        final opened = await _projectsManager.openProject(filePath: existingProjectPath);
        if (state.isCancelled) {
          isAbandoned = true;
        } else if (!opened.status.isSuccess) {
          failure = OcptJoinFailure.openFailed;
        }
      }
    } catch (error, stackTrace) {
      _logger.e('Opening the project already here failed: ${error.runtimeType}', null, stackTrace);
      failure = OcptJoinFailure.unexpected;
    }
    if (isAbandoned) {
      return;
    }
    if (failure != null) {
      emitter(state.copyWithJoinFailed(failure));
      return;
    }

    emitter(state.copyWithFailureClosed().copyToIdle());
    await _routerManager.replace(OcptRoute.workspace);
  }

  /// Delete the copy of the project already on this device and join it again, once the page has
  /// had the person confirm it: what that copy holds and the relay never received is lost.
  Future<void> _onReplaceConfirmed(
    OcptJoiningReplaceConfirmedEvent event,
    Emitter<OcptJoiningState> emitter,
  ) async {
    final existingProjectPath = state.existingProjectPath;
    final invite = state.invite;
    if (existingProjectPath == null || invite == null) {
      return;
    }

    var isDeleted = true;
    try {
      await _projectsManager.deleteProjectCopy(existingProjectPath);
    } catch (error, stackTrace) {
      _logger.e('Deleting the project already here failed: ${error.runtimeType}', null, stackTrace);
      isDeleted = false;
    }
    if (!isDeleted) {
      emitter(state.copyWithJoinFailed(OcptJoinFailure.unexpected));
      return;
    }

    await _join(invite, event.destinationConfirmButtonText, emitter);
  }

  /// Push the workspace on the user's explicit "Ouvrir", once [OcptJoiningState.joinSucceeded] is
  /// true — through [OcptRouterManager.replace] rather than [OcptRouterManager.push], so the
  /// Rejoindre screen is replaced on the navigation stack instead of left underneath the workspace:
  /// a push there would mean the workspace's own Home/back returned to Rejoindre instead of the
  /// real home.
  Future<void> _onOpenRequested(
    OcptJoiningOpenRequestedEvent event,
    Emitter<OcptJoiningState> emitter,
  ) async {
    await _routerManager.replace(OcptRoute.workspace);
  }

  /// Mark the in-flight join as abandoned — see [OcptJoiningState.isCancelled]'s own doc comment
  /// for what this can and cannot actually stop — and return the page to its idle state.
  Future<void> _onCancelled(
    OcptJoiningCancelledEvent event,
    Emitter<OcptJoiningState> emitter,
  ) async {
    OcptDiagnosticsManager.log(category: OcptDiagnosticsCategory.join, message: 'cancelled');
    emitter(state.copyToCancelled());
    _endRetryWait();
  }

  /// Read whether no name is stored for this device, for the page to ask before a join, and
  /// whether the secure storage answers.
  Future<void> _onStarted(OcptJoiningStartedEvent event, Emitter<OcptJoiningState> emitter) async {
    await _syncManager.checkSecureStorageAvailability();
    emitter(
      state
          .copyWithDeviceNameMissing(isMissing: await _syncManager.loadDeviceName() == null)
          .copyWithSecureStorage(isAvailable: _syncManager.isSecureStorageAvailable),
    );
  }
}
