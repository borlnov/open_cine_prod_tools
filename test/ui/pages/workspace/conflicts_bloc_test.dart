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

  /// Insert a shot of the project's screenplay named [id].
  Future<void> insertShot(String id) async {
    final project = projectsManager.currentProject!;
    final database = project.fileDatabase;
    await database
        .into(database.ocptShotsTable)
        .insert(
          OcptShotsTableCompanion.insert(
            id: id,
            screenplayId: project.primaryScreenplayId,
            position: 0,
          ),
        );
  }

  /// Write a conflict about the column [column] of the shot [shotId].
  Future<void> insertFieldConflict(
    String id,
    String shotId, {
    required OcptSyncConflictKind kind,
    String column = 'shotSize',
    String winnerDeviceId = 'device-julie',
    String? loserDeviceId,
    String winnerText = 'WS',
    String loserText = 'CU',
  }) async {
    final database = projectsManager.currentProject!.fileDatabase;
    await database
        .into(database.ocptSyncConflictsTable)
        .insert(
          OcptSyncConflictsTableCompanion.insert(
            id: id,
            kind: kind,
            targetTableName: 'shots',
            rowId: shotId,
            columnName: Value(column),
            winnerText: Value(winnerText),
            loserText: Value(loserText),
            winnerDeviceId: Value(winnerDeviceId),
            loserDeviceId: Value(loserDeviceId ?? ownDeviceId),
            detectedAt: DateTime.now(),
          ),
        );
  }

  test('the places of the journal are read when its section opens, not before', () async {
    await insertShot('shot-1');
    await insertShot('shot-2');
    await insertFieldConflict(
      'journal-1',
      'shot-1',
      kind: OcptSyncConflictKind.fieldJournal,
      winnerText: '"WS"',
      loserText: '"CU"',
    );
    await insertFieldConflict(
      'open-1',
      'shot-2',
      kind: OcptSyncConflictKind.fieldOverwritten,
      column: 'notes',
      winnerText: '"Notes of Julie"',
      loserText: '"Notes of mine"',
    );
    final bloc = buildBloc();
    final loaded = await waitFor(bloc, (state) => state.fieldCards.isNotEmpty);

    expect(loaded.journal, hasLength(1));
    expect(loaded.fieldContext.places, contains('shots/shot-2'));
    expect(loaded.fieldContext.places, isNot(contains('shots/shot-1')));

    bloc.add(const OcptConflictsJournalToggledEvent(isExpanded: true));
    final opened = await waitFor(bloc, (state) => state.isJournalExpanded);
    expect(opened.fieldContext.places, contains('shots/shot-1'));
    expect(opened.fieldContext.places, contains('shots/shot-2'));

    // A later read keeps them while the section stays open.
    bloc.add(const OcptConflictsReloadRequestedEvent());
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(bloc.state.fieldContext.places, contains('shots/shot-1'));

    bloc.add(const OcptConflictsJournalToggledEvent(isExpanded: false));
    await waitFor(bloc, (state) => !state.isJournalExpanded);
    bloc.add(const OcptConflictsReloadRequestedEvent());
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(bloc.state.fieldContext.places, isNot(contains('shots/shot-1')));
    await bloc.close();
  });

  test('a read that would find the same conflicts is not made', () async {
    await insertShot('shot-1');
    await insertShot('shot-2');
    await insertFieldConflict(
      'open-1',
      'shot-1',
      kind: OcptSyncConflictKind.fieldOverwritten,
      column: 'notes',
      winnerText: '"Notes of Julie"',
      loserText: '"Notes of mine"',
    );
    final bloc = buildBloc();
    final loaded = await waitFor(bloc, (state) => state.fieldCards.isNotEmpty);
    expect(loaded.readFingerprint, isNotEmpty);
    final emitted = <OcptConflictsState>[];
    final subscription = bloc.stream.listen(emitted.add);

    // A value changed with no stamp is what a read would find and the fingerprint does not: a sync
    // of a table no conflict is about is then not read, a plain read is.
    await projectsManager.currentProject!.fileDatabase.customStatement(
      "UPDATE shots SET notes = 'Changed in place' WHERE id = 'shot-1'",
    );
    syncManager.controller.add(const OcptAppliedChanges(tableNames: {'shots'}, screenplayIds: {}));
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(emitted, isEmpty);

    bloc.add(const OcptConflictsReloadRequestedEvent());
    final read = await waitFor(
      bloc,
      (state) => state.fieldCards.single.currentValue == 'Changed in place',
    );
    expect(read.readFingerprint, loaded.readFingerprint);

    // A conflict that arrives is read, though only a shot table is told of.
    await insertFieldConflict(
      'open-2',
      'shot-2',
      kind: OcptSyncConflictKind.fieldOverwritten,
      column: 'notes',
      winnerText: '"Other notes"',
      loserText: '"Mine"',
    );
    syncManager.controller.add(const OcptAppliedChanges(tableNames: {'shots'}, screenplayIds: {}));
    final changed = await waitFor(bloc, (state) => state.fieldCards.length == 2);
    expect(changed.readFingerprint, isNot(loaded.readFingerprint));

    await subscription.cancel();
    await bloc.close();
  });

  test('the person is told when a conflict ends with their own deletion', () async {
    await insertShot('shot-1');
    final bloc = buildBloc();
    await waitFor(bloc, (state) => state.ownDeviceId.isNotEmpty);

    await insertFieldConflict(
      'deleted-1',
      'shot-1',
      kind: OcptSyncConflictKind.editVersusDelete,
      column: '',
      winnerDeviceId: ownDeviceId,
      loserDeviceId: 'device-julie',
      winnerText: '',
      loserText: '{}',
    );
    announceConflicts();
    final announced = await waitFor(bloc, (state) => state.notice != null);

    expect(announced.notice?.count, 1);
    expect(announced.notice?.isOwnDeletion, isTrue);
    expect(announced.notice?.isReopening, isFalse);
    expect(announced.notice?.otherDeviceId, 'device-julie');
    expect(announced.notice?.tableName, 'shots');
    await bloc.close();
  });

  test('the person is told when somebody else reopens a decided conflict', () async {
    await insertShot('shot-1');
    await insertFieldConflict(
      'field-1',
      'shot-1',
      kind: OcptSyncConflictKind.fieldOverwritten,
      column: 'notes',
      winnerText: '"Julie"',
      loserText: '"Mine"',
    );
    final bloc = buildBloc();
    await waitFor(bloc, (state) => state.fieldCards.isNotEmpty);
    // Two devices decided apart, in two ways nobody put in place.
    await insertDecision('field-1', 'device-julie', '"Julie decided."');
    await insertDecision('field-1', ownDeviceId, '"I decided."');
    announceConflicts();
    final announced = await waitFor(bloc, (state) => state.notice != null);

    expect(announced.notice?.isReopening, isTrue);
    expect(announced.notice?.otherDeviceId, 'device-julie');
    expect(announced.notice?.isOwnDeletion, isFalse);
    await bloc.close();
  });

  test('the kept version is what somebody else wrote since, under their name', () async {
    await insertShot('shot-1');
    await insertFieldConflict(
      'field-1',
      'shot-1',
      kind: OcptSyncConflictKind.fieldOverwritten,
      column: 'notes',
      winnerText: '"Julie notes"',
      loserText: '"My notes"',
    );
    // Léa edited the notes in place after the conflict was told.
    final database = projectsManager.currentProject!.fileDatabase;
    await database.customStatement("UPDATE shots SET notes = 'Notes of Léa' WHERE id = 'shot-1'");
    await database.customStatement(
      'INSERT OR REPLACE INTO row_field_versions '
      '(table_name, row_id, column_name, version, device_id) '
      "VALUES ('shots', 'shot-1', 'notes', 1000000, 'device-lea')",
    );
    final bloc = buildBloc();
    final loaded = await waitFor(bloc, (state) => state.fieldCards.isNotEmpty);

    final kept = loaded.fieldCards.single.kept;
    expect(kept.value, 'Notes of Léa');
    expect(kept.deviceId, 'device-lea');
    await bloc.close();
  });

  test('a decision asked twice at once is written once', () async {
    await insertConflict('c', winnerDeviceId: 'device-julie', loserDeviceId: ownDeviceId);
    final bloc = buildBloc();
    final loaded = await waitFor(bloc, (state) => state.groups.isNotEmpty);

    for (var click = 0; click < 2; click++) {
      bloc.add(
        OcptConflictsResolveRequestedEvent(
          group: loaded.groups.single,
          choice: OcptConflictChoice.keep,
        ),
      );
    }
    await waitFor(bloc, (state) => state.openCount == 0);
    await Future<void>.delayed(const Duration(milliseconds: 300));

    final database = projectsManager.currentProject!.fileDatabase;
    final decisions = await database.select(database.ocptSyncConflictDecisionsTable).get();
    expect(decisions, hasLength(1));
    expect(bloc.state.notice, isNull);
    await bloc.close();
  });

  test('a field decision asked twice at once is written once', () async {
    await insertShot('shot-1');
    await insertFieldConflict(
      'field-1',
      'shot-1',
      kind: OcptSyncConflictKind.fieldOverwritten,
      column: 'notes',
      winnerText: '"Julie notes"',
      loserText: '"My notes"',
    );
    final bloc = buildBloc();
    final loaded = await waitFor(bloc, (state) => state.fieldCards.isNotEmpty);

    for (var click = 0; click < 2; click++) {
      bloc.add(
        OcptConflictsResolveFieldRequestedEvent(
          card: loaded.fieldCards.single,
          choice: OcptConflictChoice.keep,
        ),
      );
    }
    await waitFor(bloc, (state) => state.openCount == 0);
    await Future<void>.delayed(const Duration(milliseconds: 300));

    final database = projectsManager.currentProject!.fileDatabase;
    final decisions = await database.select(database.ocptSyncConflictDecisionsTable).get();
    expect(decisions, hasLength(1));
    await bloc.close();
  });
}
