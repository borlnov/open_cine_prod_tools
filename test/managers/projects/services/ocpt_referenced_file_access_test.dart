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
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:path/path.dart' as p;

import '../../../file_access_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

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

  OcptReferencedFileAccess access({
    bool isRestricted = true,
    String? author,
    bool isJoined = false,
  }) => OcptReferencedFileAccess(
    projectFilePath: projectFilePath,
    deviceId: _deviceId,
    isRestricted: isRestricted,
    pathAuthors: {'one': ?author},
    isJoined: isJoined,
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

  test("another device address inside the asset's own folder is followed", () {
    final path = fileAt('project/assets/one/photo.jpg');

    expect(followed(access(author: 'device-b'), path), File(path).resolveSymbolicLinksSync());
  });

  test('the project folder is not enough, whether another wrote it or the project is joined', () {
    for (final path in [fileAt('project/inside/photo.jpg'), fileAt('project/assets/two/a.jpg')]) {
      expect(followed(access(author: 'device-b'), path), '');
      expect(followed(access(author: _deviceId, isJoined: true), path), '');
    }
  });

  test('a row whose id names no folder has no address followed', () {
    final joined = access(isJoined: true);

    expect(joined.localPathFor(assetId: '..', path: fileAt('project/photo.jpg')), '');
  });

  test('a joined project follows no address outside its folders, whoever wrote it', () {
    final path = fileAt('outside/photo.jpg');

    for (final author in [null, _deviceId, 'device-b']) {
      for (final isRestricted in [true, false]) {
        final joined = access(isRestricted: isRestricted, author: author, isJoined: true);
        expect(followed(joined, path), '');
      }
    }
  });

  test("a joined project follows what lies in the asset's folder, and its own files", () {
    final joined = access(author: _deviceId, isJoined: true);
    final inside = fileAt('project/assets/one/photo.jpg');

    expect(followed(joined, inside), File(inside).resolveSymbolicLinksSync());
    expect(
      followed(joined, 'assets/one/abc.jpg'),
      p.join(tempDir.path, 'project', 'assets', 'one', 'abc.jpg'),
    );
  });

  test("a link or a parent step does not pass for the asset's folder", () {
    final outside = fileAt('outside/photo.jpg');
    final folder = p.join(tempDir.path, 'project', 'assets', 'one');
    Directory(folder).createSync(recursive: true);
    Link(p.join(folder, 'link.jpg')).createSync(outside);

    expect(followed(access(author: 'device-b'), p.join(folder, 'link.jpg')), '');
    expect(followed(access(author: 'device-b'), '$folder/../../../outside/photo.jpg'), '');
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

  group('what says a project was joined', () {
    late OcptProjectDatabase database;
    late String outside;

    setUp(() {
      database = OcptProjectDatabase.memory();
      outside = fileAt('outside/photo.jpg');
    });

    tearDown(() => database.close());

    Future<String> read(List<OcptJoinedProjectModel> entries) async =>
        (await OcptReferencedFileAccess.load(
          database: database,
          projectFilePath: projectFilePath,
          deviceId: _deviceId,
          joinedProjects: () async => OcptJoinedProjects(entries),
        )).localPathFor(assetId: 'one', path: outside);

    Future<void> pair() => database
        .into(database.ocptSyncPairingsTable)
        .insert(
          OcptSyncPairingsTableCompanion.insert(projectId: 'p', relayBaseUrl: 'https://r.example/'),
        );

    test('its path, once it is no longer shared', () async {
      expect(await read([OcptJoinedProjectModel(path: projectFilePath, projectId: 'p')]), '');
    });

    test('its id, once it sits elsewhere', () async {
      await pair();

      expect(await read(const [OcptJoinedProjectModel(path: '/elsewhere', projectId: 'p')]), '');
    });

    test('nothing, for a project created here', () async {
      await pair();

      expect(
        await read(const [OcptJoinedProjectModel(path: '/elsewhere', projectId: 'q')]),
        outside,
      );
    });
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
      joinedProjects: _noneJoined,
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
