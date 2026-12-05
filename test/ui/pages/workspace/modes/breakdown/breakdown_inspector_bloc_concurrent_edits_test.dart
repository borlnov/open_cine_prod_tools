// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:drift/drift.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_breakdown_scene.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_target_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_editable_field.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/breakdown_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/breakdown_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/breakdown/breakdown_inspector_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../../../ocpt_result_expectations.dart';

/// A router manager whose [pop] does nothing: these bloc tests don't build a real GoRouter for it
/// to operate on.
class _RecordingRouterManager extends OcptRouterManager {
  /// Ignore the pop: this double navigates nowhere.
  @override
  void pop<Y extends Object?>([Y? result]) {}
}

/// Run the tests of [OcptBreakdownInspectorBloc].
void main() {
  late OcptPropertiesManager propertiesManager;
  late OcptProjectsManager projectsManager;
  late Directory tempDir;

  setUpAll(() async {
    // Creating the global manager makes appLogger() resolvable; the bloc's dependencies
    // themselves are passed to it explicitly below.
    OcptGlobalManager.instance;

    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp("ocpt_breakdown_inspector_bloc_test_");
    projectsManager = OcptProjectsManager(
      propertiesManager: propertiesManager,
      appLanguageCode: () => "en",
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
  /// gives the breakdown mode its scenes.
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

  /// Writes a one-scene screenplay, an element tagged in it, and returns the scene and element
  /// ids the rest of a test writes against.
  Future<({String sceneId, String elementId})> writeTaggedElement() async {
    await writeScreenplay("INT. HOUSE - DAY\n\nA lamp sits on the desk.\n");
    final project = projectsManager.currentProject!;
    final sceneId = (await (project.database.select(
      project.database.ocptScenesTable,
    )).get()).single.id;

    final elementId = await projectsManager.elementsService
        .createElement(
          database: project.database,
          name: "Desk lamp",
          category: OcptElementCategory.prop,
          sourceKind: OcptElementSourceKind.owned,
        )
        .maybeValueOrFail;

    await projectsManager.breakdownService
        .createTag(
          database: project.database,
          sceneId: sceneId,
          startOffset: 2,
          endOffset: 6,
          taggedText: "lamp",
          targetKind: OcptBreakdownTargetKind.element,
          targetId: elementId!,
        )
        .maybeValueOrFail;

    return (sceneId: sceneId, elementId: elementId);
  }

  /// Reads the live scenes of the open project, with their breakdown rows.
  Future<List<OcptBreakdownScene>> readScenes() => projectsManager.breakdownService
      .loadScenes(
        database: projectsManager.currentProject!.database,
        screenplayId: projectsManager.currentProject!.primaryScreenplayId,
        episodeNumber: null,
      )
      .valueOrFail;

  /// Builds the mode bloc wired to the test project.
  OcptBreakdownBloc buildBloc() => OcptBreakdownBloc(
    projectsManager: projectsManager,
    propertiesManager: propertiesManager,
    routerManager: _RecordingRouterManager(),
    exportManager: OcptExportManager(fileSelectorManager: const FileSelectorManager()),
  );

  /// Builds the inspector bloc of [modeBloc], writing what is typed after [fieldEditDebounce]
  /// (short by default, so a test exercising the debounce does not wait out the real 2 s one).
  OcptBreakdownInspectorBloc buildInspector(
    OcptBreakdownBloc modeBloc, {
    Duration fieldEditDebounce = const Duration(milliseconds: 30),
  }) => OcptBreakdownInspectorBloc(
    modeBloc: modeBloc,
    projectsManager: projectsManager,
    fieldEditDebounce: fieldEditDebounce,
  );

  /// Waits for the first state of [bloc] matching [predicate] (the current one included).
  Future<S> waitForState<S>(BlocBase<S> bloc, bool Function(S state) predicate) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  /// Write [column] of [table] row [rowId] as a peer would have, stamped by it.
  Future<void> peerWrites(
    String table,
    String rowId,
    String column,
    String dartColumn,
    String value,
  ) async {
    final database = projectsManager.currentProject!.database;
    await database.customStatement('UPDATE $table SET $column = ? WHERE id = ?', [value, rowId]);
    await database.customStatement(
      'INSERT OR REPLACE INTO row_field_versions '
      '(table_name, row_id, column_name, version, device_id) VALUES (?, ?, ?, ?, ?)',
      [table, rowId, dartColumn, 1000000 + DateTime.now().microsecondsSinceEpoch % 100000, 'peer'],
    );
  }

  /// Get the conflict rows of [kind] the project holds.
  Future<List<OcptSyncConflictRow>> conflictsOf(OcptSyncConflictKind kind) async {
    final database = projectsManager.currentProject!.database;

    return (await database.select(database.ocptSyncConflictsTable).get())
        .where((row) => row.kind == kind)
        .toList();
  }

  test('a scene note typed on while a peer wrote it keeps both texts', () async {
    await writeScreenplay("INT. HOUSE - DAY\n\nAction one.\n");
    final bloc = buildBloc();
    final inspector = buildInspector(bloc, fieldEditDebounce: const Duration(days: 1));
    final loaded = await waitForState(bloc, (state) => state.scenes.isNotEmpty);
    final sceneId = loaded.scenes.single.id;
    final database = projectsManager.currentProject!.database;
    await projectsManager.breakdownService
        .updateSceneBreakdown(database: database, sceneId: sceneId, notes: const Value('seed'))
        .okOrFail;
    await bloc.reload({OcptBreakdownReloadScope.snapshot});

    inspector.add(OcptBreakdownSceneNotesChangedEvent(sceneId: sceneId, rawValue: 'typed'));
    await waitForState(inspector, (state) => state.pendingSceneNotesEdits.isNotEmpty);
    final rowId = (await database.select(database.ocptSceneBreakdownsTable).getSingle()).id;
    await peerWrites('scene_breakdowns', rowId, 'notes', 'notes', 'the peer note');
    await bloc.reload({OcptBreakdownReloadScope.snapshot});
    inspector.add(OcptBreakdownSceneNotesChangedEvent(sceneId: sceneId, rawValue: 'typed more'));
    await waitForState(
      inspector,
      (state) => state.pendingSceneNotesEdits.values.contains('typed more'),
    );

    expect(await bloc.flushAllPendingWrites(), isTrue);

    expect((await readScenes()).single.notes, 'typed more');
    final long = await conflictsOf(OcptSyncConflictKind.fieldOverwritten);
    expect(long, hasLength(1));
    expect(long.single.loserText, contains('the peer note'));
    await inspector.close();
    await bloc.close();
  });

  test('an element field typed on while a peer wrote it is told in the journal', () async {
    final tagged = await writeTaggedElement();
    final bloc = buildBloc();
    final inspector = buildInspector(bloc, fieldEditDebounce: const Duration(days: 1));
    await waitForState(bloc, (state) => state.taggedTargetCount == 1);
    final database = projectsManager.currentProject!.database;
    await projectsManager.elementsService
        .updateElement(
          database: database,
          elementId: tagged.elementId,
          subCategory: const Value('seed'),
        )
        .okOrFail;
    await bloc.reload({OcptBreakdownReloadScope.snapshot});

    inspector.add(
      OcptBreakdownElementFieldChangedEvent(
        elementId: tagged.elementId,
        field: OcptElementField.subCategory,
        rawValue: 'typed',
      ),
    );
    await waitForState(inspector, (state) => state.pendingElementFieldEdits.isNotEmpty);
    await peerWrites('elements', tagged.elementId, 'sub_category', 'subCategory', '1970s');
    await bloc.reload({OcptBreakdownReloadScope.snapshot});

    expect(await bloc.flushAllPendingWrites(), isTrue);

    final journal = await conflictsOf(OcptSyncConflictKind.fieldJournal);
    expect(journal, hasLength(1));
    expect(journal.single.loserText, contains('1970s'));
    await inspector.close();
    await bloc.close();
  });

  test('nothing is raised when nobody else wrote the project', () async {
    await writeScreenplay("INT. HOUSE - DAY\n\nAction one.\n");
    final bloc = buildBloc();
    final inspector = buildInspector(bloc, fieldEditDebounce: const Duration(days: 1));
    final loaded = await waitForState(bloc, (state) => state.scenes.isNotEmpty);
    final sceneId = loaded.scenes.single.id;

    for (final text in ['one', 'two', 'three']) {
      inspector.add(OcptBreakdownSceneNotesChangedEvent(sceneId: sceneId, rawValue: text));
      await waitForState(inspector, (state) => state.pendingSceneNotesEdits.values.contains(text));
      expect(await bloc.flushAllPendingWrites(), isTrue);
      await bloc.reload({OcptBreakdownReloadScope.snapshot});
    }

    expect(await conflictsOf(OcptSyncConflictKind.fieldOverwritten), isEmpty);
    expect(await conflictsOf(OcptSyncConflictKind.fieldJournal), isEmpty);
    await inspector.close();
    await bloc.close();
  });

  test('fifty peer writes while typing leave one conflict and every keystroke', () async {
    await writeScreenplay("INT. HOUSE - DAY\n\nAction one.\n");
    final bloc = buildBloc();
    final inspector = buildInspector(bloc, fieldEditDebounce: const Duration(days: 1));
    final loaded = await waitForState(bloc, (state) => state.scenes.isNotEmpty);
    final sceneId = loaded.scenes.single.id;
    final database = projectsManager.currentProject!.database;
    await projectsManager.breakdownService
        .updateSceneBreakdown(database: database, sceneId: sceneId, notes: const Value('seed'))
        .okOrFail;
    await bloc.reload({OcptBreakdownReloadScope.snapshot});
    final rowId = (await database.select(database.ocptSceneBreakdownsTable).getSingle()).id;

    var typed = '';
    for (var i = 0; i < 50; i++) {
      typed += 'k';
      inspector.add(OcptBreakdownSceneNotesChangedEvent(sceneId: sceneId, rawValue: typed));
      await peerWrites('scene_breakdowns', rowId, 'notes', 'notes', 'peer $i');
      await bloc.reload({OcptBreakdownReloadScope.snapshot});
    }
    await waitForState(inspector, (state) => state.pendingSceneNotesEdits.values.contains(typed));

    expect(await bloc.flushAllPendingWrites(), isTrue);

    final long = await conflictsOf(OcptSyncConflictKind.fieldOverwritten);
    expect(long, hasLength(1));
    expect(long.single.loserText, contains('peer 49'));
    expect((await readScenes()).single.notes, typed);
    await inspector.close();
    await bloc.close();
  });

  test('a flush that fails keeps the typed note pending', () async {
    await writeScreenplay("INT. HOUSE - DAY\n\nAction one.\n");
    final bloc = buildBloc();
    final inspector = buildInspector(bloc, fieldEditDebounce: const Duration(days: 1));
    final loaded = await waitForState(bloc, (state) => state.scenes.isNotEmpty);
    inspector.add(
      OcptBreakdownSceneNotesChangedEvent(sceneId: loaded.scenes.single.id, rawValue: 'typed'),
    );
    await waitForState(inspector, (state) => state.pendingSceneNotesEdits.isNotEmpty);
    final database = projectsManager.currentProject!.database;
    await database.customStatement('ALTER TABLE scene_breakdowns RENAME TO scene_breakdowns_gone');

    expect(await bloc.flushAllPendingWrites(), isFalse);
    expect(inspector.state.pendingSceneNotesEdits.values, contains('typed'));

    await database.customStatement('ALTER TABLE scene_breakdowns_gone RENAME TO scene_breakdowns');
    await inspector.close();
    await bloc.close();
  });

  test('a flush that failed half way does not write the keys before the failure again', () async {
    final tagged = await writeTaggedElement();
    final bloc = buildBloc();
    final inspector = buildInspector(bloc, fieldEditDebounce: const Duration(days: 1));
    final loaded = await waitForState(
      bloc,
      (state) => state.taggedTargetCount == 1 && state.scenes.isNotEmpty,
    );
    inspector
      ..add(
        OcptBreakdownElementFieldChangedEvent(
          elementId: tagged.elementId,
          field: OcptElementField.subCategory,
          rawValue: 'typed sub-category',
        ),
      )
      ..add(
        OcptBreakdownSceneNotesChangedEvent(
          sceneId: loaded.scenes.first.id,
          rawValue: 'typed notes',
        ),
      );
    await waitForState(
      inspector,
      (state) =>
          state.pendingElementFieldEdits.isNotEmpty && state.pendingSceneNotesEdits.isNotEmpty,
    );
    final database = projectsManager.currentProject!.database;
    await database.customStatement('ALTER TABLE scene_breakdowns RENAME TO scene_breakdowns_gone');

    expect(await bloc.flushAllPendingWrites(), isFalse);

    // The element landed; a peer then wrote it, and the table is back.
    await peerWrites('elements', tagged.elementId, 'sub_category', 'subCategory', 'the peer one');
    await database.customStatement('ALTER TABLE scene_breakdowns_gone RENAME TO scene_breakdowns');
    expect(await bloc.flushAllPendingWrites(), isTrue);

    final element = await (database.select(
      database.ocptElementsTable,
    )..where((table) => table.id.equals(tagged.elementId))).getSingle();
    expect(element.subCategory, 'the peer one', reason: 'written once, not again');
    await inspector.close();
    await bloc.close();
  });
}
