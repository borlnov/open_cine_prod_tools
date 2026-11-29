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
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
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

/// Run the tests of [OcptConflictsBloc].
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late OcptPropertiesManager propertiesManager;
  late OcptProjectsManager projectsManager;
  late _ControlledSyncManager syncManager;
  late Directory tempDir;
  late String ownDeviceId;

  setUpAll(() async {
    OcptGlobalManager.instance;
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  setUp(() async {
    await propertiesManager.deleteAll();
    ownDeviceId = await propertiesManager.loadOrCreateDeviceId();
    tempDir = await Directory.systemTemp.createTemp('ocpt_conflicts_bloc_test_');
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

  OcptConflictsBloc buildBloc() => OcptConflictsBloc(
    projectsManager: projectsManager,
    syncManager: syncManager,
    propertiesManager: propertiesManager,
  );

  /// Write an open conflict about the project's screenplay.
  Future<void> insertConflict(
    String id, {
    required String winnerDeviceId,
    required String loserDeviceId,
  }) async {
    final project = projectsManager.currentProject!;
    final database = project.fileDatabase;
    await database
        .into(database.ocptSyncConflictsTable)
        .insert(
          OcptSyncConflictsTableCompanion.insert(
            id: id,
            kind: OcptSyncConflictKind.screenplayHunk,
            targetTableName: 'screenplays',
            rowId: project.primaryScreenplayId,
            screenplayId: Value(project.primaryScreenplayId),
            loserText: Value(id),
            winnerDeviceId: Value(winnerDeviceId),
            loserDeviceId: Value(loserDeviceId),
            detectedAt: DateTime.utc(2026),
            status: OcptSyncConflictStatus.open,
          ),
        );
  }

  /// Announce that a sync applied some conflicts.
  void announceConflicts() => syncManager.controller.add(
    const OcptAppliedChanges(tableNames: {'sync_conflicts'}, screenplayIds: {}),
  );

  Future<OcptConflictsState> waitFor(
    OcptConflictsBloc bloc,
    bool Function(OcptConflictsState state) predicate,
  ) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 10));
  }

  test('reads the conflicts already there without announcing them', () async {
    await insertConflict('old', winnerDeviceId: 'other', loserDeviceId: ownDeviceId);

    final bloc = buildBloc();
    final state = await waitFor(bloc, (state) => state.groups.isNotEmpty);

    expect(state.openCount, 1);
    expect(state.ownDeviceId, ownDeviceId);
    expect(state.notice, isNull);
    await bloc.close();
  });

  test('announces a conflict about an edit of this device once, naming the other device', () async {
    final bloc = buildBloc();
    await waitFor(bloc, (state) => state.ownDeviceId.isNotEmpty);

    await insertConflict('new', winnerDeviceId: 'device-julie', loserDeviceId: ownDeviceId);
    announceConflicts();
    final announced = await waitFor(bloc, (state) => state.notice != null);

    expect(announced.notice?.count, 1);
    expect(announced.notice?.otherDeviceId, 'device-julie');

    // The same conflict met again by a later sync is not news.
    bloc.add(const OcptConflictsNoticeConsumedEvent());
    await waitFor(bloc, (state) => state.notice == null);
    final epoch = bloc.state.noticeEpoch;
    announceConflicts();
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(bloc.state.noticeEpoch, epoch);
    expect(bloc.state.notice, isNull);
    await bloc.close();
  });

  test(
    'a batch of new conflicts is one notice, and a conflict between two others is none',
    () async {
      final bloc = buildBloc();
      await waitFor(bloc, (state) => state.ownDeviceId.isNotEmpty);

      await insertConflict('a', winnerDeviceId: 'device-julie', loserDeviceId: ownDeviceId);
      await insertConflict('b', winnerDeviceId: ownDeviceId, loserDeviceId: 'device-lea');
      await insertConflict('c', winnerDeviceId: 'device-julie', loserDeviceId: 'device-lea');
      announceConflicts();
      final announced = await waitFor(bloc, (state) => state.notice != null);

      expect(announced.notice?.count, 2);
      expect(announced.notice?.otherDeviceId, isNull);
      expect(announced.openCount, 3);
      await bloc.close();
    },
  );

  test('a decision closes the card and is read back', () async {
    await insertConflict('c', winnerDeviceId: 'device-julie', loserDeviceId: ownDeviceId);
    final bloc = buildBloc();
    final loaded = await waitFor(bloc, (state) => state.groups.isNotEmpty);

    bloc.add(
      OcptConflictsResolveRequestedEvent(
        group: loaded.groups.single,
        choice: OcptConflictChoice.keep,
      ),
    );
    final resolved = await waitFor(bloc, (state) => state.openCount == 0);

    expect(resolved.resolvedGroups.single.record?.choice, OcptConflictChoice.keep);
    expect(resolved.resolvedGroups.single.record?.deviceId, ownDeviceId);
    await bloc.close();
  });

  test('chooses the scope the panel shows', () async {
    final bloc = buildBloc();
    await waitFor(bloc, (state) => !state.isAllModes);

    bloc.add(const OcptConflictsScopeSelectedEvent(isAllModes: true));
    final state = await waitFor(bloc, (state) => state.isAllModes);

    expect(state.isAllModes, isTrue);
    await bloc.close();
  });
}
