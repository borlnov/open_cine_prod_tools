// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_package_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_page_format.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_package_status.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

/// Run the tests of what [OcptProjectPackageService] does with a row, or a manifest, naming a file
/// outside the folders it may name.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  const service = OcptProjectPackageService(logger: SilentLogger());

  late Directory workspace;
  late String projectPath;
  late String packagePath;
  late OcptProjectDatabase database;

  /// Write [contents] to a file called [name] in the workspace, and return its absolute path.
  String writeReferencedFile(String name, String contents) {
    final file = File(p.join(workspace.path, "files", name))..createSync(recursive: true);
    file.writeAsStringSync(contents);
    return file.path;
  }

  setUp(() async {
    workspace = Directory.systemTemp.createTempSync("ocpt_package_hostile_");
    projectPath = p.join(workspace.path, "work", "project.ocpt");
    packagePath = p.join(workspace.path, "sent", "Les Vagues.ocptz");
    Directory(p.dirname(projectPath)).createSync();

    database = OcptProjectDatabase(File(projectPath));
    await database
        .into(database.ocptProjectInfoTable)
        .insert(
          OcptProjectInfoTableCompanion.insert(
            name: "Les Vagues",
            createdAt: DateTime.utc(2026),
            appVersionAtCreation: "0.1.0",
            pageFormat: OcptPageFormat.a4,
          ),
        );
  });

  tearDown(() async {
    await database.close();
    workspace.deleteSync(recursive: true);
  });

  /// Add an asset row referencing [path].
  Future<void> addAsset({required String id, required String path}) => database
      .into(database.ocptAssetsTable)
      .insert(
        OcptAssetsTableCompanion.insert(
          id: id,
          kind: OcptAssetKind.locationPhoto,
          path: path,
          addedAt: DateTime.utc(2026, 2, 2),
        ),
      );

  /// Write the package of the project.
  Future<OcptProjectPackageStatus> export() async => (await service.writePackage(
    deviceId: 'test-device',
    projectFilePath: projectPath,
    packageFilePath: packagePath,
    projectName: "Les Vagues",
    appVersion: "0.1.0",
    exportedAt: DateTime.utc(2026, 8, 19),
    joinedProjects: const OcptJoinedProjects([]),
  )).status;

  /// Get every entry name the package holds.
  Set<String> packagedEntries() =>
      ZipDecoder().decodeStream(InputFileStream(packagePath)).files.map((f) => f.name).toSet();

  test("sends nothing of it, and keeps the package importable", () async {
    File(p.join(workspace.path, "secret.txt")).writeAsStringSync("my secret");
    await addAsset(id: "asset-h1", path: "../secret.txt");
    await addAsset(id: "../../climbing", path: writeReferencedFile("climbing.jpg", "c"));
    await addAsset(id: "asset-good", path: writeReferencedFile("headshot.jpg", "photo"));

    final exported = await service.writePackage(
      deviceId: 'test-device',
      projectFilePath: projectPath,
      packageFilePath: packagePath,
      projectName: "Les Vagues",
      appVersion: "0.1.0",
      exportedAt: DateTime.utc(2026, 8, 19),
      joinedProjects: const OcptJoinedProjects([]),
    );

    expect(exported.status, OcptProjectPackageStatus.ok);
    expect(
      exported.value!.skippedAssets.map((asset) => asset.assetId),
      unorderedEquals(["asset-h1", "../../climbing"]),
    );
    expect(packagedEntries(), {"manifest.json", "project.ocpt", "assets/asset-good/headshot.jpg"});
    final imported = await service.readPackage(
      packageFilePath: packagePath,
      parentDirectoryPath: p.join(workspace.path, "imports"),
    );
    expect(imported.status, OcptProjectPackageStatus.ok);
  });

  test("is not pointed outside the imported folder by a manifest", () async {
    await addAsset(id: "asset-1", path: writeReferencedFile("headshot.jpg", "photo"));
    await export();
    final archive = ZipDecoder().decodeStream(InputFileStream(packagePath));
    final tamperedPath = p.join(workspace.path, "tampered.ocptz");
    final encoder = ZipFileEncoder()..create(tamperedPath);
    for (final entry in archive.files.where((entry) => entry.isFile)) {
      var bytes = entry.readBytes()!;
      if (entry.name == "manifest.json") {
        final manifest = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        (manifest["assets"] as List<dynamic>).cast<Map<String, dynamic>>().single["entry"] =
            "../../secret.txt";
        bytes = utf8.encode(jsonEncode(manifest));
      }
      encoder.addArchiveFile(ArchiveFile.bytes(entry.name, bytes));
    }
    await encoder.close();

    final imported = await service.readPackage(
      packageFilePath: tamperedPath,
      parentDirectoryPath: p.join(workspace.path, "imports"),
    );

    expect(imported.status, OcptProjectPackageStatus.ok);
    final unpacked = sqlite3.open(imported.value!.projectFilePath, mode: OpenMode.readOnly);
    addTearDown(unpacked.dispose);
    final path = unpacked.select("SELECT path FROM assets").single["path"] as String;
    expect(path, isNot(contains("secret.txt")));
  });
}
