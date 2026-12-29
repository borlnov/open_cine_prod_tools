// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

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
import 'package:path/path.dart' as p;

import '../../../file_access_test_doubles.dart';

/// The device packaging.
const _deviceId = 'device-a';

/// Run the tests of which referenced files [OcptProjectPackageService] takes.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  const service = OcptProjectPackageService(logger: SilentLogger());

  late Directory workspace;
  late String projectPath;
  late String packagePath;
  late OcptProjectDatabase database;

  /// Write a file at [relativePath] of the workspace and answer its absolute path.
  String writeFile(String relativePath) {
    final file = File(p.join(workspace.path, relativePath))..createSync(recursive: true);
    file.writeAsStringSync(relativePath);
    return file.path;
  }

  /// Add an asset row referencing [path], written by [author] when a device is given.
  Future<void> addAsset(String id, String path, {String? author}) async {
    await database
        .into(database.ocptAssetsTable)
        .insert(
          OcptAssetsTableCompanion.insert(
            id: id,
            kind: OcptAssetKind.document,
            path: path,
            addedAt: DateTime.utc(2026, 2, 2),
          ),
        );
    if (author != null) {
      await database
          .into(database.ocptRowFieldVersionsTable)
          .insert(
            OcptRowFieldVersionsTableCompanion.insert(
              targetTableName: 'assets',
              rowId: id,
              columnName: 'path',
              version: 1,
              deviceId: author,
            ),
          );
    }
  }

  /// Pair the project to a relay.
  Future<void> pair() => database
      .into(database.ocptSyncPairingsTable)
      .insert(
        OcptSyncPairingsTableCompanion.insert(projectId: 'p', relayBaseUrl: 'https://r.example/'),
      );

  setUp(() async {
    workspace = Directory.systemTemp.createTempSync("ocpt_package_addresses_");
    projectPath = p.join(workspace.path, "work", "project.ocpt");
    packagePath = p.join(workspace.path, "sent", "project.ocptz");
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
    await addAsset('a-own', writeFile('files/own.pdf'), author: _deviceId);
    await addAsset('b-nobody', writeFile('files/nobody.pdf'));
    await addAsset('c-foreign', writeFile('files/foreign.pdf'), author: 'device-b');
    await addAsset('d-inside', writeFile('work/assets/d-inside/inside.pdf'), author: 'device-b');
  });

  tearDown(() async {
    await database.close();
    workspace.deleteSync(recursive: true);
  });

  /// Write the package and answer the names of the files it holds.
  Future<Set<String>> export({bool restrictsAddresses = false}) async {
    await service.writePackage(
      projectFilePath: projectPath,
      packageFilePath: packagePath,
      projectName: "Les Vagues",
      appVersion: "0.1.0",
      exportedAt: DateTime.utc(2026),
      deviceId: _deviceId,
      restrictsAddresses: restrictsAddresses,
      joinedProjects: const OcptJoinedProjects([]),
    );

    return ZipDecoder()
        .decodeStream(InputFileStream(packagePath))
        .files
        .map((file) => p.url.basename(file.name))
        .where((name) => name.endsWith('.pdf'))
        .toSet();
  }

  test("a package of an unshared project takes every referenced file", () async {
    expect(await export(), {'own.pdf', 'nobody.pdf', 'foreign.pdf', 'inside.pdf'});
  });

  test("a package of a shared project leaves out another device's outside file", () async {
    await pair();

    expect(await export(), {'own.pdf', 'nobody.pdf', 'inside.pdf'});
  });

  test("a project whose sharing stopped is still treated as shared", () async {
    await database
        .into(database.ocptSyncRelayCursorsTable)
        .insert(OcptSyncRelayCursorsTableCompanion.insert(relayId: 'https://r.example/'));

    expect(await export(), {'own.pdf', 'nobody.pdf', 'inside.pdf'});
  });

  test("a copy sent to others leaves it out, paired or not", () async {
    expect(await export(restrictsAddresses: true), {'own.pdf', 'nobody.pdf', 'inside.pdf'});
  });

  test("a file not followed is reported missing without being asked of the disk", () async {
    await pair();
    await addAsset('e-server', r'\\serveur\partage\secret.pdf', author: 'device-b');

    late List<String> missing;
    final asked = await recordFileAccess(() async {
      final preflight = service.scanAssets(
        projectFilePath: projectPath,
        deviceId: _deviceId,
        joinedProjects: const OcptJoinedProjects([]),
      )!;
      missing = [for (final asset in preflight.missingAssets) asset.assetId];
    });

    expect(missing, ['c-foreign', 'e-server']);
    expect(asked.where((path) => path.contains('foreign.pdf')), isEmpty);
    expect(asked.where((path) => path.contains('secret.pdf')), isEmpty);
  });
}
