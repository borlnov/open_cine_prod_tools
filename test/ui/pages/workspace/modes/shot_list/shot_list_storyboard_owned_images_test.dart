// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_list_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_storyboard_service.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_column.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_storyboard_annotation_tool.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_storyboard_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../../../ocpt_result_expectations.dart';
import '../../../../../on_set_photo_test_doubles.dart';
import 'shot_list_storyboard_bloc_test_doubles.dart';

/// Run the tests of what importing a picture onto the storyboard writes, and leaves alone.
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

    tempDir = await Directory.systemTemp.createTemp("ocpt_shot_list_storyboard_bloc_test_");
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

  /// Builds the mode bloc wired to the test project.
  OcptShotListBloc buildBloc({
    OcptStoryboardService? storyboardService,
    OcptShotListService? shotListService,
  }) => OcptShotListBloc(
    projectsManager: projectsManager,
    storyboardService: storyboardService,
    shotListService: shotListService,
    propertiesManager: propertiesManager,
    routerManager: RecordingRouterManager(),
    exportManager: OcptExportManager(fileSelectorManager: FileSelectorManager()),
  );

  /// Builds the storyboard bloc of [modeBloc], picking frames through [fileSelectorManager] — a
  /// cancelled dialog unless the test says otherwise, so no test ever reaches a native one.
  OcptShotListStoryboardBloc buildBoard(
    OcptShotListBloc modeBloc, {
    FileSelectorManager? fileSelectorManager,
    OcptStoryboardService? storyboardService,
    Duration fieldEditDebounce = const Duration(milliseconds: 30),
    OcptOwnedImageEncoder? encoder,
    OcptSyncManager? syncManager,
  }) => OcptShotListStoryboardBloc(
    modeBloc: modeBloc,
    projectsManager: projectsManager,
    storyboardService: storyboardService,
    fileSelectorManager: fileSelectorManager ?? StubFileSelectorManager(pickedPath: null),
    fieldEditDebounce: fieldEditDebounce,
    encoder: encoder,
    syncManager: syncManager,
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

  /// Waits until [isDone] holds, looking again every few milliseconds: for a condition that spans
  /// the mode bloc and the storyboard bloc, whose states change in an order a test must not depend
  /// on.
  Future<void> waitUntil(bool Function() isDone) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!isDone()) {
      if (DateTime.now().isAfter(deadline)) {
        throw TimeoutException("The awaited condition never held");
      }
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  /// Creates a shot in the first scene of [twoSceneText] and returns its id, waiting for the
  /// selection the creation event always makes.
  Future<String> createShot(OcptShotListBloc bloc) async {
    bloc.add(const OcptShotListShotCreationRequestedEvent());
    final created = await waitForState(bloc, (state) => state.totalShotCount == 1);
    return created.selectedShotId!;
  }

  /// Mounts both blocs on [twoSceneText] with one shot, and imports one panel onto it (selecting
  /// it, per the import handler), answering the blocs and the ids.
  Future<({OcptShotListBloc mode, OcptShotListStoryboardBloc board, String shotId, String panelId})>
  mountWithAPanel({
    Duration fieldEditDebounce = const Duration(milliseconds: 30),
    OcptStoryboardService? storyboardService,
    OcptShotListService? shotListService,
  }) async {
    await writeScreenplay(twoSceneText);
    final mode = buildBloc(storyboardService: storyboardService, shotListService: shotListService);
    final board = buildBoard(
      mode,
      storyboardService: storyboardService,
      fileSelectorManager: StubFileSelectorManager(pickedPath: "/frames/a.png"),
      fieldEditDebounce: fieldEditDebounce,
    );
    await waitForState(mode, (state) => !state.isLoading);
    final shotId = await createShot(mode);

    board.add(OcptShotListPanelImportRequestedEvent(shotId: shotId, fileTypeLabel: "Images"));
    await waitUntil(
      () => mode.state.panelsOfShot(shotId).length == 1 && board.state.selectedPanelId != null,
    );

    return (
      mode: mode,
      board: board,
      shotId: shotId,
      panelId: mode.state.panelsOfShot(shotId).single.id,
    );
  }

  /// Closes the board and the mode, in the order the widget tree does.
  Future<void> closeAll(OcptShotListStoryboardBloc board, OcptShotListBloc mode) async {
    await board.close();
    await mode.close();
  }

  /// Read every asset row of the open project, tombstones included.
  Future<List<OcptAssetRow>> readAssetRows() {
    final database = projectsManager.currentProject!.database;

    return database.select(database.ocptAssetsTable).get();
  }

  test("an import keeps its own copy, sends it, and leaves the picked file alone", () async {
    await writeScreenplay(twoSceneText);
    final source = File(p.join(tempDir.path, "drawing.png"));
    await source.writeAsBytes(testPngBytes());
    final syncManager = RecordingSyncManager();
    final mode = buildBloc();
    final board = buildBoard(
      mode,
      fileSelectorManager: StubFileSelectorManager(pickedPath: source.path),
      syncManager: syncManager,
    );
    await waitForState(mode, (state) => !state.isLoading);
    final shotId = await createShot(mode);

    board.add(OcptShotListPanelImportRequestedEvent(shotId: shotId, fileTypeLabel: "Images"));
    await waitUntil(() => board.state.selectedPanelId != null);

    final asset = (await readAssetRows()).single;
    expect(
      asset.path,
      ocptOwnedImageRelativePath(assetId: asset.id, contentDigest: asset.contentDigest!),
    );
    expect(asset.label, "drawing.png");
    final projectPath = projectsManager.currentProject!.path;
    expect(File(ocptAssetLocalPathOf(projectPath, asset.path)).existsSync(), isTrue);
    expect(
      File(ocptAssetLocalPathOf(projectPath, ocptOwnedImageThumbnailPathOf(asset.path)))
          .existsSync(),
      isTrue,
    );
    expect(await source.readAsBytes(), testPngBytes());
    expect(syncManager.announcedIds, [asset.id]);

    await closeAll(board, mode);
  });

  test("a picture that cannot be read writes nothing, and says so each time", () async {
    await writeScreenplay(twoSceneText);
    final mode = buildBloc();
    final board = buildBoard(
      mode,
      fileSelectorManager: StubFileSelectorManager(
        pickedPath: "/frames/broken.png",
        pickedBytes: Uint8List.fromList([1, 2, 3]),
      ),
    );
    await waitForState(mode, (state) => !state.isLoading);
    final shotId = await createShot(mode);

    for (var round = 0; round < 2; round++) {
      board.add(OcptShotListPanelImportRequestedEvent(shotId: shotId, fileTypeLabel: "Images"));
      await waitUntil(() => board.state.hasUnreadableImageError);
      await waitUntil(() => board.state.importingShotIds.isEmpty);

      expect(mode.state.panelsOfShot(shotId), isEmpty);
      expect(await readAssetRows(), isEmpty);

      board.add(const OcptShotListStoryboardImageErrorDismissedEvent());
      await waitUntil(() => !board.state.hasUnreadableImageError);
    }

    await closeAll(board, mode);
  });

  test("a shot is told as importing while its picture is reduced, and takes one import", () async {
    await writeScreenplay(twoSceneText);
    final gate = Completer<void>();
    final mode = buildBloc();
    final board = buildBoard(
      mode,
      fileSelectorManager: StubFileSelectorManager(pickedPath: "/frames/a.png"),
      encoder: FakeOwnedImageEncoder(gate: gate),
    );
    await waitForState(mode, (state) => !state.isLoading);
    final shotId = await createShot(mode);

    board.add(OcptShotListPanelImportRequestedEvent(shotId: shotId, fileTypeLabel: "Images"));
    await waitUntil(() => board.state.importingShotIds.contains(shotId));
    board.add(OcptShotListPanelImportRequestedEvent(shotId: shotId, fileTypeLabel: "Images"));
    await pumpEventQueue();
    expect(mode.state.panelsOfShot(shotId), isEmpty);

    gate.complete();
    await waitUntil(() => board.state.importingShotIds.isEmpty);

    expect(mode.state.panelsOfShot(shotId), hasLength(1));
    expect(await readAssetRows(), hasLength(1));

    await closeAll(board, mode);
  });

  test("a project closed while its picture is reduced is written nothing", () async {
    await writeScreenplay(twoSceneText);
    final gate = Completer<void>();
    final syncManager = RecordingSyncManager();
    final mode = buildBloc();
    final board = buildBoard(
      mode,
      fileSelectorManager: StubFileSelectorManager(pickedPath: "/frames/a.png"),
      encoder: FakeOwnedImageEncoder(gate: gate),
      syncManager: syncManager,
    );
    await waitForState(mode, (state) => !state.isLoading);
    final shotId = await createShot(mode);
    final projectPath = projectsManager.currentProject!.path;

    board.add(OcptShotListPanelImportRequestedEvent(shotId: shotId, fileTypeLabel: "Images"));
    await waitUntil(() => board.state.importingShotIds.contains(shotId));
    await projectsManager.closeCurrentProject().okOrFail;
    gate.complete();
    await waitUntil(() => board.state.importingShotIds.isEmpty);

    expect(syncManager.announcedIds, isEmpty);
    expect(Directory(p.join(p.dirname(projectPath), "assets")).existsSync(), isFalse);
    expect(board.state.hasWriteError, isFalse);
    await projectsManager.openProject(filePath: projectPath).okOrFail;
    final database = projectsManager.currentProject!.database;
    expect(await database.select(database.ocptStoryboardPanelsTable).get(), isEmpty);

    await closeAll(board, mode);
  });

  /// Read the panels of shot [shotId] straight from the project.
  Future<List<OcptStoryboardPanelRow>> readPanelRows(String shotId) async {
    final database = projectsManager.currentProject!.database;
    final rows = await database.select(database.ocptStoryboardPanelsTable).get();

    return [
      for (final row in rows)
        if (row.shotId == shotId && !row.isDeleted) row,
    ];
  }

  test("an import whose files cannot be written leaves no panel", () async {
    await writeScreenplay(twoSceneText);
    final projectPath = projectsManager.currentProject!.path;
    // A file where the folder of the owned images goes.
    await File(p.join(p.dirname(projectPath), "assets")).writeAsString("");
    final mode = buildBloc();
    final board = buildBoard(
      mode,
      fileSelectorManager: StubFileSelectorManager(pickedPath: "/frames/a.png"),
    );
    await waitForState(mode, (state) => !state.isLoading);
    final shotId = await createShot(mode);

    board.add(OcptShotListPanelImportRequestedEvent(shotId: shotId, fileTypeLabel: "Images"));
    await waitUntil(() => board.state.hasWriteError);
    await waitUntil(() => board.state.importingShotIds.isEmpty);

    expect(await readPanelRows(shotId), isEmpty);
    expect(await readAssetRows(), isEmpty);

    await closeAll(board, mode);
  });

  test("a finished import leaves alone what was selected meanwhile", () async {
    final mounted = await mountWithAPanel();
    final mode = mounted.mode;
    await mounted.board.close();
    final gate = Completer<void>();
    final board = buildBoard(
      mode,
      fileSelectorManager: StubFileSelectorManager(pickedPath: "/frames/a.png"),
      encoder: FakeOwnedImageEncoder(gate: gate),
    );

    board.add(
      OcptShotListPanelImportRequestedEvent(shotId: mounted.shotId, fileTypeLabel: "Images"),
    );
    await waitUntil(() => board.state.importingShotIds.isNotEmpty);
    board.add(OcptShotListPanelSelectedEvent(panelId: mounted.panelId));
    board.add(
      const OcptShotListAnnotationToolSelectedEvent(tool: OcptStoryboardAnnotationTool.label),
    );
    await waitUntil(() => board.state.activeAnnotationTool != null);
    gate.complete();
    await waitUntil(() => board.state.importingShotIds.isEmpty);
    await pumpEventQueue();

    expect(mode.state.panelsOfShot(mounted.shotId), hasLength(2));
    expect(board.state.selectedPanelId, mounted.panelId);
    expect(board.state.activeAnnotationTool, OcptStoryboardAnnotationTool.label);

    await closeAll(board, mode);
  });

  test("a shot deleted while its picture is reduced is written nothing", () async {
    await writeScreenplay(twoSceneText);
    final gate = Completer<void>();
    final syncManager = RecordingSyncManager();
    final mode = buildBloc();
    final board = buildBoard(
      mode,
      fileSelectorManager: StubFileSelectorManager(pickedPath: "/frames/a.png"),
      encoder: FakeOwnedImageEncoder(gate: gate),
      syncManager: syncManager,
    );
    await waitForState(mode, (state) => !state.isLoading);
    final shotId = await createShot(mode);
    final projectPath = projectsManager.currentProject!.path;

    board.add(OcptShotListPanelImportRequestedEvent(shotId: shotId, fileTypeLabel: "Images"));
    await waitUntil(() => board.state.importingShotIds.isNotEmpty);
    mode.add(OcptShotListShotDeletionRequestedEvent(shotId: shotId));
    await waitUntil(() => mode.state.totalShotCount == 0);
    gate.complete();
    await waitUntil(() => board.state.importingShotIds.isEmpty);

    expect(board.state.hasWriteError, isFalse);
    expect(await readPanelRows(shotId), isEmpty);
    expect(await readAssetRows(), isEmpty);
    expect(Directory(p.join(p.dirname(projectPath), "assets")).existsSync(), isFalse);
    expect(syncManager.announcedIds, isEmpty);

    await closeAll(board, mode);
  });

  test("an import landing once the mode was left tells the other modes to read again", () async {
    await writeScreenplay(twoSceneText);
    final gate = Completer<void>();
    final syncManager = RecordingSyncManager();
    final mode = buildBloc();
    final board = buildBoard(
      mode,
      fileSelectorManager: StubFileSelectorManager(pickedPath: "/frames/a.png"),
      encoder: FakeOwnedImageEncoder(gate: gate),
      syncManager: syncManager,
    );
    await waitForState(mode, (state) => !state.isLoading);
    final shotId = await createShot(mode);

    board.add(OcptShotListPanelImportRequestedEvent(shotId: shotId, fileTypeLabel: "Images"));
    await waitUntil(() => board.state.importingShotIds.isNotEmpty);
    await closeAll(board, mode);
    gate.complete();
    await waitUntil(() => syncManager.localChanges.isNotEmpty);

    expect(await readPanelRows(shotId), hasLength(1));
    expect(syncManager.localChanges.single.tableNames, {"assets", "storyboard_panels"});
  });

  test("an import the open mode reads announces no change of its own", () async {
    await writeScreenplay(twoSceneText);
    final syncManager = RecordingSyncManager();
    final mode = buildBloc();
    final board = buildBoard(
      mode,
      fileSelectorManager: StubFileSelectorManager(pickedPath: "/frames/a.png"),
      syncManager: syncManager,
    );
    await waitForState(mode, (state) => !state.isLoading);
    final shotId = await createShot(mode);

    board.add(OcptShotListPanelImportRequestedEvent(shotId: shotId, fileTypeLabel: "Images"));
    await waitUntil(() => board.state.selectedPanelId != null);
    await pumpEventQueue();

    expect(syncManager.localChanges, isEmpty);

    await closeAll(board, mode);
  });

  test("a replacement that cannot be read keeps the image there was", () async {
    final mounted = await mountWithAPanel();
    final mode = mounted.mode;
    await mounted.board.close();
    final board = buildBoard(
      mode,
      fileSelectorManager: StubFileSelectorManager(
        pickedPath: "/frames/broken.png",
        pickedBytes: Uint8List.fromList([1, 2, 3]),
      ),
    );
    final before = (await readAssetRows()).single;

    board.add(
      OcptShotListPanelReplaceRequestedEvent(panelId: mounted.panelId, fileTypeLabel: "Images"),
    );
    await waitUntil(() => board.state.hasUnreadableImageError);
    await pumpEventQueue();

    expect(await readAssetRows(), [before]);
    expect((await readPanelRows(mounted.shotId)).single.imageAssetId, before.id);

    await closeAll(board, mode);
  });

  test("a replacement over an image another device changed meanwhile says so", () async {
    final mounted = await mountWithAPanel();
    final mode = mounted.mode;
    await mounted.board.close();
    final gate = Completer<void>();
    final board = buildBoard(
      mode,
      fileSelectorManager: StubFileSelectorManager(pickedPath: "/frames/a.png"),
      encoder: FakeOwnedImageEncoder(gate: gate),
    );
    final database = projectsManager.currentProject!.database;

    board.add(
      OcptShotListPanelReplaceRequestedEvent(panelId: mounted.panelId, fileTypeLabel: "Images"),
    );
    await waitUntil(() => board.state.replacingPanelIds.isNotEmpty);
    // A peer takes the image off the panel, which the mode has not read.
    await database.customStatement(
      "UPDATE storyboard_panels SET image_asset_id = NULL WHERE id = ?",
      [mounted.panelId],
    );
    await database.customStatement(
      "INSERT OR REPLACE INTO row_field_versions "
      "(table_name, row_id, column_name, version, device_id) VALUES (?, ?, ?, ?, ?)",
      ["storyboard_panels", mounted.panelId, "imageAssetId", 1 << 50, "peer"],
    );
    gate.complete();
    await waitUntil(() => board.state.replacingPanelIds.isEmpty);

    final conflicts = await database.select(database.ocptSyncConflictsTable).get();
    expect(conflicts.map((row) => row.columnName), ["imageAssetId"]);

    await closeAll(board, mode);
  });
}
