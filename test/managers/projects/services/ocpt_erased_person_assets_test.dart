// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_erasure_scrub.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_people_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_version_codec.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_versions_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_candidates_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_erased_person_scrub.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';

import '../../../ocpt_result_expectations.dart';
import '../../sync/services/ocpt_field_conflict_test_doubles.dart';
import '../../sync/services/ocpt_sync_replica_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// Run the tests of what the erasure of a person leaves of their `assets` rows, whichever way it
/// reaches a project.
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
  late OcptProjectVersionsService versions;
  late OcptPeopleService people;

  setUp(() async {
    replica = await OcptSyncReplica.first('device-a');
    database = replica.database;
    await replica.insertProjectInfo();
    versions = OcptProjectVersionsService(
      logger: const SilentLogger(),
      codec: const OcptProjectVersionCodec(logger: SilentLogger()),
      screenplayService: replica.screenplayService,
    );
    Future<String> deviceId() async => 'device-a';
    people = OcptPeopleService(
      logger: const SilentLogger(),
      deviceId: deviceId,
      assetsService: OcptAssetsService(logger: const SilentLogger(), deviceId: deviceId),
      roleCandidatesService: OcptRoleCandidatesService(
        logger: const SilentLogger(),
        deviceId: deviceId,
      ),
      joinedProjects: _noneJoined,
    );
    await replica.insertRow(
      database.ocptPeopleTable,
      'ada',
      OcptPeopleTableCompanion.insert(id: 'ada', firstName: const Value('Ada')),
    );
  });

  tearDown(() => replica.close());

  Future<void> insertPhoto({String path = 'assets/a/0123456789abcdef.jpg'}) => replica.insertRow(
    database.ocptAssetsTable,
    'a',
    OcptAssetsTableCompanion.insert(
      id: 'a',
      kind: OcptAssetKind.personPhoto,
      path: path,
      label: const Value('Ada.jpg'),
      addedAt: DateTime.utc(2026),
      personId: const Value('ada'),
      contentDigest: const Value('digest'),
      thumbnailDigest: const Value('thumbnail'),
    ),
  );

  Future<void> delete() => people.deletePerson(database: database, personId: 'ada').okOrFail;

  Future<OcptAssetRow> asset() =>
      (database.select(database.ocptAssetsTable)..where((t) => t.id.equals('a'))).getSingle();

  Future<String> createVersion() async =>
      (await versions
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

  Future<void> restore(String id) => versions.restoreVersion(
    database: database,
    id: id,
    safetyVersionName: 'before',
    appVersion: '0.1.0',
    deviceId: 'device-a',
    pageMargins: margins,
  );

  void expectErased(OcptAssetRow row) {
    expect(row.isDeleted, isTrue);
    expect(row.path, '');
    expect(row.label, '');
    expect(row.contentDigest, 'digest');
    expect(row.thumbnailDigest, 'thumbnail');
  }

  test('every way an erasure reaches a row keeps the digests and empties the rest', () async {
    await insertPhoto();
    final version = await createVersion();
    final stored = (await versions.loadPayload(database: database, id: version).valueOrFail).value!;

    // Deleted here.
    await delete();
    expectErased(await asset());

    // Brought back by another device's write, then scrubbed after its changeset.
    await database.customStatement(
      "UPDATE assets SET path = 'assets/a/0123456789abcdef.jpg', label = 'Ada.jpg', "
      'is_deleted = 0',
    );
    await OcptErasureScrub.scrub(database: database, ownDeviceId: 'device-a');
    expectErased(await asset());

    // Read back from a version taken before.
    final payload =
        (await versions.loadPayload(database: database, id: version).valueOrFail).value!;
    expectErased(payload.assets.single);

    // Packaged with a version taken before.
    final packaged = ocptScrubErasedPeopleFromPayload(
      payload: {
        'assets': [
          {
            'id': 'a',
            'personId': 'ada',
            'path': stored.assets.single.path,
            'label': 'Ada.jpg',
            'contentDigest': 'digest',
            'thumbnailDigest': 'thumbnail',
            'isDeleted': false,
          },
        ],
      },
      erasedPersonIds: {'ada'},
    ).payload;
    final row = (packaged['assets'] as List<dynamic>).single as Map<String, dynamic>;
    expect(row['isDeleted'], true);
    expect(row['path'], '');
    expect(row['label'], '');
    expect(row['contentDigest'], 'digest');
    expect(row['thumbnailDigest'], 'thumbnail');
  });

  test('restoring a version keeps the erasure and the digests of the files', () async {
    await insertPhoto(path: '/home/ana/Ada.jpg');
    await replica.setColumns('assets', 'a', {'content_digest': null, 'thumbnail_digest': null});
    final version = await createVersion();
    await replica.setColumns('assets', 'a', {
      'path': 'assets/a/0123456789abcdef.jpg',
      'content_digest': 'digest',
      'thumbnail_digest': 'thumbnail',
    });
    await delete();

    await restore(version);

    expectErased(await asset());
  });
}
