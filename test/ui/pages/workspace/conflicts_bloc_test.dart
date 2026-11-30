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
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';

import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../ocpt_result_expectations.dart';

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
    String? loserText,
    String stepId = '',
    OcptSyncConflictKind kind = OcptSyncConflictKind.screenplayHunk,
  }) async {
    final project = projectsManager.currentProject!;
    final database = project.fileDatabase;
    await database
        .into(database.ocptSyncConflictsTable)
        .insert(
          OcptSyncConflictsTableCompanion.insert(
            id: id,
            kind: kind,
            targetTableName: 'screenplays',
            rowId: project.primaryScreenplayId,
            screenplayId: Value(project.primaryScreenplayId),
            stepId: Value(stepId),
            loserText: Value(loserText ?? id),
            winnerDeviceId: Value(winnerDeviceId),
            loserDeviceId: Value(loserDeviceId),
            detectedAt: DateTime.utc(2026),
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

  /// Write a decision of [deviceId] about the conflict [conflictId], leaving [outcome].
  Future<void> insertDecision(String conflictId, String deviceId, String outcome) async {
    final database = projectsManager.currentProject!.fileDatabase;
    await database
        .into(database.ocptSyncConflictDecisionsTable)
        .insert(
          OcptSyncConflictDecisionsTableCompanion.insert(
            id: 'decision-$deviceId-$outcome',
            conflictId: conflictId,
            choice: OcptConflictChoice.edit.name,
            outcomeText: Value(outcome),
            outcomeDigest: outcome,
            deviceId: deviceId,
            decidedAt: DateTime.utc(2026, 2),
          ),
        );
  }

  test('a conflict read without announcing is announced once by the next read that does', () async {
    final bloc = buildBloc();
    await waitFor(bloc, (state) => state.ownDeviceId.isNotEmpty);

    await insertConflict('late', winnerDeviceId: 'device-julie', loserDeviceId: ownDeviceId);
    bloc.add(const OcptConflictsReloadRequestedEvent());
    await waitFor(bloc, (state) => state.groups.isNotEmpty);
    expect(bloc.state.notice, isNull);

    announceConflicts();
    final announced = await waitFor(bloc, (state) => state.notice != null);
    expect(announced.notice?.count, 1);

    bloc.add(const OcptConflictsNoticeConsumedEvent());
    await waitFor(bloc, (state) => state.notice == null);
    final epoch = bloc.state.noticeEpoch;
    announceConflicts();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(bloc.state.noticeEpoch, epoch);
    await bloc.close();
  });

  test('a conflict that arrived during a read-only preview is announced once it ends', () async {
    final version = await projectsManager
        .createProjectVersion(name: 'Before', note: '')
        .maybeValueOrFail;
    final bloc = buildBloc();
    await waitFor(bloc, (state) => state.ownDeviceId.isNotEmpty);

    final previewed = await projectsManager.previewVersion(version!.id);
    expect(previewed.status.isSuccess, isTrue);
    await waitFor(bloc, (state) => state.isReadOnly);
    await insertConflict('meanwhile', winnerDeviceId: 'device-julie', loserDeviceId: ownDeviceId);
    announceConflicts();
    await waitFor(bloc, (state) => state.groups.isNotEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(bloc.state.notice, isNull);
    expect(bloc.state.noticeEpoch, 0);

    expect((await projectsManager.exitPreview()).status.isSuccess, isTrue);
    final announced = await waitFor(bloc, (state) => state.notice != null);

    expect(announced.notice?.count, 1);
    expect(announced.isReadOnly, isFalse);
    await bloc.close();
  });

  test('a duplicate row joining a card is not announced again', () async {
    final bloc = buildBloc();
    await waitFor(bloc, (state) => state.ownDeviceId.isNotEmpty);
    await insertConflict(
      'first',
      winnerDeviceId: 'device-julie',
      loserDeviceId: ownDeviceId,
      loserText: 'Lost passage.',
      stepId: 'step-1',
    );
    announceConflicts();
    await waitFor(bloc, (state) => state.notice != null);
    bloc.add(const OcptConflictsNoticeConsumedEvent());
    await waitFor(bloc, (state) => state.notice == null);
    final epoch = bloc.state.noticeEpoch;

    await insertConflict(
      'second',
      winnerDeviceId: 'device-julie',
      loserDeviceId: ownDeviceId,
      loserText: 'Lost passage.',
      stepId: 'step-2',
    );
    announceConflicts();
    final joined = await waitFor(bloc, (state) => state.groups.single.rowIds.length == 2);
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(joined.openCount, 1);
    expect(bloc.state.noticeEpoch, epoch);
    await bloc.close();
  });

  test('a card that reopens is announced once', () async {
    final bloc = buildBloc();
    await waitFor(bloc, (state) => state.ownDeviceId.isNotEmpty);
    await insertConflict('c', winnerDeviceId: 'device-julie', loserDeviceId: ownDeviceId);
    announceConflicts();
    await waitFor(bloc, (state) => state.notice != null);
    bloc.add(const OcptConflictsNoticeConsumedEvent());
    await waitFor(bloc, (state) => state.notice == null);
    final epoch = bloc.state.noticeEpoch;

    await insertDecision('c', 'device-julie', 'Julie decided.');
    await insertDecision('c', 'device-lea', 'Lea decided.');
    announceConflicts();
    final reopened = await waitFor(bloc, (state) => state.noticeEpoch != epoch);

    expect(reopened.notice?.count, 1);
    expect(reopened.openCount, 1);
    bloc.add(const OcptConflictsNoticeConsumedEvent());
    await waitFor(bloc, (state) => state.notice == null);
    announceConflicts();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(bloc.state.noticeEpoch, reopened.noticeEpoch);
    await bloc.close();
  });

  test('putting the other whole text in place asks the page to confirm first', () async {
    await insertConflict(
      'whole',
      winnerDeviceId: 'device-julie',
      loserDeviceId: ownDeviceId,
      loserText: 'The other whole text.',
      kind: OcptSyncConflictKind.screenplayFullText,
    );
    final bloc = buildBloc();
    final loaded = await waitFor(bloc, (state) => state.groups.isNotEmpty);
    final group = loaded.groups.single;

    bloc.add(
      OcptConflictsResolveRequestedEvent(group: group, choice: OcptConflictChoice.takeOther),
    );
    final asked = await waitFor(bloc, (state) => state.confirmation != null);
    expect(asked.confirmation?.group.id, group.id);
    expect(asked.openCount, 1);

    bloc.add(const OcptConflictsConfirmationConsumedEvent());
    await waitFor(bloc, (state) => state.confirmation == null);
    bloc.add(
      OcptConflictsResolveRequestedEvent(
        group: group,
        choice: OcptConflictChoice.takeOther,
        isConfirmed: true,
      ),
    );
    final resolved = await waitFor(bloc, (state) => state.openCount == 0);

    expect(resolved.confirmation, isNull);
    await bloc.close();
  });

  test('the open and resolved cards are worked out once with the state', () async {
    await insertConflict('c', winnerDeviceId: 'device-julie', loserDeviceId: ownDeviceId);
    final bloc = buildBloc();
    final state = await waitFor(bloc, (state) => state.groups.isNotEmpty);

    expect(identical(state.openGroups, state.openGroups), isTrue);
    expect(identical(state.resolvedGroups, state.resolvedGroups), isTrue);
    expect(state.openGroups, hasLength(1));
    expect(state.resolvedGroups, isEmpty);
    await bloc.close();
  });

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

    expect(resolved.resolvedGroups.single.lastDecision?.choice, OcptConflictChoice.keep);
    expect(resolved.resolvedGroups.single.lastDecision?.deviceId, ownDeviceId);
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

  test('the edit dialog waits for the pending edits to be written', () async {
    final bloc = buildBloc();
    var isWritten = false;
    final unregister = bloc.registerFlusher(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      isWritten = true;
    });

    expect(await bloc.flushBeforeEdit(), isTrue);
    expect(isWritten, isTrue);

    unregister();
    await bloc.close();
  });

  test('a pending edit that cannot be written stops the edit and tells the person', () async {
    final bloc = buildBloc();
    bloc.registerFlusher(() async => throw StateError('write failed'));

    expect(await bloc.flushBeforeEdit(), isFalse);
    final state = await waitFor(bloc, (state) => state.notice != null);

    expect(state.notice?.isFailure, isTrue);
    await bloc.close();
  });
}
