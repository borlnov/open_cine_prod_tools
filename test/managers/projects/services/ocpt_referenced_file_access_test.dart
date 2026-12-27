// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_people_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_referenced_file_access.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_candidates_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_image_files.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:path/path.dart' as p;

import '../../../file_access_test_doubles.dart';

/// The device reading.
const _deviceId = 'device-a';

/// The address of a file on a server, as a Windows device writes it.
const _uncPath = r'\\serveur\partage\photo.jpg';

/// Run the tests of [OcptReferencedFileAccess].
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late Directory tempDir;
  late String projectFilePath;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ocpt_file_access_');
    Directory(p.join(tempDir.path, 'project')).createSync();
    projectFilePath = p.join(tempDir.path, 'project', 'movie.ocpt');
  });

  tearDown(() => tempDir.delete(recursive: true));

  String fileAt(String relativePath) {
    final file = File(p.join(tempDir.path, relativePath));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync('x');

    return file.path;
  }

  OcptReferencedFileAccess access({bool isRestricted = true, String? author}) =>
      OcptReferencedFileAccess(
        projectFilePath: projectFilePath,
        deviceId: _deviceId,
        isRestricted: isRestricted,
        pathAuthors: {'one': ?author},
      );

  String followed(OcptReferencedFileAccess access, String path) =>
      access.localPathFor(assetId: 'one', path: path);

  test('a file the app owns is beside the project whoever wrote it', () {
    expect(
      followed(access(author: 'device-b'), 'assets/one/abc.jpg'),
      p.join(tempDir.path, 'project', 'assets', 'one', 'abc.jpg'),
    );
  });

  test('an address is followed for this device, unstamped, or an unshared project', () {
    final path = fileAt('outside/photo.jpg');

    expect(followed(access(author: _deviceId), path), path);
    expect(followed(access(), path), path);
    expect(followed(access(isRestricted: false, author: 'device-b'), path), path);
  });

  test('another device address outside the project folder is not followed', () {
    expect(followed(access(author: 'device-b'), fileAt('outside/photo.jpg')), '');
  });

  test('another device address inside the project folder is followed', () {
    final path = fileAt('project/inside/photo.jpg');

    expect(followed(access(author: 'device-b'), path), File(path).resolveSymbolicLinksSync());
  });

  test('a link or a parent step does not pass for the project folder', () {
    final outside = fileAt('outside/photo.jpg');
    Link(p.join(tempDir.path, 'project', 'link.jpg')).createSync(outside);

    expect(followed(access(author: 'device-b'), p.join(tempDir.path, 'project', 'link.jpg')), '');
    expect(
      followed(access(author: 'device-b'), '${tempDir.path}/project/../outside/photo.jpg'),
      '',
    );
  });

  test('an address of another system names nothing', () {
    expect(followed(access(isRestricted: false), _uncPath), '');
  });

  test('an address that is not followed is never asked of the disk', () async {
    final outside = fileAt('outside/photo.jpg');

    final asked = await recordFileAccess(() async {
      final localPath = followed(access(author: 'device-b'), outside);
      final unc = followed(access(author: 'device-b'), _uncPath);
      OcptAssetImageFiles.read(
        projectFilePath: projectFilePath,
        path: outside,
        imagePath: localPath,
      );
      OcptAssetImageFiles.read(projectFilePath: projectFilePath, path: _uncPath, imagePath: unc);
    });

    expect(asked.where((path) => path.contains('photo.jpg')), isEmpty);
  });

  test('a person photo another device named is read as a missing file', () async {
    final database = OcptProjectDatabase.memory();
    addTearDown(database.close);
    Future<String> device() async => _deviceId;
    final people = OcptPeopleService(
      logger: const SilentLogger(),
      deviceId: device,
      assetsService: OcptAssetsService(logger: const SilentLogger(), deviceId: device),
      roleCandidatesService: OcptRoleCandidatesService(
        logger: const SilentLogger(),
        deviceId: device,
      ),
    );
    final outside = fileAt('outside/photo.jpg');
    final personId = (await people.createPerson(database: database)).value!;
    await database
        .into(database.ocptSyncPairingsTable)
        .insert(
          OcptSyncPairingsTableCompanion.insert(projectId: 'p', relayBaseUrl: 'https://r.example/'),
        );
    await database
        .into(database.ocptAssetsTable)
        .insert(
          OcptAssetsTableCompanion.insert(
            id: 'one',
            kind: OcptAssetKind.personPhoto,
            path: outside,
            addedAt: DateTime.utc(2026),
            personId: Value(personId),
          ),
        );
    await database
        .into(database.ocptRowFieldVersionsTable)
        .insert(
          OcptRowFieldVersionsTableCompanion.insert(
            targetTableName: 'assets',
            rowId: 'one',
            columnName: 'path',
            version: 1,
            deviceId: 'device-b',
          ),
        );
    await (database.update(database.ocptPeopleTable)..where((table) => table.id.equals(personId)))
        .write(const OcptPeopleTableCompanion(photoAssetId: Value('one')));

    final loaded = (await people.loadPeople(
      database: database,
      projectFilePath: projectFilePath,
    )).value!;

    expect(loaded.single.photo!.localPath, '');
    expect(loaded.single.photo!.path, outside);
  });
}
