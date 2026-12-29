// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_changeset_service.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_merge_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alert.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_state.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// An [OcptSyncManager] announcing what the test tells it a sync applied.
class _ControlledSyncManager extends OcptSyncManager {
  /// The controller behind [appliedChanges].
  // ignore: close_sinks, closed by the test's tearDown
  final controller = StreamController<OcptAppliedChanges>.broadcast();

  /// Announce what the test controls.
  @override
  Stream<OcptAppliedChanges> get appliedChanges => controller.stream;

  /// Class constructor
  _ControlledSyncManager({
    required OcptProjectsManager projectsManager,
    required OcptPropertiesManager propertiesManager,
  }) : super(
         projectsManager: projectsManager,
         propertiesManager: propertiesManager,
         changesetService: const OcptChangesetService(
           logger: SilentLogger(),
           mergeService: OcptMergeService(logger: SilentLogger()),
         ),
       );
}

/// Run the tests of [OcptConsistencyBloc].
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late OcptPropertiesManager propertiesManager;
  late OcptProjectsManager projectsManager;
  late _ControlledSyncManager syncManager;
  late Directory tempDir;

  setUpAll(() async {
    OcptGlobalManager.instance;
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  setUp(() async {
    await propertiesManager.deleteAll();
    tempDir = await Directory.systemTemp.createTemp('ocpt_consistency_bloc_test_');
    projectsManager = OcptProjectsManager(
      propertiesManager: propertiesManager,
      appLanguageCode: () => 'en',
    );
    await projectsManager.initLifeCycle();
    final created = await projectsManager.createProject(
      name: 'My Movie',
      filePath: p.join(tempDir.path, 'movie.ocpt'),
    );
    expect(created.status.isSuccess, isTrue);
    syncManager = _ControlledSyncManager(
      projectsManager: projectsManager,
      propertiesManager: propertiesManager,
    );
  });

  tearDown(() async {
    await syncManager.controller.close();
    await projectsManager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  OcptConsistencyBloc buildBloc() => OcptConsistencyBloc(
    projectsManager: projectsManager,
    syncManager: syncManager,
    propertiesManager: propertiesManager,
  );

  OcptProjectDatabase database() => projectsManager.currentProject!.fileDatabase;

  Future<void> pair() => database().customStatement(
    "INSERT INTO sync_pairings (project_id, relay_base_url) VALUES ('p', 'http://relay')",
  );

  /// Stamp the row [id] of [table] as first written by [deviceId].
  Future<void> stampCreator(String table, String id, String deviceId) => database().customStatement(
    'INSERT INTO row_field_versions (table_name, row_id, column_name, version, device_id) '
    "VALUES ('$table', '$id', 'id', 1, '$deviceId')",
  );

  Future<void> addPerson(String id, String deviceId) async {
    await database()
        .into(database().ocptPeopleTable)
        .insert(
          OcptPeopleTableCompanion.insert(
            id: id,
            firstName: const Value('Anne'),
            lastName: const Value('Dupont'),
          ),
        );
    await stampCreator('people', id, deviceId);
  }

  Future<void> addRole(String id, String deviceId) async {
    await database()
        .into(database().ocptRolesTable)
        .insert(
          OcptRolesTableCompanion.insert(id: id, name: 'Le Boucher', kind: OcptRoleKind.silent),
        );
    await stampCreator('roles', id, deviceId);
  }

  Future<OcptConsistencyState> waitFor(
    OcptConsistencyBloc bloc,
    bool Function(OcptConsistencyState state) predicate,
  ) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 10));
  }

  void announce(Set<String> tables) =>
      syncManager.controller.add(OcptAppliedChanges(tableNames: tables, screenplayIds: const {}));

  test('a project that is not shared has no alert and no tab', () async {
    await addPerson('p-a', 'device-a');
    await addPerson('p-b', 'device-b');

    final bloc = buildBloc();
    final state = await waitFor(bloc, (state) => state.report != null);

    expect(state.isShared, isFalse);
    expect(state.countOf(OcptWorkspaceMode.resources), 0);
    expect(state.alertsOf(OcptWorkspaceMode.resources), isEmpty);
    await bloc.close();
  });

  test('a shared project tells its alerts for the mode that edits them only', () async {
    await pair();
    await addPerson('p-a', 'device-a');
    await addPerson('p-b', 'device-b');

    final bloc = buildBloc();
    final state = await waitFor(bloc, (state) => state.report != null);

    expect(state.isShared, isTrue);
    expect(state.countOf(OcptWorkspaceMode.resources), 1);
    expect(state.countOf(OcptWorkspaceMode.budget), 0);
    expect(state.countOf(OcptWorkspaceMode.shotList), 0);
    expect(state.report!.details['people/p-b']?.creatorDeviceId, 'device-b');
    await bloc.close();
  });

  test('a sync that applied rows the rules read brings the new alert, once', () async {
    await pair();
    await addPerson('p-a', 'device-a');
    final bloc = buildBloc();
    await waitFor(bloc, (state) => state.report != null);
    expect(bloc.state.countOf(OcptWorkspaceMode.resources), 0);

    await addPerson('p-b', 'device-b');
    announce({'people'});
    final state = await waitFor(bloc, (state) => state.countOf(OcptWorkspaceMode.resources) == 1);

    expect(
      state.alertsOf(OcptWorkspaceMode.resources).single.rule,
      OcptConsistencyRule.duplicatePerson,
    );
    await bloc.close();
  });

  test('a sync of tasks alone, their dates crossed, brings the alert of the window', () async {
    await pair();
    final bloc = buildBloc();
    await waitFor(bloc, (state) => state.report != null);
    expect(bloc.state.countOf(OcptWorkspaceMode.production), 0);

    await database()
        .into(database().ocptTasksTable)
        .insert(
          OcptTasksTableCompanion.insert(
            id: 't-a',
            startDate: DateTime(2026, 5, 4),
            deadline: DateTime(2026, 5),
          ),
        );
    await stampCreator('tasks', 't-a', 'device-b');
    announce({'tasks'});
    final state = await waitFor(bloc, (state) => state.countOf(OcptWorkspaceMode.production) == 1);

    expect(
      state.alertsOf(OcptWorkspaceMode.production).single.rule,
      OcptConsistencyRule.windowEndsBeforeStart,
    );
    await bloc.close();
  });

  test('a sync of rows no rule reads does not read again', () async {
    await pair();
    await addPerson('p-a', 'device-a');
    await addPerson('p-b', 'device-b');
    final bloc = buildBloc();
    final first = await waitFor(bloc, (state) => state.report != null);

    final emitted = <OcptConsistencyState>[];
    final subscription = bloc.stream.listen(emitted.add);
    announce({'shots'});
    announce({'people'});
    await Future<void>.delayed(const Duration(seconds: 1));
    await subscription.cancel();

    expect(emitted, isEmpty);
    expect(bloc.state, same(first));
    await bloc.close();
  });

  test('dismissing an alert writes it and the alert goes', () async {
    await pair();
    await addPerson('p-a', 'device-a');
    await addPerson('p-b', 'device-b');
    final bloc = buildBloc();
    final state = await waitFor(bloc, (state) => state.countOf(OcptWorkspaceMode.resources) == 1);

    bloc.add(OcptConsistencyDismissRequestedEvent(alert: state.report!.alerts.single));
    await waitFor(bloc, (state) => state.countOf(OcptWorkspaceMode.resources) == 0);

    final rows = await database().customSelect('SELECT alert_key FROM dismissed_alerts').get();
    expect(rows, hasLength(1));
    await bloc.close();
  });

  test('a dismissal that arrives by a sync takes the alert away', () async {
    await pair();
    await addPerson('p-a', 'device-a');
    await addPerson('p-b', 'device-b');
    final bloc = buildBloc();
    final state = await waitFor(bloc, (state) => state.countOf(OcptWorkspaceMode.resources) == 1);

    final key = state.report!.alerts.single.key;
    await database().customStatement(
      "INSERT INTO dismissed_alerts (alert_key, person_tags, dismissed_at, is_deleted) "
      "VALUES ('$key', '', 0, 0)",
    );
    // A sync stamps what it writes, which is what moves the fingerprint.
    await database().customStatement(
      'INSERT INTO row_field_versions (table_name, row_id, column_name, version, device_id) '
      "VALUES ('dismissed_alerts', '$key', 'alertKey', 1, 'device-b')",
    );
    announce({'dismissed_alerts'});
    await waitFor(bloc, (state) => state.countOf(OcptWorkspaceMode.resources) == 0);
    await bloc.close();
  });

  test('merging two hand-made roles asks first, and folds them once confirmed', () async {
    await pair();
    await addRole('r-a', 'device-a');
    await addRole('r-b', 'device-b');
    final bloc = buildBloc();
    final state = await waitFor(bloc, (state) => state.countOf(OcptWorkspaceMode.resources) == 1);

    bloc.add(OcptConsistencyMergeRequestedEvent(alert: state.report!.alerts.single));
    final asked = await waitFor(bloc, (state) => state.confirmation != null);
    expect(asked.confirmation!.keptRoleId, 'r-a');
    expect(asked.confirmation!.mergedRoleIds, ['r-b']);
    expect(asked.confirmation!.roleName, 'Le Boucher');
    // Nothing is written before the person agrees.
    expect(
      await database().customSelect('SELECT id FROM roles WHERE is_deleted = 0').get(),
      hasLength(2),
    );

    bloc
      ..add(const OcptConsistencyConfirmationConsumedEvent())
      ..add(const OcptConsistencyMergeConfirmedEvent(keptRoleId: 'r-a', mergedRoleIds: ['r-b']));
    await waitFor(bloc, (state) => state.countOf(OcptWorkspaceMode.resources) == 0);

    expect(
      await database().customSelect('SELECT id FROM roles WHERE is_deleted = 0').get(),
      hasLength(1),
    );
    await bloc.close();
  });

  test('a merge request about anything but roles asks nothing', () async {
    await pair();
    await addPerson('p-a', 'device-a');
    await addPerson('p-b', 'device-b');
    final bloc = buildBloc();
    final state = await waitFor(bloc, (state) => state.report != null);

    bloc.add(OcptConsistencyMergeRequestedEvent(alert: state.report!.alerts.single));
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(bloc.state.confirmation, isNull);
    await bloc.close();
  });

  test('a merge of roles that are not both live says there was nothing to do', () async {
    await pair();
    await addRole('r-a', 'device-a');
    final bloc = buildBloc();
    await waitFor(bloc, (state) => state.report != null);

    bloc.add(
      const OcptConsistencyMergeConfirmedEvent(keptRoleId: 'r-a', mergedRoleIds: ['r-missing']),
    );
    final told = await waitFor(bloc, (state) => state.notice != null);

    expect(told.notice!.isFailure, isFalse);
    await bloc.close();
  });
}
