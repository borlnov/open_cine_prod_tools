// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_coverage_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_list_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_column.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_editable_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_inspector_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_inspector_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'shot_list_inspector_bloc_test_doubles.dart';

/// Run the tests of the shot list inspector's edits meeting another replica's write.
void main() {
  const twoSceneText = "INT. HOUSE - DAY\n\nAction one.\n\nEXT. GARDEN - NIGHT\n\nAction two.\n";

  late OcptPropertiesManager propertiesManager;

  late OcptProjectsManager projectsManager;

  late Directory tempDir;

  setUpAll(() async {
    // Creating the global manager makes appLogger() (used by the bloc's write error path)
    // resolvable; the bloc's dependencies themselves are passed to it explicitly below.
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  setUp(() async {
    // The in-memory preference store outlives a single test, so every test that reads a
    // preference back seeds the ones it cares about rather than assuming a pristine store.
    await propertiesManager.shotListVisibleColumns.store(OcptShotListColumn.defaultVisibleColumns);
    await propertiesManager.shotListLeftDockFraction.store(OcptWorkspaceDock.leftDefaultFraction);
    await propertiesManager.shotListRightDockFraction.store(OcptWorkspaceDock.rightDefaultFraction);
    await propertiesManager.shotListLastRightDockTab.store(OcptShotListRightDockTab.inspector);

    tempDir = await Directory.systemTemp.createTemp("ocpt_shot_list_inspector_bloc_test_");
    projectsManager = OcptProjectsManager(
      propertiesManager: propertiesManager,
      appLanguageCode: testAppLanguageCode,
    );
    await projectsManager.initLifeCycle();

    final result = await projectsManager.createProject(
      name: "My Movie",
      filePath: p.join(tempDir.path, "movie.ocpt"),
    );
    expect(result.status.isSuccess, isTrue);
  });

  tearDown(() async {
    await projectsManager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  /// Writes [text] as the project's screenplay, which reconciles its scene index and therefore
  /// gives the shot list its sequences.
  Future<void> writeScreenplay(String text) async {
    final project = projectsManager.currentProject!;

    await projectsManager.screenplayService
        .saveScreenplayText(
          database: project.database,
          screenplayId: project.primaryScreenplayId,
          fountainText: text,
          snapshotReason: OcptSnapshotReason.manual,
        )
        .okOrFail;
  }

  /// Builds the mode bloc wired to the test project. Its export manager is a plain one nothing ever
  /// exports through: the exports are the export bloc's own, tested apart.
  OcptShotListBloc buildBloc({OcptShotListService? shotListService}) => OcptShotListBloc(
    projectsManager: projectsManager,
    shotListService: shotListService,
    propertiesManager: propertiesManager,
    routerManager: RecordingRouterManager(),
    exportManager: OcptExportManager(fileSelectorManager: const FileSelectorManager()),
  );

  /// Builds the inspector bloc of [modeBloc]. [fieldEditDebounce] defaults to a short duration so
  /// tests exercising the field-edit debounce don't have to wait out the real 2 s one.
  OcptShotListInspectorBloc buildInspector(
    OcptShotListBloc modeBloc, {
    Duration fieldEditDebounce = const Duration(milliseconds: 30),
    OcptShotCoverageService? shotCoverageService,
  }) => OcptShotListInspectorBloc(
    modeBloc: modeBloc,
    projectsManager: projectsManager,
    shotCoverageService: shotCoverageService,
    fieldEditDebounce: fieldEditDebounce,
  );

  /// Waits for the first state of [bloc] matching [predicate] (the current one included).
  Future<OcptShotListState> waitForState(
    OcptShotListBloc bloc,
    bool Function(OcptShotListState state) predicate,
  ) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  /// Waits for the first state of [inspector] matching [predicate] (the current one included): for
  /// a state that is only there for a moment, like a pending edit while its short debounce runs,
  /// which polling could step over.
  Future<OcptShotListInspectorState> waitForInspector(
    OcptShotListInspectorBloc inspector,
    bool Function(OcptShotListInspectorState state) predicate,
  ) async {
    if (predicate(inspector.state)) {
      return inspector.state;
    }

    return inspector.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  /// Closes the inspector and the mode, in the order the widget tree does.
  Future<void> closeAll(OcptShotListInspectorBloc inspector, OcptShotListBloc mode) async {
    await inspector.close();
    await mode.close();
  }

  /// Write [column] (SQL name) of shot [shotId] as a peer would have, stamped by it.
  Future<void> peerWrites(String shotId, String column, String dartColumn, String value) async {
    final database = projectsManager.currentProject!.database;
    await database.customStatement('UPDATE shots SET $column = ? WHERE id = ?', [value, shotId]);
    await database.customStatement(
      'INSERT OR REPLACE INTO row_field_versions '
      '(table_name, row_id, column_name, version, device_id) VALUES (?, ?, ?, ?, ?)',
      [
        'shots',
        shotId,
        dartColumn,
        1000000 + DateTime.now().microsecondsSinceEpoch % 100000,
        'peer',
      ],
    );
  }

  /// Get the conflict rows of [kind] the project holds.
  Future<List<OcptSyncConflictRow>> conflictsOf(OcptSyncConflictKind kind) async {
    final database = projectsManager.currentProject!.database;
    final rows = await database.select(database.ocptSyncConflictsTable).get();

    return rows.where((row) => row.kind == kind).toList();
  }

  /// Open a shot, make the inspector type [field] up to [typed], and let a peer write [peerValue]
  /// (when not null) before the typed text is flushed.
  Future<void> typeWhilePeerWrites({
    required OcptShotListEditableField field,
    required String column,
    required String dartColumn,
    required String? peerValue,
    required void Function(
      String text,
      String stored,
      List<OcptSyncConflictRow> long,
      List<OcptSyncConflictRow> journal,
    )
    check,
  }) async {
    await writeScreenplay(twoSceneText);
    final mode = buildBloc();
    final inspector = buildInspector(mode, fieldEditDebounce: const Duration(seconds: 30));
    await waitForState(mode, (state) => !state.isLoading);
    mode.add(const OcptShotListShotCreationRequestedEvent());
    final created = await waitForState(mode, (state) => state.totalShotCount == 1);
    final shotId = created.selectedShotId!;

    inspector.add(
      OcptShotListShotFieldChangedEvent(shotId: shotId, field: field, rawValue: 'typed'),
    );
    await waitForInspector(inspector, (state) => state.pendingFieldEdits.isNotEmpty);
    if (peerValue != null) {
      await peerWrites(shotId, column, dartColumn, peerValue);
      await mode.reload({OcptShotListReloadScope.snapshot});
    }
    // Typing goes on after the peer's text arrived.
    inspector.add(
      OcptShotListShotFieldChangedEvent(shotId: shotId, field: field, rawValue: 'typed more'),
    );
    await waitForInspector(
      inspector,
      (state) => state.pendingFieldEdits.values.contains('typed more'),
    );

    expect(await mode.flushAllPendingWrites(), isTrue);
    final database = projectsManager.currentProject!.database;
    final stored =
        (await database
                .customSelect(
                  'SELECT $column AS v FROM shots WHERE id = ?',
                  variables: [Variable<String>(shotId)],
                )
                .getSingle())
            .read<String>('v');
    check(
      stored,
      stored,
      await conflictsOf(OcptSyncConflictKind.fieldOverwritten),
      await conflictsOf(OcptSyncConflictKind.fieldJournal),
    );
    await closeAll(inspector, mode);
  }

  test('a long text typed on while a peer wrote it keeps both texts', () async {
    await typeWhilePeerWrites(
      field: OcptShotListEditableField.framing,
      column: 'framing',
      dartColumn: 'framing',
      peerValue: 'the peer text',
      check: (text, stored, long, journal) {
        expect(stored, 'typed more');
        expect(long, hasLength(1));
        expect(long.single.loserText, contains('the peer text'));
        expect(journal, isEmpty);
      },
    );
  });

  test('a short value typed on while a peer wrote it is told in the journal', () async {
    await typeWhilePeerWrites(
      field: OcptShotListEditableField.shotSize,
      column: 'shot_size',
      dartColumn: 'shotSize',
      peerValue: 'CU',
      check: (text, stored, long, journal) {
        expect(stored, 'typed more');
        expect(journal, hasLength(1));
        expect(journal.single.loserText, contains('CU'));
        expect(long, isEmpty);
      },
    );
  });

  test('a duration typed on while a peer wrote one is told in the journal', () async {
    await writeScreenplay(twoSceneText);
    final mode = buildBloc();
    final inspector = buildInspector(mode, fieldEditDebounce: const Duration(seconds: 30));
    await waitForState(mode, (state) => !state.isLoading);
    mode.add(const OcptShotListShotCreationRequestedEvent());
    final created = await waitForState(mode, (state) => state.totalShotCount == 1);
    final shotId = created.selectedShotId!;

    inspector.add(
      OcptShotListShotFieldChangedEvent(
        shotId: shotId,
        field: OcptShotListEditableField.estimatedDuration,
        rawValue: '2:00',
      ),
    );
    await waitForInspector(inspector, (state) => state.pendingFieldEdits.isNotEmpty);
    await peerWrites(shotId, 'estimated_duration_ms', 'estimatedDurationMs', '60000');
    await mode.reload({OcptShotListReloadScope.snapshot});

    expect(await mode.flushAllPendingWrites(), isTrue);

    expect(mode.state.selectedShot!.estimatedDurationMs, 120000);
    final journal = await conflictsOf(OcptSyncConflictKind.fieldJournal);
    expect(journal, hasLength(1));
    expect(journal.single.columnName, 'estimatedDurationMs');
    expect(journal.single.loserText, contains('60000'));
    await closeAll(inspector, mode);
  });

  test("a duration left as it was is not written over a peer's", () async {
    await writeScreenplay(twoSceneText);
    final mode = buildBloc();
    final inspector = buildInspector(mode, fieldEditDebounce: const Duration(seconds: 30));
    await waitForState(mode, (state) => !state.isLoading);
    mode.add(const OcptShotListShotCreationRequestedEvent());
    final created = await waitForState(mode, (state) => state.totalShotCount == 1);
    final shotId = created.selectedShotId!;

    // The field showed nothing, and the person left it so: no duration was typed.
    inspector.add(
      OcptShotListShotFieldChangedEvent(
        shotId: shotId,
        field: OcptShotListEditableField.estimatedDuration,
        rawValue: '',
      ),
    );
    await waitForInspector(inspector, (state) => state.pendingFieldEdits.isNotEmpty);
    await peerWrites(shotId, 'estimated_duration_ms', 'estimatedDurationMs', '60000');
    await mode.reload({OcptShotListReloadScope.snapshot});

    expect(await mode.flushAllPendingWrites(), isTrue);

    expect(mode.state.selectedShot!.estimatedDurationMs, 60000);
    expect(await conflictsOf(OcptSyncConflictKind.fieldJournal), isEmpty);
    await closeAll(inspector, mode);
  });

  test('a project nobody else writes to never raises anything', () async {
    await typeWhilePeerWrites(
      field: OcptShotListEditableField.framing,
      column: 'framing',
      dartColumn: 'framing',
      peerValue: null,
      check: (text, stored, long, journal) {
        expect(stored, 'typed more');
        expect(long, isEmpty);
        expect(journal, isEmpty);
      },
    );
  });

  test('fifty peer writes while typing leave one conflict and every keystroke', () async {
    await writeScreenplay(twoSceneText);
    final mode = buildBloc();
    final inspector = buildInspector(mode, fieldEditDebounce: const Duration(seconds: 30));
    await waitForState(mode, (state) => !state.isLoading);
    mode.add(const OcptShotListShotCreationRequestedEvent());
    final created = await waitForState(mode, (state) => state.totalShotCount == 1);
    final shotId = created.selectedShotId!;

    var typed = '';
    for (var i = 0; i < 50; i++) {
      typed += 'k';
      inspector.add(
        OcptShotListShotFieldChangedEvent(
          shotId: shotId,
          field: OcptShotListEditableField.framing,
          rawValue: typed,
        ),
      );
      await peerWrites(shotId, 'framing', 'framing', 'peer $i');
      await mode.reload({OcptShotListReloadScope.snapshot});
      expect(inspector.state.pendingFieldEdits.values, isNotEmpty);
    }
    await waitForInspector(inspector, (state) => state.pendingFieldEdits.values.contains(typed));

    expect(await mode.flushAllPendingWrites(), isTrue);

    final long = await conflictsOf(OcptSyncConflictKind.fieldOverwritten);
    expect(long, hasLength(1));
    expect(long.single.loserText, contains('peer 49'));
    expect(mode.state.selectedShot!.framing, typed);
    await closeAll(inspector, mode);
  });

  test('a flush that fails before a decision keeps the typed text pending', () async {
    await writeScreenplay(twoSceneText);
    final mode = buildBloc();
    final inspector = buildInspector(mode, fieldEditDebounce: const Duration(seconds: 30));
    await waitForState(mode, (state) => !state.isLoading);
    mode.add(const OcptShotListShotCreationRequestedEvent());
    final created = await waitForState(mode, (state) => state.totalShotCount == 1);
    final shotId = created.selectedShotId!;
    inspector.add(
      OcptShotListShotFieldChangedEvent(
        shotId: shotId,
        field: OcptShotListEditableField.framing,
        rawValue: 'typed',
      ),
    );
    await waitForInspector(inspector, (state) => state.pendingFieldEdits.isNotEmpty);
    final database = projectsManager.currentProject!.database;
    await database.customStatement('ALTER TABLE shots RENAME TO shots_gone');

    expect(await mode.flushAllPendingWrites(), isFalse);
    expect(inspector.state.pendingFieldEdits.values, contains('typed'));

    await database.customStatement('ALTER TABLE shots_gone RENAME TO shots');
    await closeAll(inspector, mode);
  });

  test('a flush that failed half way does not write the keys before the failure again', () async {
    await writeScreenplay(twoSceneText);
    final mode = buildBloc();
    final inspector = buildInspector(mode, fieldEditDebounce: const Duration(seconds: 30));
    await waitForState(mode, (state) => !state.isLoading);
    mode.add(const OcptShotListShotCreationRequestedEvent());
    final created = await waitForState(mode, (state) => state.totalShotCount == 1);
    final shotId = created.selectedShotId!;
    for (final field in [OcptShotListEditableField.framing, OcptShotListEditableField.lens]) {
      inspector.add(
        OcptShotListShotFieldChangedEvent(
          shotId: shotId,
          field: field,
          rawValue: 'typed ${field.name}',
        ),
      );
    }
    await waitForInspector(inspector, (state) => state.pendingFieldEdits.length == 2);
    final database = projectsManager.currentProject!.database;
    await database.customStatement(
      'CREATE TRIGGER refuse_lens BEFORE UPDATE ON shots WHEN NEW.lens <> OLD.lens '
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );

    expect(await mode.flushAllPendingWrites(), isFalse);

    // The framing landed; a peer then wrote it, and the refusal is lifted.
    await peerWrites(shotId, 'framing', 'framing', 'the peer framing');
    await database.customStatement('DROP TRIGGER refuse_lens');
    expect(await mode.flushAllPendingWrites(), isTrue);

    final row = await database.select(database.ocptShotsTable).getSingle();
    expect(row.framing, 'the peer framing', reason: 'written once, not again');
    expect(row.lens, 'typed lens');
    await closeAll(inspector, mode);
  });
}
