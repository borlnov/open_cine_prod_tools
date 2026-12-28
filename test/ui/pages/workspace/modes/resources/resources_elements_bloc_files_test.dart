// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_owned_file_import_error.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_elements_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_elements_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_event.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../../../on_set_photo_test_doubles.dart';

/// A router manager whose [pop] does nothing.
class _SilentRouterManager extends OcptRouterManager {
  /// Ignore the pop: this double navigates nowhere.
  @override
  void pop<Y extends Object?>([Y? result]) {}
}

/// A file selector manager answering each pick with [pickedPath], or as a cancelled dialog when it
/// is null.
class _PickingFileSelectorManager extends FileSelectorManager {
  /// The path the next pick answers with.
  String? pickedPath;

  /// Answer with [pickedPath] instead of opening the platform's dialog.
  @override
  Future<ResultWithBoolStatus<XFile>> openSelector({
    required List<String> allowedExtensions,
    required String label,
    bool strictOnExtensions = true,
  }) async {
    final path = pickedPath;

    return path == null
        ? const ResultWithBoolStatus(status: BoolResultStatus.error)
        : ResultWithBoolStatus(status: BoolResultStatus.success, value: XFile(path));
  }
}

/// A sync manager recording what is announced to it.
class _RecordingSyncManager extends Fake implements OcptSyncManager {
  /// The ids of the assets announced.
  final announcedIds = <String>[];

  /// Record [assetId] instead of sending its files.
  @override
  Future<void> announceAssetAdded(String assetId) async => announcedIds.add(assetId);
}

/// Run the tests of the files [OcptResourcesElementsBloc] adds to an element.
void main() {
  late OcptPropertiesManager propertiesManager;
  late OcptProjectsManager projectsManager;
  late Directory tempDir;
  late OcptResourcesBloc modeBloc;
  late OcptResourcesElementsBloc elementsBloc;
  late _PickingFileSelectorManager selector;
  late _RecordingSyncManager syncManager;
  late FakeOwnedImageEncoder encoder;
  late String elementId;

  setUpAll(() async {
    OcptGlobalManager.instance;
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  /// Wait for the first state of the elements bloc matching [predicate], the current one included.
  Future<OcptResourcesElementsState> waitForElements(
    bool Function(OcptResourcesElementsState state) predicate,
  ) async => predicate(elementsBloc.state)
      ? elementsBloc.state
      : elementsBloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp("ocpt_resources_elements_files_test_");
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

    selector = _PickingFileSelectorManager();
    syncManager = _RecordingSyncManager();
    encoder = FakeOwnedImageEncoder();
    modeBloc = OcptResourcesBloc(
      projectsManager: projectsManager,
      propertiesManager: propertiesManager,
      routerManager: _SilentRouterManager(),
      exportManager: OcptExportManager(fileSelectorManager: FileSelectorManager()),
    );
    elementsBloc = OcptResourcesElementsBloc(
      modeBloc: modeBloc,
      projectsManager: projectsManager,
      fileSelectorManager: selector,
      encoder: encoder,
      syncManager: syncManager,
    );
    await modeBloc.stream
        .firstWhere((state) => !state.isLoading)
        .timeout(const Duration(seconds: 5));
    elementsBloc.add(
      const OcptResourcesElementCreationRequestedEvent(category: OcptElementCategory.prop),
    );
    elementId =
        (await modeBloc.stream
                .firstWhere((state) => state.selectedElement != null)
                .timeout(const Duration(seconds: 5)))
            .selectedElementId!;
  });

  tearDown(() async {
    await elementsBloc.close();
    await modeBloc.close();
    await projectsManager.disposeLifeCycle();
    await tempDir.delete(recursive: true);
  });

  /// Write a file called [name] holding [bytes] outside the project, and return its path.
  String fileOf(String name, List<int> bytes) =>
      (File(p.join(tempDir.path, name))..writeAsBytesSync(bytes)).path;

  /// Get the files the app wrote beside the project.
  List<File> ownedFiles() {
    final directory = Directory(p.join(tempDir.path, "assets"));

    return directory.existsSync()
        ? directory.listSync(recursive: true).whereType<File>().toList()
        : const [];
  }

  /// Ask for a photo of the element.
  void pickPhoto() => elementsBloc.add(
    OcptResourcesElementPhotoPickRequestedEvent(elementId: elementId, fileTypeLabel: "Images"),
  );

  test("a photo shows it is being added, then is copied and announced", () async {
    final gate = Completer<void>();
    encoder.gate = gate;
    selector.pickedPath = fileOf("prop.jpg", testJpegBytes());

    pickPhoto();
    await waitForElements((state) => state.importingPhotoElementIds.contains(elementId));
    expect(modeBloc.state.selectedElement!.photo, isNull);
    gate.complete();
    await waitForElements((state) => state.importingPhotoElementIds.isEmpty);

    final photo = modeBloc.state.selectedElement!.photo!;
    expect(photo.label, "prop.jpg");
    expect(File(photo.localPath).existsSync(), isTrue);
    expect(ownedFiles(), hasLength(2));
    expect(syncManager.announcedIds, [photo.id]);
  });

  test("a photo read while the project is switched is written nowhere", () async {
    final gate = Completer<void>();
    encoder.gate = gate;
    selector.pickedPath = fileOf("front.jpg", testJpegBytes());
    pickPhoto();
    await waitForElements((state) => state.importingPhotoElementIds.contains(elementId));

    final other = await projectsManager.createProject(
      name: "Another Movie",
      filePath: p.join(tempDir.path, "other.ocpt"),
    );
    expect(other.status.isSuccess, isTrue);
    gate.complete();
    await waitForElements((state) => state.importingPhotoElementIds.isEmpty);

    expect(ownedFiles(), isEmpty);
    expect(syncManager.announcedIds, isEmpty);
    expect(elementsBloc.state.importError, OcptOwnedFileImportError.projectNotOpen);
    final database = projectsManager.currentProject!.database;
    expect(await database.select(database.ocptAssetsTable).get(), isEmpty);
  });

  test("a picture that cannot be read is told, and adds nothing", () async {
    selector.pickedPath = fileOf("broken.jpg", [1, 2, 3]);

    pickPhoto();
    await waitForElements((state) => state.importError == OcptOwnedFileImportError.imageUnreadable);

    expect(elementsBloc.state.importingPhotoElementIds, isEmpty);
    expect(modeBloc.state.selectedElement!.photo, isNull);
    expect(ownedFiles(), isEmpty);
    expect(syncManager.announcedIds, isEmpty);

    elementsBloc.add(const OcptResourcesElementFileImportErrorDismissedEvent());
    await waitForElements((state) => state.importError == null);
  });

  test("a picked photo of another type is told, and adds nothing", () async {
    selector.pickedPath = fileOf("photo.heic", testJpegBytes());

    pickPhoto();
    await waitForElements((state) => state.importError == OcptOwnedFileImportError.imageUnreadable);

    expect(modeBloc.state.selectedElement!.photo, isNull);
    expect(ownedFiles(), isEmpty);
  });
}
