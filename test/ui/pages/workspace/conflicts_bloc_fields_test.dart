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
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_work_rows.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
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

/// Run the tests of [OcptConflictsBloc] about conflicts on fields and rows of every mode.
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

  /// Insert the person [id], named [first], whose notes read [notes].
  Future<void> insertPerson(String id, {String first = 'Antoine', String notes = 'kept'}) async {
    final database = projectsManager.currentProject!.fileDatabase;
    await database
        .into(database.ocptPeopleTable)
        .insert(
          OcptPeopleTableCompanion.insert(
            id: id,
            firstName: Value(first),
            lastName: const Value('Morel'),
            notes: Value(notes),
          ),
        );
  }

  /// Write a conflict row about the column [column] (as a stamp spells it) of the person [rowId].
  Future<void> insertFieldConflict(
    String id, {
    required String winnerDeviceId,
    required String loserDeviceId,
    String rowId = 'p1',
    String table = 'people',
    String column = 'notes',
    String loser = 'lost',
    String winner = 'kept',
    OcptSyncConflictKind kind = OcptSyncConflictKind.fieldOverwritten,
    int minute = 0,
    String? deleteValues,
  }) async {
    final database = projectsManager.currentProject!.fileDatabase;
    await database
        .into(database.ocptSyncConflictsTable)
        .insert(
          OcptSyncConflictsTableCompanion.insert(
            id: id,
            kind: kind,
            targetTableName: table,
            rowId: rowId,
            columnName: Value(kind == OcptSyncConflictKind.editVersusDelete ? '' : column),
            winnerText: Value(ocptEncodeFieldValue(winner)),
            loserText: Value(
              kind == OcptSyncConflictKind.editVersusDelete
                  ? (deleteValues ?? ocptEncodeFieldValues({'phone': '0612'}))
                  : ocptEncodeFieldValue(loser),
            ),
            winnerDeviceId: Value(winnerDeviceId),
            loserDeviceId: Value(loserDeviceId),
            detectedAt: DateTime.now().toUtc().add(Duration(minutes: minute)),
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

  /// Read the notes of the person `p1` from the project file.
  Future<String> notesOfPerson() async {
    final database = projectsManager.currentProject!.fileDatabase;

    return (await (database.select(
      database.ocptPeopleTable,
    )..where((table) => table.id.equals('p1'))).getSingle()).notes;
  }

  test(
    'the work listed in a deleted object is read apart from the values that were edited',
    () async {
      await insertPerson('p1');
      await insertFieldConflict(
        'd1',
        winnerDeviceId: 'device-julie',
        loserDeviceId: ownDeviceId,
        kind: OcptSyncConflictKind.editVersusDelete,
        deleteValues: ocptEncodeFieldValues({
          'phone': '0612',
          ocptWorkValuesKey: ocptWorkRowsText(['shots/s2', 'sets/x1']),
        }),
      );

      final bloc = buildBloc();
      final state = await waitFor(bloc, (state) => state.fieldCards.isNotEmpty);

      final head = state.fieldCards.single.head;
      expect(head.editedValues.keys, ['phone']);
      expect(head.workRows, ['sets/x1', 'shots/s2']);
      await bloc.close();
    },
  );

  test('a conflict on a long text of another mode is a card, counted for its mode only', () async {
    await insertPerson('p1');
    await insertFieldConflict('c1', winnerDeviceId: 'device-julie', loserDeviceId: ownDeviceId);
    await insertFieldConflict(
      'j1',
      winnerDeviceId: 'device-julie',
      loserDeviceId: ownDeviceId,
      column: 'phone',
      kind: OcptSyncConflictKind.fieldJournal,
    );

    final bloc = buildBloc();
    final state = await waitFor(bloc, (state) => state.fieldCards.isNotEmpty);

    expect(state.openCount, 1);
    expect(state.openCountOf(OcptWorkspaceMode.resources), 1);
    expect(state.openCountOf(OcptWorkspaceMode.shotList), 0);
    expect(state.modesWithOpenConflicts, {OcptWorkspaceMode.resources});
    expect(state.journal, hasLength(1));
    expect(state.openFor('people', 'p1'), hasLength(1));
    expect(state.openFor('people', 'p1', 'notes'), hasLength(1));
    expect(state.openFor('people', 'p1', 'phone'), isEmpty);
    expect(identical(state.openFor('people', 'p1'), state.openFor('people', 'p1')), isTrue);
    expect(state.fieldContext.placeOf('people', 'p1')?.object.text, 'Antoine Morel');
    expect(state.fieldContext.currencyCode, hasLength(3));
    await bloc.close();
  });

  test('a table nobody edits in a mode is counted in no mode', () async {
    await insertFieldConflict(
      'c1',
      winnerDeviceId: 'device-julie',
      loserDeviceId: ownDeviceId,
      table: 'project_dictionary_words',
      rowId: 'w1',
      column: 'word',
    );

    final bloc = buildBloc();
    final state = await waitFor(bloc, (state) => state.fieldCards.isNotEmpty);

    expect(state.openCount, 1);
    expect(state.fieldCards.single.mode, isNull);
    for (final mode in OcptWorkspaceMode.values) {
      expect(state.openCountOf(mode), 0, reason: mode.name);
    }
    await bloc.close();
  });

  test('a chain of rows about one column is one card listing the open values', () async {
    await insertPerson('p1');
    await insertFieldConflict(
      'c1',
      winnerDeviceId: 'device-julie',
      loserDeviceId: ownDeviceId,
      loser: 'first',
    );
    await insertFieldConflict(
      'c2',
      winnerDeviceId: 'device-julie',
      loserDeviceId: 'device-lea',
      loser: 'second',
      minute: 1,
    );

    final bloc = buildBloc();
    final state = await waitFor(bloc, (state) => state.fieldCards.isNotEmpty);

    expect(state.fieldCards, hasLength(1));
    expect(state.openCount, 1);
    expect([for (final other in state.fieldCards.single.others) other.value], ['second', 'first']);
    await bloc.close();
  });

  test('announces a field conflict about an edit of this device, once, naming the field', () async {
    await insertPerson('p1');
    final bloc = buildBloc();
    await waitFor(bloc, (state) => state.ownDeviceId.isNotEmpty);

    await insertFieldConflict('c1', winnerDeviceId: 'device-julie', loserDeviceId: ownDeviceId);
    announceConflicts();
    final announced = await waitFor(bloc, (state) => state.notice != null);

    expect(announced.notice?.count, 1);
    expect(announced.notice?.otherDeviceId, 'device-julie');
    expect(announced.notice?.tableName, 'people');
    expect(announced.notice?.rowId, 'p1');
    expect(announced.notice?.columnName, 'notes');

    bloc.add(const OcptConflictsNoticeConsumedEvent());
    await waitFor(bloc, (state) => state.notice == null);
    final epoch = bloc.state.noticeEpoch;
    announceConflicts();
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(bloc.state.noticeEpoch, epoch);
    await bloc.close();
  });

  test('a batch is one notice and a conflict between two others is none', () async {
    await insertPerson('p1');
    final bloc = buildBloc();
    await waitFor(bloc, (state) => state.ownDeviceId.isNotEmpty);

    await insertFieldConflict('a', winnerDeviceId: 'device-julie', loserDeviceId: ownDeviceId);
    await insertFieldConflict(
      'b',
      winnerDeviceId: 'device-julie',
      loserDeviceId: ownDeviceId,
      column: 'travelNotes',
    );
    await insertFieldConflict(
      'c',
      winnerDeviceId: 'device-julie',
      loserDeviceId: 'device-lea',
      column: 'hmcNotes',
    );
    announceConflicts();
    final announced = await waitFor(bloc, (state) => state.notice != null);

    expect(announced.notice?.count, 2);
    expect(announced.notice?.tableName, isNull);
    expect(announced.openCount, 3);
    await bloc.close();
  });

  test(
    'the journal is never announced, and the conflicts of a project that opens are not news',
    () async {
      await insertPerson('p1');
      await insertFieldConflict('c0', winnerDeviceId: 'device-julie', loserDeviceId: ownDeviceId);
      final bloc = buildBloc();
      final loaded = await waitFor(bloc, (state) => state.fieldCards.isNotEmpty);
      expect(loaded.notice, isNull);

      await insertFieldConflict(
        'j1',
        winnerDeviceId: 'device-julie',
        loserDeviceId: ownDeviceId,
        column: 'phone',
        kind: OcptSyncConflictKind.fieldJournal,
      );
      announceConflicts();
      await waitFor(bloc, (state) => state.journal.isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 200));

      expect(bloc.state.notice, isNull);
      await bloc.close();
    },
  );

  test('keeping closes the card and leaves the value', () async {
    await insertPerson('p1');
    await insertFieldConflict('c1', winnerDeviceId: 'device-julie', loserDeviceId: ownDeviceId);
    final bloc = buildBloc();
    final loaded = await waitFor(bloc, (state) => state.fieldCards.isNotEmpty);

    bloc.add(
      OcptConflictsResolveFieldRequestedEvent(
        card: loaded.fieldCards.single,
        choice: OcptConflictChoice.keep,
      ),
    );
    final resolved = await waitFor(bloc, (state) => state.openCount == 0);

    expect(resolved.resolvedFieldCards.single.lastDecision?.choice, OcptConflictChoice.keep);
    expect(await notesOfPerson(), 'kept');
    await bloc.close();
  });

  test('taking the other writes the value, and a chain is decided as one', () async {
    await insertPerson('p1');
    await insertFieldConflict(
      'c1',
      winnerDeviceId: 'device-julie',
      loserDeviceId: ownDeviceId,
      loser: 'first',
    );
    await insertFieldConflict(
      'c2',
      winnerDeviceId: 'device-julie',
      loserDeviceId: ownDeviceId,
      loser: 'second',
      minute: 1,
    );
    final bloc = buildBloc();
    final loaded = await waitFor(bloc, (state) => state.fieldCards.isNotEmpty);

    bloc.add(
      OcptConflictsResolveFieldRequestedEvent(
        card: loaded.fieldCards.single,
        choice: OcptConflictChoice.takeOther,
        takenConflictId: 'c1',
      ),
    );
    final resolved = await waitFor(bloc, (state) => state.openCount == 0);

    expect(await notesOfPerson(), 'first');
    expect(resolved.resolvedFieldCards, hasLength(1));
    await bloc.close();
  });

  test('editing writes the composed value', () async {
    await insertPerson('p1');
    await insertFieldConflict('c1', winnerDeviceId: 'device-julie', loserDeviceId: ownDeviceId);
    final bloc = buildBloc();
    final loaded = await waitFor(bloc, (state) => state.fieldCards.isNotEmpty);

    bloc.add(
      OcptConflictsResolveFieldRequestedEvent(
        card: loaded.fieldCards.single,
        choice: OcptConflictChoice.edit,
        editedValue: 'both of them',
      ),
    );
    await waitFor(bloc, (state) => state.openCount == 0);

    expect(await notesOfPerson(), 'both of them');
    await bloc.close();
  });

  test('taking back a value of the journal writes it and leaves the journal', () async {
    await insertPerson('p1');
    await insertFieldConflict(
      'j1',
      winnerDeviceId: 'device-julie',
      loserDeviceId: ownDeviceId,
      loser: 'old notes',
      kind: OcptSyncConflictKind.fieldJournal,
    );
    final bloc = buildBloc();
    final loaded = await waitFor(bloc, (state) => state.journal.isNotEmpty);

    bloc.add(OcptConflictsTakeBackRequestedEvent(entry: loaded.journal.single));
    final taken = await waitFor(bloc, (state) => state.journal.isEmpty);

    expect(taken.openCount, 0);
    expect(await notesOfPerson(), 'old notes');
    await bloc.close();
  });

  test('restoring a deleted row brings it back, and leaving it deleted keeps it so', () async {
    await insertPerson('p1');
    final database = projectsManager.currentProject!.fileDatabase;
    await (database.update(database.ocptPeopleTable)..where((table) => table.id.equals('p1')))
        .write(const OcptPeopleTableCompanion(isDeleted: Value(true)));
    await insertFieldConflict(
      'd1',
      winnerDeviceId: 'device-lea',
      loserDeviceId: ownDeviceId,
      kind: OcptSyncConflictKind.editVersusDelete,
    );
    final bloc = buildBloc();
    final loaded = await waitFor(bloc, (state) => state.fieldCards.isNotEmpty);
    expect(loaded.fieldCards.single.isEditVersusDelete, isTrue);

    bloc.add(
      OcptConflictsResolveFieldRequestedEvent(
        card: loaded.fieldCards.single,
        choice: OcptConflictChoice.restore,
      ),
    );
    await waitFor(bloc, (state) => state.openCount == 0);

    final row = await (database.select(
      database.ocptPeopleTable,
    )..where((table) => table.id.equals('p1'))).getSingle();
    expect(row.isDeleted, isFalse);
    expect(row.phone, '0612');
    await bloc.close();
  });

  test('a decision whose conflict changed meanwhile says so and writes nothing', () async {
    await insertPerson('p1');
    await insertFieldConflict('c1', winnerDeviceId: 'device-julie', loserDeviceId: ownDeviceId);
    final bloc = buildBloc();
    final loaded = await waitFor(bloc, (state) => state.fieldCards.isNotEmpty);
    final stale = loaded.fieldCards.single;

    final database = projectsManager.currentProject!.fileDatabase;
    await database
        .into(database.ocptSyncConflictDecisionsTable)
        .insert(
          OcptSyncConflictDecisionsTableCompanion.insert(
            id: 'decision-julie',
            conflictId: 'c1',
            choice: OcptConflictChoice.keep.name,
            outcomeText: Value(ocptEncodeFieldValue('kept')),
            outcomeDigest: 'digest',
            deviceId: 'device-julie',
            decidedAt: DateTime.utc(2026, 2),
          ),
        );
    bloc.add(
      OcptConflictsResolveFieldRequestedEvent(card: stale, choice: OcptConflictChoice.takeOther),
    );
    final answered = await waitFor(bloc, (state) => state.notice != null);

    expect(answered.notice?.outcome, OcptConflictResolveOutcome.changed);
    expect(await notesOfPerson(), 'kept');
    await bloc.close();
  });

  test('a preview refuses every decision about a field', () async {
    await insertPerson('p1');
    await insertFieldConflict('c1', winnerDeviceId: 'device-julie', loserDeviceId: ownDeviceId);
    final version = await projectsManager
        .createProjectVersion(name: 'Before', note: '')
        .maybeValueOrFail;
    final bloc = buildBloc();
    final loaded = await waitFor(bloc, (state) => state.fieldCards.isNotEmpty);

    expect((await projectsManager.previewVersion(version!.id)).status.isSuccess, isTrue);
    await waitFor(bloc, (state) => state.isReadOnly);
    bloc.add(
      OcptConflictsResolveFieldRequestedEvent(
        card: loaded.fieldCards.single,
        choice: OcptConflictChoice.keep,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(bloc.state.openCount, 1);
    expect(bloc.state.localDecisionEpoch, 0);
    await bloc.close();
  });
}
