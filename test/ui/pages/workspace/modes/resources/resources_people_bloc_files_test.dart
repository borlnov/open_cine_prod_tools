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
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_document_spec.dart';
import 'package:open_cine_prod_tools/types/ocpt_owned_file_import_error.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_people_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_people_state.dart';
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

  /// The relay project the project is paired with, or null when it is not shared.
  String? pairedProjectId;

  /// Called as an asset is announced, right after its row was written.
  void Function()? onAnnounced;

  /// Answer [pairedProjectId].
  @override
  Future<String?> loadPairedProjectId(OcptProjectDatabase database) async => pairedProjectId;

  /// Record [assetId] instead of sending its files.
  @override
  Future<void> announceAssetAdded(String assetId) async {
    announcedIds.add(assetId);
    onAnnounced?.call();
  }
}

/// A projects manager whose open project a test can take from view, as a preview does.
class _HideableProjectsManager extends OcptProjectsManager {
  /// Whether no project is told as open.
  bool isHidden = false;

  /// Get the open project, unless it is hidden.
  @override
  OcptOpenProjectModel? get currentProject => isHidden ? null : super.currentProject;

  /// Class constructor
  _HideableProjectsManager({required super.propertiesManager, required super.appLanguageCode});
}

/// Run the tests of the files [OcptResourcesPeopleBloc] adds to a person.
void main() {
  late OcptPropertiesManager propertiesManager;
  late _HideableProjectsManager projectsManager;
  late Directory tempDir;
  late OcptResourcesBloc modeBloc;
  late OcptResourcesPeopleBloc peopleBloc;
  late _PickingFileSelectorManager selector;
  late _RecordingSyncManager syncManager;
  late FakeOwnedImageEncoder encoder;
  late String personId;

  setUpAll(() async {
    OcptGlobalManager.instance;
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    propertiesManager = OcptPropertiesManager();
    await propertiesManager.initLifeCycle();
  });

  /// Wait for the first state of the people bloc matching [predicate], the current one included.
  Future<OcptResourcesPeopleState> waitForPeople(
    bool Function(OcptResourcesPeopleState state) predicate,
  ) async => predicate(peopleBloc.state)
      ? peopleBloc.state
      : peopleBloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp("ocpt_resources_people_files_test_");
    projectsManager = _HideableProjectsManager(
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
    peopleBloc = OcptResourcesPeopleBloc(
      modeBloc: modeBloc,
      projectsManager: projectsManager,
      fileSelectorManager: selector,
      encoder: encoder,
      syncManager: syncManager,
    );
    await modeBloc.stream
        .firstWhere((state) => !state.isLoading)
        .timeout(const Duration(seconds: 5));
    peopleBloc.add(const OcptResourcesPersonCreationRequestedEvent());
    personId =
        (await modeBloc.stream
                .firstWhere((state) => state.selectedPerson != null)
                .timeout(const Duration(seconds: 5)))
            .selectedPersonId!;
  });

  tearDown(() async {
    projectsManager.isHidden = false;
    await peopleBloc.close();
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

  /// Ask for a photo of the person.
  void pickPhoto() => peopleBloc.add(
    OcptResourcesPersonPhotoPickRequestedEvent(personId: personId, fileTypeLabel: "Images"),
  );

  /// Ask for a release of the person.
  void pickDocument() => peopleBloc.add(
    OcptResourcesImageRightsDocumentPickRequestedEvent(
      personId: personId,
      fileTypeLabel: "Documents",
    ),
  );

  test("a photo shows it is being added, then is copied and announced", () async {
    final gate = Completer<void>();
    encoder.gate = gate;
    selector.pickedPath = fileOf("clara.jpg", testJpegBytes());

    pickPhoto();
    await waitForPeople((state) => state.importingPhotoPersonIds.contains(personId));
    expect(modeBloc.state.selectedPerson!.photo, isNull);
    gate.complete();
    await waitForPeople((state) => state.importingPhotoPersonIds.isEmpty);

    final photo = modeBloc.state.selectedPerson!.photo!;
    expect(photo.label, "clara.jpg");
    expect(File(photo.localPath).existsSync(), isTrue);
    expect(ownedFiles(), hasLength(2));
    expect(syncManager.announcedIds, [photo.id]);
    expect(peopleBloc.state.importError, isNull);
  });

  test("a release is copied as it is and announced", () async {
    selector.pickedPath = fileOf("release.pdf", [1, 2, 3]);

    pickDocument();
    await waitForPeople((state) => state.importingDocumentPersonIds.contains(personId));
    await waitForPeople((state) => state.importingDocumentPersonIds.isEmpty);

    final document = modeBloc.state.selectedPerson!.imageRightsDocument!;
    expect(document.label, "release.pdf");
    expect(File(document.localPath).readAsBytesSync(), [1, 2, 3]);
    expect(ownedFiles(), hasLength(1));
    expect(syncManager.announcedIds, [document.id]);
  });

  test("a photo read while the project is switched is not added, and told", () async {
    final gate = Completer<void>();
    encoder.gate = gate;
    selector.pickedPath = fileOf("clara.jpg", testJpegBytes());
    pickPhoto();
    await waitForPeople((state) => state.importingPhotoPersonIds.contains(personId));

    final other = await projectsManager.createProject(
      name: "Another Movie",
      filePath: p.join(tempDir.path, "other.ocpt"),
    );
    expect(other.status.isSuccess, isTrue);
    gate.complete();
    await waitForPeople((state) => state.importingPhotoPersonIds.isEmpty);

    expect(ownedFiles(), isEmpty);
    expect(peopleBloc.state.importError, OcptOwnedFileImportError.projectNotOpen);
  });

  test("a photo added as the project is left is not told as refused", () async {
    selector.pickedPath = fileOf("clara.jpg", testJpegBytes());
    syncManager.onAnnounced = () => projectsManager.isHidden = true;

    pickPhoto();
    await waitForPeople((state) => state.importingPhotoPersonIds.contains(personId));
    await waitForPeople((state) => state.importingPhotoPersonIds.isEmpty);

    expect(syncManager.announcedIds, hasLength(1));
    expect(peopleBloc.state.importError, isNull);
  });

  /// Expect the pick started by [pick] to tell [error], and nothing to be added.
  Future<void> expectRefusal(void Function() pick, OcptOwnedFileImportError error) async {
    pick();
    await waitForPeople((state) => state.importError == error);

    expect(peopleBloc.state.importingPhotoPersonIds, isEmpty);
    expect(peopleBloc.state.importingDocumentPersonIds, isEmpty);
    expect(modeBloc.state.selectedPerson!.photo, isNull);
    expect(modeBloc.state.selectedPerson!.imageRightsDocument, isNull);
    expect(ownedFiles(), isEmpty);
    expect(syncManager.announcedIds, isEmpty);

    peopleBloc.add(const OcptResourcesPersonFileImportErrorDismissedEvent());
    await waitForPeople((state) => state.importError == null);
  }

  test("a picture that cannot be read is told, and adds nothing", () async {
    selector.pickedPath = fileOf("broken.jpg", [1, 2, 3]);

    await expectRefusal(pickPhoto, OcptOwnedFileImportError.imageUnreadable);
  });

  test("a document over the limit is told, and adds nothing", () async {
    final file = File(p.join(tempDir.path, "big.pdf"))..createSync();
    file.openSync(mode: FileMode.write)
      ..truncateSync(ocptOwnedDocumentMaxBytes + 1)
      ..closeSync();
    selector.pickedPath = file.path;

    await expectRefusal(pickDocument, OcptOwnedFileImportError.documentTooLarge);
  });

  test("a document of another type is told, and adds nothing", () async {
    selector.pickedPath = fileOf("run.exe", [1, 2, 3]);

    await expectRefusal(pickDocument, OcptOwnedFileImportError.documentRefused);
  });

  test("a document that cannot be read is told, and adds nothing", () async {
    selector.pickedPath = p.join(tempDir.path, "absent.pdf");

    await expectRefusal(pickDocument, OcptOwnedFileImportError.documentUnreadable);
  });

  test("a cancelled dialog does nothing", () async {
    final states = <OcptResourcesPeopleState>[];
    final subscription = peopleBloc.stream.listen(states.add);

    pickPhoto();
    pickDocument();
    await pumpEventQueue(times: 50);

    expect(states, isEmpty);
    expect(ownedFiles(), isEmpty);
    await subscription.cancel();
  });

  test("says whether deleting a person reaches other devices", () async {
    expect(await peopleBloc.isProjectShared(), isFalse);

    syncManager.pairedProjectId = "project-1";

    expect(await peopleBloc.isProjectShared(), isTrue);
  });
}
