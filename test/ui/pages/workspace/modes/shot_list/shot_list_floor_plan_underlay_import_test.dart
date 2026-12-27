// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_image_spec.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_column.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_floor_plan_sets_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../../../ocpt_result_expectations.dart';
import '../../../../../on_set_photo_test_doubles.dart';
import 'shot_list_floor_plan_sets_bloc_test_doubles.dart';
import 'shot_list_storyboard_bloc_test_doubles.dart' show RecordingSyncManager;

/// Run the tests of what importing an underlay writes, and leaves alone.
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

    tempDir = await Directory.systemTemp.createTemp("ocpt_shot_list_underlay_import_test_");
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
  OcptShotListBloc buildBloc() => OcptShotListBloc(
    projectsManager: projectsManager,
    propertiesManager: propertiesManager,
    routerManager: RecordingRouterManager(),
    exportManager: OcptExportManager(fileSelectorManager: FileSelectorManager()),
  );

  /// Builds the floor plan sets bloc of [modeBloc], picking underlays through
  /// [fileSelectorManager] — a cancelled dialog unless the test says otherwise, so no test ever
  /// reaches a native one.
  OcptShotListFloorPlanSetsBloc buildSets(
    OcptShotListBloc modeBloc, {
    FileSelectorManager? fileSelectorManager,
    OcptOwnedImageEncoder? encoder,
    OcptSyncManager? syncManager,
  }) => OcptShotListFloorPlanSetsBloc(
    modeBloc: modeBloc,
    projectsManager: projectsManager,
    fileSelectorManager: fileSelectorManager ?? StubFileSelectorManager(pickedPath: null),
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
  /// the mode bloc and the sets bloc, whose states change in an order a test must not depend on.
  Future<void> waitUntil(bool Function() isDone) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!isDone()) {
      if (DateTime.now().isAfter(deadline)) {
        throw TimeoutException("The awaited condition never held");
      }
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  /// Closes the sets bloc and the mode, in the order the widget tree does.
  Future<void> closeAll(OcptShotListFloorPlanSetsBloc sets, OcptShotListBloc mode) async {
    await sets.close();
    await mode.close();
  }

  /// Creates a set on the selected sequence through [sets] and returns its id, waiting for the
  /// mode to select it, which it does once it holds the set.
  Future<String> createCase(OcptShotListBloc bloc, OcptShotListFloorPlanSetsBloc sets) async {
    final epoch = bloc.state.selectionEpoch;
    sets.add(const OcptShotListSetCreationRequestedEvent());
    final created = await waitForState(bloc, (state) => state.selectionEpoch > epoch);
    return created.selectedSetId!;
  }

  /// Read every asset row of the open project, tombstones included.
  Future<List<OcptAssetRow>> readAssetRows() {
    final database = projectsManager.currentProject!.database;

    return database.select(database.ocptAssetsTable).get();
  }

  /// Mount both blocs on a set of their own, its underlay picked from [pickedPath] and reduced
  /// once [gate] lets it, and answer them with the set's id.
  Future<({OcptShotListBloc mode, OcptShotListFloorPlanSetsBloc sets, String setId})> mount({
    required String pickedPath,
    RecordingSyncManager? syncManager,
    Completer<void>? gate,
  }) async {
    await writeScreenplay(twoSceneText);
    final mode = buildBloc();
    final sets = buildSets(
      mode,
      fileSelectorManager: StubFileSelectorManager(pickedPath: pickedPath),
      syncManager: syncManager,
      encoder: FakeOwnedImageEncoder(gate: gate),
    );
    await waitForState(mode, (state) => !state.isLoading);

    return (mode: mode, sets: sets, setId: await createCase(mode, sets));
  }

  /// Ask [sets] to import an underlay onto the set [setId].
  void import(OcptShotListFloorPlanSetsBloc sets, String setId) => sets.add(
    OcptShotListFloorPlanUnderlayImportRequestedEvent(setId: setId, fileTypeLabel: "Images"),
  );

  test(
    "an underlay import keeps its own copy, sends it, and leaves the picked file alone",
    () async {
      final source = File(p.join(tempDir.path, "kitchen.png"));
      await source.writeAsBytes(testPngBytes());
      final syncManager = RecordingSyncManager();
      final mounted = await mount(pickedPath: source.path, syncManager: syncManager);

      import(mounted.sets, mounted.setId);
      await waitForState(mounted.mode, (state) => state.selectedSet!.underlayAssetId != null);
      await waitUntil(() => mounted.sets.state.importingUnderlaySetIds.isEmpty);

      final image = (await FakeOwnedImageEncoder().encodeFile(
        XFile(source.path),
        spec: OcptOwnedImageSpec.floorPlanUnderlay,
      ))!;
      final asset = (await readAssetRows()).single;
      expect(
        asset.path,
        ocptOwnedImageRelativePath(assetId: asset.id, contentDigest: asset.contentDigest!),
      );
      expect(asset.label, "kitchen.png");
      final projectPath = projectsManager.currentProject!.path;
      final imageBytes = await File(ocptAssetLocalPathOf(projectPath, asset.path)).readAsBytes();
      final thumbnailBytes = await File(
        ocptAssetLocalPathOf(projectPath, ocptOwnedImageThumbnailPathOf(asset.path)),
      ).readAsBytes();
      expect(asset.byteLength, imageBytes.length);
      expect(asset.contentDigest, sha256.convert(imageBytes).toString());
      expect(asset.thumbnailDigest, sha256.convert(thumbnailBytes).toString());
      expect(asset.contentDigest, image.contentDigest);
      expect(asset.thumbnailDigest, image.thumbnailDigest);
      expect(await source.readAsBytes(), testPngBytes());
      expect(syncManager.announcedIds, [asset.id]);
      expect(syncManager.localChanges, isEmpty);

      await closeAll(mounted.sets, mounted.mode);
    },
  );

  test("a project closed while an underlay is reduced is written nothing", () async {
    final gate = Completer<void>();
    final syncManager = RecordingSyncManager();
    final mounted = await mount(pickedPath: "/plans/a.png", syncManager: syncManager, gate: gate);
    final projectPath = projectsManager.currentProject!.path;

    import(mounted.sets, mounted.setId);
    await waitUntil(() => mounted.sets.state.importingUnderlaySetIds.isNotEmpty);
    await projectsManager.closeCurrentProject().okOrFail;
    gate.complete();
    await waitUntil(() => mounted.sets.state.importingUnderlaySetIds.isEmpty);

    expect(mounted.sets.state.hasWriteError, isFalse);
    expect(syncManager.announcedIds, isEmpty);
    expect(Directory(p.join(p.dirname(projectPath), "assets")).existsSync(), isFalse);

    await closeAll(mounted.sets, mounted.mode);
  });

  test("a set deleted while its underlay is reduced is written nothing", () async {
    final gate = Completer<void>();
    final syncManager = RecordingSyncManager();
    final mounted = await mount(pickedPath: "/plans/a.png", syncManager: syncManager, gate: gate);
    final project = projectsManager.currentProject!;

    import(mounted.sets, mounted.setId);
    await waitUntil(() => mounted.sets.state.importingUnderlaySetIds.isNotEmpty);
    await projectsManager.locationsService
        .deleteSet(database: project.database, setId: mounted.setId)
        .okOrFail;
    gate.complete();
    await waitUntil(() => mounted.sets.state.importingUnderlaySetIds.isEmpty);

    expect(mounted.sets.state.hasWriteError, isFalse);
    expect(await readAssetRows(), isEmpty);
    final plans = await project.database.select(project.database.ocptFloorPlanSetsTable).get();
    expect(plans.where((row) => !row.isDeleted), isEmpty);
    expect(Directory(p.join(p.dirname(project.path), "assets")).existsSync(), isFalse);
    expect(syncManager.announcedIds, isEmpty);

    await closeAll(mounted.sets, mounted.mode);
  });

  test("an underlay landing once the mode was left tells the other modes to read again", () async {
    final gate = Completer<void>();
    final syncManager = RecordingSyncManager();
    final mounted = await mount(pickedPath: "/plans/a.png", syncManager: syncManager, gate: gate);

    import(mounted.sets, mounted.setId);
    await waitUntil(() => mounted.sets.state.importingUnderlaySetIds.isNotEmpty);
    await closeAll(mounted.sets, mounted.mode);
    gate.complete();
    await waitUntil(() => syncManager.localChanges.isNotEmpty);

    expect(await readAssetRows(), hasLength(1));
    expect(syncManager.localChanges.single.tableNames, {"assets", "floor_plan_sets"});
  });
}
