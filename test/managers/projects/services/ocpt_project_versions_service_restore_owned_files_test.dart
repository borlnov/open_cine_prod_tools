// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show BooleanExpressionOperators, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_version_codec.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_versions_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_referenced_file_access.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_referenced_file_adoption_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:path/path.dart' as p;

import '../../../ocpt_result_expectations.dart';
import '../../sync/services/ocpt_field_conflict_test_doubles.dart';
import '../../sync/services/ocpt_sync_replica_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// The path a version captured for the file of the asset.
const _address = '/home/ana/permit.pdf';

/// Run the tests of what a restored or previewed version does with the files of assets.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  const margins = FountainPageMargins(
    leftInches: 1.5,
    rightInches: 1,
    topInches: 0.75,
    bottomInches: 1.25,
  );

  late OcptSyncReplica replica;
  late OcptProjectDatabase database;
  late OcptProjectVersionsService service;

  setUp(() async {
    replica = await OcptSyncReplica.first('device-a');
    database = replica.database;
    await replica.insertProjectInfo();
    service = OcptProjectVersionsService(
      logger: const SilentLogger(),
      codec: const OcptProjectVersionCodec(logger: SilentLogger()),
      screenplayService: replica.screenplayService,
    );
  });

  tearDown(() => replica.close());

  Future<void> insertDocument(String path, {String label = ''}) => replica.insertRow(
    database.ocptAssetsTable,
    'a',
    OcptAssetsTableCompanion.insert(
      id: 'a',
      kind: OcptAssetKind.document,
      path: path,
      label: Value(label),
      addedAt: DateTime.utc(2026),
    ),
  );

  Future<OcptAssetRow> asset(OcptProjectDatabase of) =>
      (of.select(of.ocptAssetsTable)..where((table) => table.id.equals('a'))).getSingle();

  Future<String> createVersion() async =>
      (await service
              .createVersion(
                database: database,
                name: 'v1',
                note: '',
                appVersion: '0.1.0',
                deviceId: 'device-a',
                pageMargins: margins,
              )
              .valueOrFail)
          .id;

  /// Make the row what the app leaves once it has copied the file in.
  Future<void> adopt({bool isDeleted = false}) => replica.setColumns('assets', 'a', {
    'path': 'assets/a/0123456789abcdef.pdf',
    'label': 'permit.pdf',
    'content_digest': 'digest',
    'thumbnail_digest': 'thumbnail',
    'byte_length': 12,
    if (isDeleted) 'is_deleted': 1,
  });

  Future<void> restore(String id) async {
    await service.restoreVersion(
      database: database,
      id: id,
      safetyVersionName: 'before',
      appVersion: '0.1.0',
      deviceId: 'device-a',
      pageMargins: margins,
    );
  }

  Future<OcptProjectDatabase> preview(String id) async {
    final payload = (await service.loadPayload(database: database, id: id).valueOrFail).value!;
    final previewDatabase = OcptProjectDatabase.memory(isPreview: true);
    addTearDown(previewDatabase.close);
    await service
        .hydratePreview(
          database: previewDatabase,
          workingDatabase: database,
          projectInfo: await database.select(database.ocptProjectInfoTable).getSingle(),
          payload: payload,
        )
        .okOrFail;

    return previewDatabase;
  }

  /// Get who wrote the path of the row last, and at which version.
  Future<(String, int)> pathStamp() async {
    final stamp = await (database.select(
      database.ocptRowFieldVersionsTable,
    )..where((table) => table.rowId.equals('a') & table.columnName.equals('path'))).getSingle();

    return (stamp.deviceId, stamp.version);
  }

  void expectOwned(OcptAssetRow row) {
    expect(row.path, 'assets/a/0123456789abcdef.pdf');
    expect(row.label, 'permit.pdf');
    expect(row.contentDigest, 'digest');
    expect(row.thumbnailDigest, 'thumbnail');
    expect(row.byteLength, 12);
    expect(row.isDeleted, isFalse);
  }

  test('restoring a version taken before the copy keeps the copied file', () async {
    await insertDocument(_address);
    final version = await createVersion();
    await adopt();
    final stamped = await pathStamp();

    await restore(version);

    expectOwned(await asset(database));
    // The path was not written, so it still says who wrote it.
    expect(await pathStamp(), stamped);
  });

  test('a row removed since the version comes back with its copied file', () async {
    await insertDocument(_address);
    final version = await createVersion();
    await adopt(isDeleted: true);

    await restore(version);

    expectOwned(await asset(database));
  });

  test('a preview of a version taken before the copy shows the copied file', () async {
    await insertDocument(_address);
    final version = await createVersion();
    await adopt(isDeleted: true);

    final previewed = await preview(version);

    expectOwned(await asset(previewed));
  });

  test('a version naming an owned file is restored as it was', () async {
    await insertDocument('assets/a/1111111111111111.pdf', label: 'old.pdf');
    final version = await createVersion();
    await adopt();

    await restore(version);

    expect((await asset(database)).path, 'assets/a/1111111111111111.pdf');
  });

  test('a preview follows the addresses the working copy follows', () async {
    await insertDocument(_address);
    await database
        .into(database.ocptSyncPairingsTable)
        .insert(
          OcptSyncPairingsTableCompanion.insert(projectId: 'p', relayBaseUrl: 'https://r.example/'),
        );
    final version = await createVersion();
    await database.customStatement(
      "UPDATE row_field_versions SET device_id = 'device-b' "
      "WHERE table_name = 'assets' AND column_name = 'path'",
    );

    final previewed = await preview(version);

    final access = await OcptReferencedFileAccess.load(
      database: previewed,
      projectFilePath: '/projects/movie.ocpt',
      deviceId: 'device-a',
      joinedProjects: _noneJoined,
    );
    expect(access.localPathOf(await asset(previewed)), '');
  });

  test('a preview of a project whose sharing stopped follows them too', () async {
    await insertDocument(_address);
    await database
        .into(database.ocptSyncRelayCursorsTable)
        .insert(OcptSyncRelayCursorsTableCompanion.insert(relayId: 'https://r.example/'));
    final version = await createVersion();
    await database.customStatement(
      "UPDATE row_field_versions SET device_id = 'device-b' "
      "WHERE table_name = 'assets' AND column_name = 'path'",
    );

    final previewed = await preview(version);

    final access = await OcptReferencedFileAccess.load(
      database: previewed,
      projectFilePath: '/projects/movie.ocpt',
      deviceId: 'device-a',
      joinedProjects: _noneJoined,
    );
    expect(access.localPathOf(await asset(previewed)), '');
  });

  group('a version naming an asset the project does not hold', () {
    late Directory folder;
    late String file;

    setUp(() {
      folder = Directory.systemTemp.createTempSync('ocpt_version_address_test_');
      file = (File(p.join(folder.path, 'passport.pdf'))..writeAsStringSync('%PDF-1.4')).path;
    });

    tearDown(() => folder.deleteSync(recursive: true));

    /// Capture a version holding the asset at [path], then take its row away, which no write of
    /// the app does: only a file received from somebody else can hold such a version.
    Future<String> versionOfAbsentRow(String path) async {
      await insertDocument(path);
      final version = await createVersion();
      await database.customStatement("DELETE FROM assets WHERE id = 'a'");
      await database.customStatement("DELETE FROM row_field_versions WHERE row_id = 'a'");

      return version;
    }

    Future<void> expectNothingCopied() async {
      final adopted = await OcptReferencedFileAdoptionService(
        logger: const SilentLogger(),
        deviceId: () async => 'device-a',
        joinedProjects: _noneJoined,
      ).adopt(database: database, projectFilePath: p.join(folder.path, 'movie.ocpt')).valueOrFail;

      expect(adopted, isEmpty);
      expect((await asset(database)).path, '');
      expect(Directory(p.join(folder.path, 'assets')).existsSync(), isFalse);
    }

    test('is previewed with no address', () async {
      final version = await versionOfAbsentRow(file);

      expect((await asset(await preview(version))).path, '');
    });

    test('is restored with no address, and nothing is copied', () async {
      final version = await versionOfAbsentRow(file);

      await restore(version);

      expect((await asset(database)).path, '');
      await expectNothingCopied();
    });

    test('loses a Windows server address too', () async {
      final version = await versionOfAbsentRow(r'\\server\share\x.pdf');

      await restore(version);

      expect((await asset(database)).path, '');
    });

    test('keeps a path of a file the project owns', () async {
      final version = await versionOfAbsentRow('assets/a/0123456789abcdef.pdf');

      await restore(version);

      expect((await asset(database)).path, 'assets/a/0123456789abcdef.pdf');
    });
  });
}
