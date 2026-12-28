// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_floor_plan_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_locations_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_photos_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_people_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_candidates_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_storyboard_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';

import '../../../owned_file_test_doubles.dart';
import '../../sync/services/ocpt_sync_replica_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// A store deleting, once it wrote, what the row that follows needs.
class _VanishingStore extends OcptOwnedImageStore {
  /// What runs after each write of a picture.
  Future<void> Function()? afterWrite;

  /// Write the picture, then run [afterWrite].
  @override
  Future<void> write({
    required String projectFilePath,
    required String imagePath,
    required OcptEncodedImage image,
  }) async {
    await super.write(projectFilePath: projectFilePath, imagePath: imagePath, image: image);
    await afterWrite?.call();
  }
}

/// Run the tests of the files an import writes and no row comes to name.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  Future<String> deviceId() async => 'device-a';
  const logger = SilentLogger();
  final assetsService = OcptAssetsService(logger: logger, deviceId: deviceId);

  late Directory directory;
  late OcptProjectDatabase database;
  late _VanishingStore store;
  late OcptPeopleService people;

  String project() => '${directory.path}/movie.ocpt';

  /// Get the files written under the project's `assets` folder.
  List<String> files() => Directory('${directory.path}/assets').existsSync()
      ? [
          for (final entry in Directory('${directory.path}/assets').listSync(recursive: true))
            entry.path,
        ]
      : const [];

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ocpt_without_row_');
    database = (await OcptSyncReplica.first('device-a')).database;
    store = _VanishingStore();
    people = OcptPeopleService(
      logger: logger,
      deviceId: deviceId,
      assetsService: assetsService,
      roleCandidatesService: OcptRoleCandidatesService(logger: logger, deviceId: deviceId),
      store: store,
      joinedProjects: _noneJoined,
    );
    await database
        .into(database.ocptPeopleTable)
        .insert(OcptPeopleTableCompanion.insert(id: 'ada'));
    await database
        .into(database.ocptLocationsTable)
        .insert(OcptLocationsTableCompanion.insert(id: 'house', name: 'House'));
    await database
        .into(database.ocptElementsTable)
        .insert(
          OcptElementsTableCompanion.insert(
            id: 'lamp',
            category: OcptElementCategory.prop,
            sourceKind: OcptElementSourceKind.values.first,
            name: 'Lamp',
          ),
        );
    await database
        .into(database.ocptSetsTable)
        .insert(OcptSetsTableCompanion.insert(id: 'kitchen', locationId: 'house', name: 'Kitchen'));
    await database
        .into(database.ocptShotsTable)
        .insert(
          OcptShotsTableCompanion.insert(
            id: 'shot',
            screenplayId: ocptSyncReplicaScreenplayId,
            position: 0,
          ),
        );
  });

  tearDown(() async {
    await database.close();
    await directory.delete(recursive: true);
  });

  /// Make every new `assets` row fail from now on.
  Future<void> refuseRows() => database.customStatement(
    'CREATE TRIGGER refuse_assets BEFORE INSERT ON assets '
    "BEGIN SELECT RAISE(ABORT, 'refused'); END",
  );

  final imports = <String, Future<bool> Function()>{
    'a person photo': () async => (await people.setPersonPhoto(
      database: database,
      personId: 'ada',
      projectFilePath: project(),
      image: testOwnedImage('ada'),
      label: 'ada',
    )).isError,
    'an image rights release': () async => (await people.setImageRightsDocument(
      database: database,
      personId: 'ada',
      projectFilePath: project(),
      document: testOwnedDocument('ada'),
    )).isError,
    'a location photo': () async =>
        (await OcptLocationsService(
              logger: logger,
              deviceId: deviceId,
              assetsService: assetsService,
              floorPlanService: OcptFloorPlanService(
                logger: logger,
                assetsService: assetsService,
                deviceId: deviceId,
                joinedProjects: _noneJoined,
              ),
              joinedProjects: _noneJoined,
            ).addLocationPhoto(
              database: database,
              locationId: 'house',
              projectFilePath: project(),
              image: testOwnedImage('house'),
              label: 'house',
            ))
            .isError,
    'a filming permit': () async =>
        (await OcptLocationsService(
              logger: logger,
              deviceId: deviceId,
              assetsService: assetsService,
              floorPlanService: OcptFloorPlanService(
                logger: logger,
                assetsService: assetsService,
                deviceId: deviceId,
                joinedProjects: _noneJoined,
              ),
              joinedProjects: _noneJoined,
            ).setPermitDocument(
              database: database,
              locationId: 'house',
              projectFilePath: project(),
              document: testOwnedDocument('house'),
            ))
            .isError,
    'an element photo': () async =>
        (await OcptElementsService(
              logger: logger,
              assetsService: assetsService,
              deviceId: deviceId,
              joinedProjects: _noneJoined,
            ).setElementPhoto(
              database: database,
              elementId: 'lamp',
              projectFilePath: project(),
              image: testOwnedImage('lamp'),
            ))
            .isError,
    'a floor plan underlay': () async =>
        (await OcptFloorPlanService(
              logger: logger,
              assetsService: assetsService,
              deviceId: deviceId,
              joinedProjects: _noneJoined,
            ).setSetUnderlay(
              database: database,
              setId: 'kitchen',
              projectFilePath: project(),
              image: testOwnedImage('plan'),
              label: 'plan',
              xM: 0,
              yM: 0,
              widthM: 1,
              heightM: 1,
            ))
            .isError,
    'a storyboard panel': () async =>
        (await OcptStoryboardService(
              logger: logger,
              assetsService: assetsService,
              deviceId: deviceId,
              joinedProjects: _noneJoined,
            ).addPanelWithImage(
              database: database,
              shotId: 'shot',
              projectFilePath: project(),
              image: testOwnedImage('panel'),
              label: 'panel',
            ))
            .isError,
    'a continuity photo': () async =>
        (await OcptOnSetPhotosService(
              logger: logger,
              assetsService: assetsService,
              deviceId: deviceId,
            ).addPhoto(
              database: database,
              projectFilePath: project(),
              photo: testOwnedImage('set'),
              shotId: 'shot',
              topic: OcptOnSetTopic.values.first,
            ))
            .isError,
  };

  for (final MapEntry(key: name, value: import) in imports.entries) {
    test('$name whose row is refused leaves no file', () async {
      await refuseRows();

      expect(await import(), isTrue);
      expect(files(), isEmpty);
    });
  }

  test('a photo of a person deleted while it was written leaves no file', () async {
    store.afterWrite = () => database.customStatement("UPDATE people SET is_deleted = 1");

    final written = await people.setPersonPhoto(
      database: database,
      personId: 'ada',
      projectFilePath: project(),
      image: testOwnedImage('ada'),
      label: 'ada',
    );

    expect(written.value, isNull);
    expect(files(), isEmpty);
  });
}
