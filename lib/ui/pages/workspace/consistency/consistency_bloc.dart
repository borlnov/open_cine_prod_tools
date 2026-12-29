// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alert.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_state.dart';

/// The bloc of the `Alerts` tabs of the modes and of the `Consistency` section of the schedule's
/// alerts: it holds the consistency alerts of the open project (duplicates two devices made by
/// hand, contradictions a merge left), reads them again only when a row the rules read moved, and
/// writes the two things a person can do with an alert, dismissing it and merging two roles.
///
/// **One bloc for the whole workspace**, provided by the workspace page like `OcptConflictsBloc`
/// and for the same reason (ADR 0034 gives a view bloc its mode's bloc; this one has no mode to
/// belong to): one list of alerts, whichever mode shows its share of it. It takes no mode bloc, and
/// filters by mode when it is read ([OcptConsistencyState.alertsOf]). It tolerates the absence of
/// its managers, so that a widget test of a mode needs none of them.
///
/// **Nothing is read while a person types**: a read is asked for by a sync that applied rows the
/// rules read, by a save of this replica (debounced, and only while the project is shared), by the
/// project opening or by a sharing session starting, and each answers `null` without computing
/// anything when the fingerprint of the rows did not move.
class OcptConsistencyBloc extends BlocForMixin<OcptConsistencyState>
    with MixinAsyncInitBloc<OcptConsistencyState> {
  /// The logger category linked to this BLoC.
  static const _loggerCategory = "consistency_bloc";

  /// The tables whose rows being applied can change what the alerts say: the ones the rules read,
  /// the dismissals and the names of the devices that created the rows.
  static const _watchedTableNames = {
    'people',
    'locations',
    'sets',
    'elements',
    'roles',
    'budget_entries',
    'budget_commitments',
    'budget_lines',
    'person_unavailabilities',
    'location_availabilities',
    'budget_allowances',
    'tasks',
    'dismissed_alerts',
    'sync_devices',
  };

  /// The tables a merge of two roles writes, announced for the modes to read again.
  static const _roleMergeTableNames = {
    'roles',
    'role_elements',
    'role_candidates',
    'role_episodes',
    'shot_characters',
    'shooting_slot_cast',
  };

  /// The logger this BLoC writes to.
  final LogsHelper _logger;

  /// The manager reading the open project and telling when it changes, or null when none is
  /// registered.
  final OcptProjectsManager? _projectsManager;

  /// The manager owning the consistency service, and announcing what a sync applied, or null when
  /// none is registered.
  final OcptSyncManager? _syncManager;

  /// The manager holding this device's id, or null when none is registered.
  final OcptPropertiesManager? _propertiesManager;

  /// Whether an action is being written: a second one asked meanwhile (a double click) is
  /// ignored, since it would only meet the first.
  bool _isActing = false;

  /// Whether a sync session was running at the last status the manager told of, to read again
  /// when sharing starts or stops and not at every change of status.
  bool _hadSession = false;

  /// Whether the read the timer is about to ask for must not be skipped.
  bool _isReloadForced = false;

  /// The timer of the debounced read a save or a sync asks for, or null when none is pending.
  Timer? _reloadTimer;

  /// The subscription to what the syncs applied, cancelled when this bloc closes.
  StreamSubscription<OcptAppliedChanges>? _appliedChangesSubscription;

  /// The subscription to the local edits, cancelled when this bloc closes.
  StreamSubscription<void>? _localEditsSubscription;

  /// The subscription to the open project changing, cancelled when this bloc closes.
  StreamSubscription<Object?>? _projectSubscription;

  /// The subscription to the sync session starting and stopping, cancelled when this bloc closes.
  StreamSubscription<Object?>? _sessionSubscription;

  /// Class constructor
  ///
  /// The managers default to the registered ones, and are null when there is none.
  OcptConsistencyBloc({
    OcptProjectsManager? projectsManager,
    OcptSyncManager? syncManager,
    OcptPropertiesManager? propertiesManager,
  }) : _logger = buildOcptLogsHelper(_loggerCategory),
       _projectsManager = projectsManager ?? _registered<OcptProjectsManager>(),
       _syncManager = syncManager ?? _registered<OcptSyncManager>(),
       _propertiesManager = propertiesManager ?? _registered<OcptPropertiesManager>(),
       super(const OcptConsistencyState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptConsistencyReloadRequestedEvent>(_onReloadRequested);
    on<OcptConsistencyDismissRequestedEvent>(_onDismissRequested);
    on<OcptConsistencyMergeRequestedEvent>(_onMergeRequested);
    on<OcptConsistencyMergeConfirmedEvent>(_onMergeConfirmed);
    on<OcptConsistencyConfirmationConsumedEvent>(
      (event, emit) => emit(state.copyWithConfirmationConsumed()),
    );
    on<OcptConsistencyNoticeConsumedEvent>((event, emit) => emit(state.copyWithNoticeConsumed()));

    _appliedChangesSubscription = _syncManager?.appliedChanges.listen((changes) {
      if (changes.tableNames.any(_watchedTableNames.contains)) {
        // A name that arrived changes no row the rules read: it is read whatever the fingerprint.
        _reloadSoon(isForced: changes.tableNames.contains('sync_devices'));
      }
    });
    _localEditsSubscription = _syncManager?.localEdits.listen((_) {
      // A save of this replica may make a duplicate of what a peer made; nothing is read for a
      // project that is not shared, which has no alert.
      if (state.isShared) {
        _reloadSoon();
      }
    });
    _projectSubscription = _projectsManager?.currentProjectStream.listen((_) {
      if (!isClosed) {
        add(const OcptConsistencyReloadRequestedEvent());
      }
    });
    _sessionSubscription = _syncManager?.syncStatusChanges.listen((status) {
      final hasSession = status != null;
      if (hasSession != _hadSession) {
        _hadSession = hasSession;
        _reloadSoon();
      }
    });
  }

  /// {@macro act_flutter_utility.MixinAsyncInitBloc.initAsyncBloc}
  ///
  /// Reads the alerts once.
  @protected
  @override
  Future<void> initAsyncBloc({required Emitter<OcptConsistencyState> emit}) async {
    await super.initAsyncBloc(emit: emit);
    _hadSession = _syncManager?.syncStatus != null;
    await _read(emit, skipIfUnchanged: false);
  }

  /// Ask for a read a moment from now: a burst of saves or of syncs is read once. The read is
  /// skipped when the rows did not move, unless [isForced].
  void _reloadSoon({bool isForced = false}) {
    if (isClosed) {
      return;
    }

    _isReloadForced = _isReloadForced || isForced;
    _reloadTimer?.cancel();
    _reloadTimer = Timer(const Duration(milliseconds: 500), () {
      if (!isClosed) {
        final skipIfUnchanged = !_isReloadForced;
        _isReloadForced = false;
        add(OcptConsistencyReloadRequestedEvent(skipIfUnchanged: skipIfUnchanged));
      }
    });
  }

  /// Read the alerts again, unless the event allows to skip a read that would find nothing new.
  Future<void> _onReloadRequested(
    OcptConsistencyReloadRequestedEvent event,
    Emitter<OcptConsistencyState> emit,
  ) => _read(emit, skipIfUnchanged: event.skipIfUnchanged);

  /// Dismiss the alert of [event] for every replica, then read the alerts again.
  Future<void> _onDismissRequested(
    OcptConsistencyDismissRequestedEvent event,
    Emitter<OcptConsistencyState> emit,
  ) async {
    final project = _projectsManager?.currentProject;
    final service = _syncManager?.consistencyService;
    if (project == null || service == null || project.isReadOnly || _isActing) {
      return;
    }

    var isFailure = false;
    _isActing = true;
    try {
      final dismissed = await service.dismiss(
        database: project.database,
        alertKey: event.alert.key,
      );
      isFailure = dismissed.isError;
      if (!isFailure) {
        _syncManager?.announceLocalChanges(
          const OcptAppliedChanges(tableNames: {'dismissed_alerts'}, screenplayIds: {}),
        );
      }
    } catch (error, stackTrace) {
      isFailure = true;
      _logger.w("An alert could not be dismissed: ${error.runtimeType}", null, stackTrace);
    } finally {
      _isActing = false;
    }

    await _read(emit, skipIfUnchanged: false);
    if (isFailure) {
      emit(state.copyWithNotice(const OcptConsistencyNotice(isFailure: true)));
    }
  }

  /// Ask the page to confirm the merge of the roles of the alert of [event]: the oldest id stays,
  /// the others are folded into it.
  void _onMergeRequested(
    OcptConsistencyMergeRequestedEvent event,
    Emitter<OcptConsistencyState> emit,
  ) {
    final alert = event.alert;
    final roleIds = [
      for (final (table, id) in alert.rows)
        if (table == 'roles') id,
    ];
    if (alert.rule != OcptConsistencyRule.duplicateRole || roleIds.length < 2 || state.isReadOnly) {
      return;
    }

    final name = state.report?.details['roles/${roleIds.first}']?.fields['name'] ?? '';
    emit(
      state.copyWithConfirmation(
        OcptConsistencyMergeConfirmation(
          keptRoleId: roleIds.first,
          mergedRoleIds: roleIds.sublist(1),
          roleName: name,
        ),
      ),
    );
  }

  /// Fold the roles of [event] into the one that stays, then read the alerts again and tell how it
  /// ended when it did not work.
  Future<void> _onMergeConfirmed(
    OcptConsistencyMergeConfirmedEvent event,
    Emitter<OcptConsistencyState> emit,
  ) async {
    final project = _projectsManager?.currentProject;
    final service = _syncManager?.consistencyService;
    if (project == null || service == null || project.isReadOnly || _isActing) {
      return;
    }

    var isFailure = false;
    var isDone = false;
    _isActing = true;
    try {
      for (final mergedRoleId in event.mergedRoleIds) {
        if (isFailure) {
          continue;
        }

        final merged = await service.mergeRoles(
          database: project.database,
          keptRoleId: event.keptRoleId,
          mergedRoleId: mergedRoleId,
        );
        isFailure = merged.isError;
        isDone = isDone || merged.value == OcptConflictResolveOutcome.resolved;
      }
      if (isDone) {
        _syncManager?.announceLocalChanges(
          const OcptAppliedChanges(tableNames: _roleMergeTableNames, screenplayIds: {}),
        );
      }
    } catch (error, stackTrace) {
      isFailure = true;
      _logger.w("Roles could not be merged: ${error.runtimeType}", null, stackTrace);
    } finally {
      _isActing = false;
    }

    await _read(emit, skipIfUnchanged: false);
    if (isFailure || !isDone) {
      emit(state.copyWithNotice(OcptConsistencyNotice(isFailure: isFailure)));
    }
  }

  /// Read the alerts, the names and the read-only state, and emit them when the read succeeded;
  /// answer without computing when [skipIfUnchanged] and the rows the rules read did not move.
  Future<void> _read(Emitter<OcptConsistencyState> emit, {required bool skipIfUnchanged}) async {
    final project = _projectsManager?.currentProject;
    final syncManager = _syncManager;
    if (project == null || syncManager == null) {
      return;
    }

    try {
      final known = skipIfUnchanged ? state.report?.fingerprint : null;
      final read = await syncManager.consistencyService.load(
        database: project.fileDatabase,
        knownFingerprint: known,
      );
      final report = read.isError ? null : read.value;
      if (!read.isError && report == null && state.isReadOnly != project.isReadOnly) {
        emit(state.copyWithReadOnly(isReadOnly: project.isReadOnly));
      } else if (report != null) {
        final names = await syncManager.deviceService.loadNames(database: project.fileDatabase);
        final ownDeviceId = state.ownDeviceId.isNotEmpty
            ? state.ownDeviceId
            : (await _propertiesManager?.loadOrCreateDeviceId()) ?? '';
        if (!names.isError) {
          emit(
            state.copyWithRead(
              report: report,
              deviceNames: names.value ?? const {},
              ownDeviceId: ownDeviceId,
              isReadOnly: project.isReadOnly,
            ),
          );
        }
      }
    } catch (error, stackTrace) {
      _logger.w("The alerts could not be read: ${error.runtimeType}", null, stackTrace);
    }
  }

  /// Get the registered manager of type [T], or null when none is.
  static T? _registered<T extends Object>() {
    if (AbsGlobalManager.instance == null) {
      return null;
    }

    final managers = globalGetIt();

    return managers.isRegistered<T>() ? managers.get<T>() : null;
  }

  /// {@macro act_flutter_utility.BlocForMixin.close}
  @override
  Future<void> close() async {
    _reloadTimer?.cancel();
    await _appliedChangesSubscription?.cancel();
    await _projectSubscription?.cancel();
    await _localEditsSubscription?.cancel();
    await _sessionSubscription?.cancel();

    return super.close();
  }
}
