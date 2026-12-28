// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_floor_plan_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_locations_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_layer.dart';
import 'package:open_cine_prod_tools/types/ocpt_permit_status.dart';
import 'package:path/path.dart' as p;

import '../../../ocpt_result_expectations.dart';
import '../../../owned_file_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// Run the tests of the locations service crud and sets.
void main() {
  // Refusing a write on a previewed version logs through appLogger(), which requires a global
  // manager instance to be set; merely accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  Future<String> testDeviceId() async => "test-device";

  final assetsService = OcptAssetsService(logger: const SilentLogger(), deviceId: testDeviceId);

  final floorPlanService = OcptFloorPlanService(
    logger: const SilentLogger(),
    assetsService: assetsService,
    deviceId: testDeviceId,
    joinedProjects: _noneJoined,
  );

  final locationsService = OcptLocationsService(
    logger: const SilentLogger(),
    assetsService: assetsService,
    floorPlanService: floorPlanService,
    deviceId: testDeviceId,
    joinedProjects: _noneJoined,
  );

  late OcptProjectDatabase database;
  late Directory projectDir;
  late String projectFilePath;

  setUp(() async {
    projectDir = await Directory.systemTemp.createTemp("ocpt_locations_sets_test_");
    projectFilePath = p.join(projectDir.path, "movie.ocpt");
    database = OcptProjectDatabase.memory();
  });

  tearDown(() async {
    await database.close();
    await projectDir.delete(recursive: true);
  });

  /// Every live location row, in `sortKey` order.
  Future<List<OcptLocationRow>> readLocations() =>
      (database.select(database.ocptLocationsTable)
            ..where((row) => row.isDeleted.equals(false))
            ..orderBy([(row) => OrderingTerm.asc(row.sortKey)]))
          .get();

  /// The location row [id], tombstoned or not.
  Future<OcptLocationRow> readLocation(String id) =>
      (database.select(database.ocptLocationsTable)..where((row) => row.id.equals(id))).getSingle();

  /// Inserts one scene of `screenplay-1`, the screenplay the scene ↔ set group sets up.
  Future<void> insertScene({required String id, required int position, required String heading}) =>
      database
          .into(database.ocptScenesTable)
          .insert(
            OcptScenesTableCompanion.insert(
              id: id,
              screenplayId: "screenplay-1",
              position: position,
              heading: heading,
              charStart: position * 100,
              charEnd: position * 100 + 50,
            ),
          );

  /// Creates a location holding one set named [name], and returns that set's id.
  Future<String> createSetInNewLocation(String name) async {
    final locationId = (await locationsService
        .createLocation(database: database, name: name)
        .valueOrFail);
    return locationsService
        .createSet(database: database, locationId: locationId, name: name)
        .valueOrFail;
  }

  /// The ids of the scenes set [setId] holds, read back through
  /// [OcptLocationsService.loadLocations] — the one way the app itself ever reads a `scene_sets`
  /// row.
  Future<List<String>> sceneIdsOfSet(String setId) async {
    final locations = await locationsService
        .loadLocations(database: database, projectFilePath: '/projects/test.ocpt')
        .valueOrFail;
    for (final location in locations) {
      for (final set in location.sets) {
        if (set.id == setId) {
          return set.sceneIds;
        }
      }
    }
    return const [];
  }

  group("locations CRUD and ordering", () {
    test("createLocation appends at the end and loadLocations reads it back", () async {
      final firstId = (await locationsService
          .createLocation(database: database, name: "La maison des Pains")
          .valueOrFail);
      final secondId = (await locationsService
          .createLocation(database: database, name: "Le hangar")
          .valueOrFail);

      final locations = await locationsService
          .loadLocations(database: database, projectFilePath: '/projects/test.ocpt')
          .valueOrFail;
      expect(locations.map((location) => location.id), [firstId, secondId]);
      expect(locations.map((location) => location.name), ["La maison des Pains", "Le hangar"]);
    });

    test("createLocation in the middle keeps sortKey ordering", () async {
      final firstId = (await locationsService
          .createLocation(database: database, name: "A")
          .valueOrFail);
      final secondId = (await locationsService
          .createLocation(database: database, name: "B")
          .valueOrFail);

      await locationsService
          .reorderLocation(database: database, locationId: secondId, newPosition: 0)
          .okOrFail;
      final thirdId = (await locationsService
          .createLocation(database: database, name: "C")
          .valueOrFail);
      await locationsService
          .reorderLocation(database: database, locationId: thirdId, newPosition: 1)
          .okOrFail;

      final rows = await readLocations();
      expect(rows.map((row) => row.id), [secondId, thirdId, firstId]);
    });

    test("updateLocation only touches the fields it's given a Value for", () async {
      final id = (await locationsService.createLocation(database: database, name: "A").valueOrFail);

      await locationsService
          .updateLocation(
            database: database,
            locationId: id,
            city: const Value("Lyon"),
            permitStatus: const Value(OcptPermitStatus.requested),
          )
          .okOrFail;

      final row = await readLocation(id);
      expect(row.city, "Lyon");
      expect(row.permitStatus, OcptPermitStatus.requested);
      expect(row.addressLine1, ""); // untouched, still its column default
    });

    test("reorderLocation moves a location by writing exactly one row", () async {
      final firstId = (await locationsService
          .createLocation(database: database, name: "A")
          .valueOrFail);
      final secondId = (await locationsService
          .createLocation(database: database, name: "B")
          .valueOrFail);
      final thirdId = (await locationsService
          .createLocation(database: database, name: "C")
          .valueOrFail);

      final keysBefore = {for (final row in await readLocations()) row.id: row.sortKey};
      await locationsService
          .reorderLocation(database: database, locationId: firstId, newPosition: 2)
          .okOrFail;
      final keysAfter = {for (final row in await readLocations()) row.id: row.sortKey};

      expect((await readLocations()).map((row) => row.id), [secondId, thirdId, firstId]);
      expect(keysAfter.keys.where((id) => keysAfter[id] != keysBefore[id]), [firstId]);
    });

    test("deleteLocation writes a tombstone and the row disappears from every read", () async {
      final firstId = (await locationsService
          .createLocation(database: database, name: "A")
          .valueOrFail);
      final secondId = (await locationsService
          .createLocation(database: database, name: "B")
          .valueOrFail);

      await locationsService.deleteLocation(database: database, locationId: firstId).okOrFail;

      final locations = await locationsService
          .loadLocations(database: database, projectFilePath: '/projects/test.ocpt')
          .valueOrFail;
      expect(locations.map((location) => location.id), [secondId]);

      final tombstoned = await readLocation(firstId);
      expect(tombstoned.isDeleted, isTrue);
    });

    test("deleteLocation tombstones its sets and the scene_sets links onto them", () async {
      final locationId = (await locationsService
          .createLocation(database: database, name: "La maison des Pains")
          .valueOrFail);
      final setId = (await locationsService
          .createSet(database: database, locationId: locationId, name: "Cuisine")
          .valueOrFail);
      await database
          .into(database.ocptScreenplaysTable)
          .insert(
            OcptScreenplaysTableCompanion.insert(
              id: "screenplay-1",
              title: "Draft",
              updatedAt: DateTime.now(),
            ),
          );
      await database
          .into(database.ocptScenesTable)
          .insert(
            OcptScenesTableCompanion.insert(
              id: "scene-1",
              screenplayId: "screenplay-1",
              position: 0,
              heading: "INT. CUISINE - DAY",
              charStart: 0,
              charEnd: 10,
            ),
          );
      final linkId = (await locationsService
          .assignSceneToSet(database: database, sceneId: "scene-1", setId: setId)
          .valueOrFail);
      final photoId = (await locationsService
          .addLocationPhoto(
            database: database,
            locationId: locationId,
            projectFilePath: projectFilePath,
            image: testOwnedImage("repérage.jpg"),
            label: "repérage.jpg",
          )
          .valueOrFail);
      final symbolId = (await floorPlanService
          .placeSymbol(
            database: database,
            setId: setId,
            sceneId: null,
            shotId: null,
            layer: OcptFloorPlanLayer.set,
            xM: 0,
            yM: 0,
          )
          .valueOrFail);

      await locationsService.deleteLocation(database: database, locationId: locationId).okOrFail;

      final setRow = await (database.select(
        database.ocptSetsTable,
      )..where((row) => row.id.equals(setId))).getSingle();
      expect(setRow.isDeleted, isTrue);

      final linkRow = await (database.select(
        database.ocptSceneSetsTable,
      )..where((row) => row.id.equals(linkId))).getSingle();
      expect(linkRow.isDeleted, isTrue);

      final photoRow = await (database.select(
        database.ocptAssetsTable,
      )..where((row) => row.id.equals(photoId))).getSingle();
      expect(photoRow.isDeleted, isTrue);

      final planRow = await (database.select(
        database.ocptFloorPlanSetsTable,
      )..where((row) => row.id.equals(setId))).getSingle();
      expect(planRow.isDeleted, isTrue, reason: "the set's own floor plan is tombstoned too");

      final symbolRow = await (database.select(
        database.ocptFloorPlanSymbolsTable,
      )..where((row) => row.id.equals(symbolId))).getSingle();
      expect(symbolRow.isDeleted, isTrue);
    });
  });

  group("sets", () {
    test(
      "createSet appends within its location and loadLocations reads them back in order",
      () async {
        final locationId = (await locationsService
            .createLocation(database: database, name: "A")
            .valueOrFail);

        await locationsService
            .createSet(database: database, locationId: locationId, name: "Hangar")
            .maybeValueOrFail;
        await locationsService
            .createSet(database: database, locationId: locationId, name: "Jardin")
            .maybeValueOrFail;

        final locations = await locationsService
            .loadLocations(database: database, projectFilePath: '/projects/test.ocpt')
            .valueOrFail;
        expect(locations.single.sets.map((set) => set.name), ["Hangar", "Jardin"]);
      },
    );

    test("createSet codes a set across the whole project, not within its location", () async {
      final firstLocationId = (await locationsService
          .createLocation(database: database, name: "Maison")
          .valueOrFail);
      final secondLocationId = (await locationsService
          .createLocation(database: database, name: "Hangar")
          .valueOrFail);

      await locationsService
          .createSet(database: database, locationId: firstLocationId, name: "Cuisine")
          .maybeValueOrFail;
      await locationsService
          .createSet(database: database, locationId: firstLocationId, name: "Jardin")
          .maybeValueOrFail;
      await locationsService
          .createSet(database: database, locationId: secondLocationId, name: "Atelier")
          .maybeValueOrFail;

      final locations = await locationsService
          .loadLocations(database: database, projectFilePath: '/projects/test.ocpt')
          .valueOrFail;
      expect(locations.first.sets.map((set) => set.code), ["A", "B"]);
      expect(locations.last.sets.single.code, "C");
    });

    test("updateSet only touches the fields it's given a Value for", () async {
      final locationId = (await locationsService
          .createLocation(database: database, name: "A")
          .valueOrFail);
      final setId = (await locationsService
          .createSet(database: database, locationId: locationId, name: "Hangar")
          .valueOrFail);

      await locationsService
          .updateSet(database: database, setId: setId, notes: const Value("Nord"))
          .okOrFail;

      final locations = await locationsService
          .loadLocations(database: database, projectFilePath: '/projects/test.ocpt')
          .valueOrFail;
      final set = locations.single.sets.single;
      expect(set.notes, "Nord");
      expect(set.name, "Hangar");
    });

    test("deleteSet tombstones it and it disappears from loadLocations", () async {
      final locationId = (await locationsService
          .createLocation(database: database, name: "A")
          .valueOrFail);
      final firstSetId = (await locationsService
          .createSet(database: database, locationId: locationId, name: "Hangar")
          .valueOrFail);
      final secondSetId = (await locationsService
          .createSet(database: database, locationId: locationId, name: "Jardin")
          .valueOrFail);

      await locationsService.deleteSet(database: database, setId: firstSetId).okOrFail;

      final locations = await locationsService
          .loadLocations(database: database, projectFilePath: '/projects/test.ocpt')
          .valueOrFail;
      expect(locations.single.sets.map((set) => set.id), [secondSetId]);
    });

    test("deleteSet tombstones its floor plan, symbols and arrows", () async {
      final locationId = (await locationsService
          .createLocation(database: database, name: "A")
          .valueOrFail);
      final setId = (await locationsService
          .createSet(database: database, locationId: locationId, name: "Hangar")
          .valueOrFail);
      final firstSymbolId = (await floorPlanService
          .placeSymbol(
            database: database,
            setId: setId,
            sceneId: null,
            shotId: null,
            layer: OcptFloorPlanLayer.set,
            xM: 0,
            yM: 0,
          )
          .valueOrFail);
      final secondSymbolId = (await floorPlanService
          .placeSymbol(
            database: database,
            setId: setId,
            sceneId: null,
            shotId: null,
            layer: OcptFloorPlanLayer.set,
            xM: 1,
            yM: 1,
          )
          .valueOrFail);

      await locationsService.deleteSet(database: database, setId: setId).okOrFail;

      final planRow = await (database.select(
        database.ocptFloorPlanSetsTable,
      )..where((row) => row.id.equals(setId))).getSingle();
      expect(planRow.isDeleted, isTrue);

      final symbolRows = await database.select(database.ocptFloorPlanSymbolsTable).get();
      expect(symbolRows.map((row) => row.isDeleted), everyElement(isTrue));
      expect(symbolRows.map((row) => row.id), containsAll(<String>[firstSymbolId, secondSymbolId]));
    });

    test("createSiblingSet mints a new set in the same location", () async {
      final locationId = (await locationsService
          .createLocation(database: database, name: "A")
          .valueOrFail);
      final sourceSetId = (await locationsService
          .createSet(database: database, locationId: locationId, name: "Hangar")
          .valueOrFail);

      final newSetId = (await locationsService
          .createSiblingSet(database: database, sourceSetId: sourceSetId, name: "Hangar copy")
          .valueOrFail);

      expect(newSetId, isNot(sourceSetId));
      final locations = await locationsService
          .loadLocations(database: database, projectFilePath: '/projects/test.ocpt')
          .valueOrFail;
      expect(
        locations.single.sets.map((set) => set.id),
        containsAll(<String>[sourceSetId, newSetId]),
      );
      final newSetRow = await (database.select(
        database.ocptSetsTable,
      )..where((row) => row.id.equals(newSetId))).getSingle();
      expect(newSetRow.locationId, locationId);
      expect(newSetRow.name, "Hangar copy");
    });

    test("createSiblingSet does nothing for a set that doesn't exist", () async {
      final newSetId = await locationsService
          .createSiblingSet(database: database, sourceSetId: "nope", name: "Copy")
          .maybeValueOrFail;
      expect(newSetId, isNull);
    });

    group("duplicateSetForScene (atomic duplication)", () {
      setUp(() async {
        await database
            .into(database.ocptScreenplaysTable)
            .insert(
              OcptScreenplaysTableCompanion.insert(
                id: "screenplay-1",
                title: "Draft",
                updatedAt: DateTime.now(),
              ),
            );
        await insertScene(id: "scene-1", position: 0, heading: "INT. CUISINE - JOUR");
      });

      test("mints the sibling set, copies its plan and links it, in one call", () async {
        final locationId = (await locationsService
            .createLocation(database: database, name: "Maison")
            .valueOrFail);
        final sourceSetId = (await locationsService
            .createSet(database: database, locationId: locationId, name: "Cuisine")
            .valueOrFail);
        await floorPlanService
            .placeSymbol(
              database: database,
              setId: sourceSetId,
              sceneId: null,
              shotId: null,
              layer: OcptFloorPlanLayer.set,
              xM: 1,
              yM: 2,
            )
            .maybeValueOrFail;

        final newSetId = await locationsService
            .duplicateSetForScene(
              database: database,
              sourceSetId: sourceSetId,
              name: "Cuisine copy",
              sceneId: "scene-1",
            )
            .maybeValueOrFail;

        expect(newSetId, isNotNull);
        expect(newSetId, isNot(sourceSetId));

        final locations = await locationsService
            .loadLocations(database: database, projectFilePath: '/projects/test.ocpt')
            .valueOrFail;
        final newSet = locations.single.sets.firstWhere((set) => set.id == newSetId);
        expect(newSet.name, "Cuisine copy");
        expect(newSet.sceneIds, ["scene-1"]);

        final copiedSymbols = await (database.select(
          database.ocptFloorPlanSymbolsTable,
        )..where((row) => row.setId.equals(newSetId!))).get();
        expect(copiedSymbols, hasLength(1));
        expect(copiedSymbols.single.xM, 1);
        expect(copiedSymbols.single.yM, 2);
      });

      test("a failure in the copy step leaves no new set and no link behind", () async {
        final locationId = (await locationsService
            .createLocation(database: database, name: "Maison")
            .valueOrFail);
        final sourceSetId = (await locationsService
            .createSet(database: database, locationId: locationId, name: "Cuisine")
            .valueOrFail);

        final setRowsBefore = await database.select(database.ocptSetsTable).get();

        // A sceneId naming no live scene violates `scene_sets.sceneId`'s own foreign key the
        // moment `assignSceneToSet` tries to insert the link — the nested transaction it runs in
        // is a savepoint (drift's own nested-transaction support), so this rolls back everything
        // this call already wrote (the sibling set, its copied plan) rather than only its own
        // half, once the exception keeps propagating out to this method's own outermost
        // `transaction()`.
        final duplicated = await locationsService.duplicateSetForScene(
          database: database,
          sourceSetId: sourceSetId,
          name: "Cuisine copy",
          sceneId: "no-such-scene",
        );
        expect(duplicated.status, OcptDatabaseStatus.databaseError);
        expect(duplicated.value, isNull);

        final setRowsAfter = await database.select(database.ocptSetsTable).get();
        expect(
          setRowsAfter.map((row) => row.id),
          setRowsBefore.map((row) => row.id),
          reason: "no sibling set row must survive a rolled-back transaction",
        );

        final sceneSetRows = await database.select(database.ocptSceneSetsTable).get();
        expect(sceneSetRows, isEmpty, reason: "no link row must survive either");

        final allSymbolRows = await database.select(database.ocptFloorPlanSymbolsTable).get();
        final orphanSymbolRows = allSymbolRows.where((row) => row.setId != sourceSetId);
        expect(orphanSymbolRows, isEmpty, reason: "no copied symbol must survive either");
      });

      test("a refusal of the plan copy leaves no new set and no link behind", () async {
        final locationId = (await locationsService
            .createLocation(database: database, name: "Maison")
            .valueOrFail);
        final sourceSetId = (await locationsService
            .createSet(database: database, locationId: locationId, name: "Cuisine")
            .valueOrFail);
        await floorPlanService
            .placeSymbol(
              database: database,
              setId: sourceSetId,
              sceneId: null,
              shotId: null,
              layer: OcptFloorPlanLayer.set,
              xM: 1,
              yM: 2,
            )
            .maybeValueOrFail;
        final setRowsBefore = await database.select(database.ocptSetsTable).get();
        final symbolRowsBefore = await database.select(database.ocptFloorPlanSymbolsTable).get();

        // The copy is the call to the floor plans service: it is the abort site itself that
        // fails here, while the sibling set it follows is written and the link it precedes is not
        // yet.
        await database.customStatement(
          "CREATE TRIGGER refuse_copy BEFORE INSERT ON floor_plan_symbols "
          "BEGIN SELECT RAISE(ABORT, 'refused'); END",
        );

        final duplicated = await locationsService.duplicateSetForScene(
          database: database,
          sourceSetId: sourceSetId,
          name: "Cuisine copy",
          sceneId: "scene-1",
        );
        expect(duplicated.status, OcptDatabaseStatus.databaseError);
        expect(duplicated.value, isNull);

        final setRowsAfter = await database.select(database.ocptSetsTable).get();
        expect(
          setRowsAfter.map((row) => row.id),
          setRowsBefore.map((row) => row.id),
          reason: "the sibling set written before the copy must be rolled back",
        );
        expect(await database.select(database.ocptSceneSetsTable).get(), isEmpty);
        final symbolRowsAfter = await database.select(database.ocptFloorPlanSymbolsTable).get();
        expect(symbolRowsAfter.map((row) => row.id), symbolRowsBefore.map((row) => row.id));
      });
    });

    test("reorderSet moves a set by writing exactly one row", () async {
      final locationId = (await locationsService
          .createLocation(database: database, name: "A")
          .valueOrFail);
      final ids = [
        for (var i = 0; i < 3; i++)
          (await locationsService
              .createSet(database: database, locationId: locationId, name: "Set $i")
              .valueOrFail),
      ];

      await locationsService
          .reorderSet(database: database, locationId: locationId, setId: ids[0], newPosition: 2)
          .okOrFail;

      final locations = await locationsService
          .loadLocations(database: database, projectFilePath: '/projects/test.ocpt')
          .valueOrFail;
      expect(locations.single.sets.map((set) => set.id), [ids[1], ids[2], ids[0]]);
    });
  });

  group("scene ↔ set links", () {
    setUp(() async {
      await database
          .into(database.ocptScreenplaysTable)
          .insert(
            OcptScreenplaysTableCompanion.insert(
              id: "screenplay-1",
              title: "Draft",
              updatedAt: DateTime.now(),
            ),
          );
      await insertScene(id: "scene-1", position: 0, heading: "INT. CUISINE - JOUR");
      await insertScene(id: "scene-2", position: 1, heading: "EXT. JARDIN - NUIT");
    });

    test("createSetLinkedToScene mints a location of its own when given none", () async {
      final setId = await locationsService
          .createSetLinkedToScene(database: database, sceneId: "scene-1", name: "CUISINE")
          .maybeValueOrFail;

      final locations = await locationsService
          .loadLocations(database: database, projectFilePath: '/projects/test.ocpt')
          .valueOrFail;
      expect(locations, hasLength(1));
      expect(locations.single.name, "CUISINE");
      expect(locations.single.sets.single.id, setId);
      expect(locations.single.sets.single.name, "CUISINE");
      expect(locations.single.sets.single.sceneIds, ["scene-1"]);
    });

    test("createSetLinkedToScene files the set under the location it's given", () async {
      final locationId = (await locationsService
          .createLocation(database: database, name: "Maison")
          .valueOrFail);

      await locationsService
          .createSetLinkedToScene(
            database: database,
            sceneId: "scene-1",
            name: "Cuisine",
            locationId: locationId,
          )
          .maybeValueOrFail;

      final locations = await locationsService
          .loadLocations(database: database, projectFilePath: '/projects/test.ocpt')
          .valueOrFail;
      expect(locations, hasLength(1));
      expect(locations.single.sets.single.sceneIds, ["scene-1"]);
    });

    test("moveSetToLocation hands a set over with its scenes, appended at the end", () async {
      final fromId = (await locationsService
          .createLocation(database: database, name: "A")
          .valueOrFail);
      final toId = (await locationsService
          .createLocation(database: database, name: "B")
          .valueOrFail);
      await locationsService
          .createSet(database: database, locationId: toId, name: "Salon")
          .maybeValueOrFail;
      final setId = (await locationsService
          .createSet(database: database, locationId: fromId, name: "Cuisine")
          .valueOrFail);
      await locationsService
          .assignSceneToSet(database: database, sceneId: "scene-1", setId: setId)
          .maybeValueOrFail;

      await locationsService
          .moveSetToLocation(database: database, setId: setId, locationId: toId)
          .okOrFail;

      final locations = await locationsService
          .loadLocations(database: database, projectFilePath: '/projects/test.ocpt')
          .valueOrFail;
      expect(locations.first.sets, isEmpty);
      // Appended rather than slotted in: the sortKey it held ranked it among its former siblings.
      expect(locations.last.sets.map((set) => set.name), ["Salon", "Cuisine"]);
      expect(locations.last.sets.last.sceneIds, ["scene-1"]);
    });

    test("assignSceneToSet links a scene to a set and loadLocations reads it back", () async {
      final setId = await createSetInNewLocation("Cuisine");

      await locationsService
          .assignSceneToSet(database: database, sceneId: "scene-1", setId: setId)
          .maybeValueOrFail;

      expect(await sceneIdsOfSet(setId), ["scene-1"]);
    });

    test("a set's scenes come back in the screenplay's own order", () async {
      final setId = await createSetInNewLocation("Cuisine");

      await locationsService
          .assignSceneToSet(database: database, sceneId: "scene-2", setId: setId)
          .maybeValueOrFail;
      await locationsService
          .assignSceneToSet(database: database, sceneId: "scene-1", setId: setId)
          .maybeValueOrFail;

      expect(await sceneIdsOfSet(setId), ["scene-1", "scene-2"]);
    });

    test("a scene may be shot in several sets at once", () async {
      final firstSetId = await createSetInNewLocation("Cuisine");
      final secondSetId = await createSetInNewLocation("Hangar");

      await locationsService
          .assignSceneToSet(database: database, sceneId: "scene-1", setId: firstSetId)
          .maybeValueOrFail;
      await locationsService
          .assignSceneToSet(database: database, sceneId: "scene-1", setId: secondSetId)
          .maybeValueOrFail;

      // Assigning adds; it never answers "no longer there" on the user's behalf.
      expect(await sceneIdsOfSet(firstSetId), ["scene-1"]);
      expect(await sceneIdsOfSet(secondSetId), ["scene-1"]);
    });

    test("dropping one of a scene's sets leaves the others alone", () async {
      final firstSetId = await createSetInNewLocation("Cuisine");
      final secondSetId = await createSetInNewLocation("Hangar");
      await locationsService
          .assignSceneToSet(database: database, sceneId: "scene-1", setId: firstSetId)
          .maybeValueOrFail;
      await locationsService
          .assignSceneToSet(database: database, sceneId: "scene-1", setId: secondSetId)
          .maybeValueOrFail;

      await locationsService
          .removeSceneFromSet(database: database, sceneId: "scene-1", setId: firstSetId)
          .okOrFail;

      expect(await sceneIdsOfSet(firstSetId), isEmpty);
      expect(await sceneIdsOfSet(secondSetId), ["scene-1"]);
    });

    test("re-assigning a dropped link revives it rather than adding a second one", () async {
      final setId = await createSetInNewLocation("Cuisine");
      final firstLinkId = await locationsService
          .assignSceneToSet(database: database, sceneId: "scene-1", setId: setId)
          .maybeValueOrFail;
      await locationsService
          .removeSceneFromSet(database: database, sceneId: "scene-1", setId: setId)
          .okOrFail;

      final revivedLinkId = await locationsService
          .assignSceneToSet(database: database, sceneId: "scene-1", setId: setId)
          .maybeValueOrFail;

      expect(revivedLinkId, firstLinkId);
      expect(await sceneIdsOfSet(setId), ["scene-1"]);
      final links = await database.select(database.ocptSceneSetsTable).get();
      expect(links.length, 1);
    });

    test("assigning a scene to the set it already sits in keeps the same link", () async {
      final setId = await createSetInNewLocation("Cuisine");

      final firstLinkId = await locationsService
          .assignSceneToSet(database: database, sceneId: "scene-1", setId: setId)
          .maybeValueOrFail;
      final secondLinkId = await locationsService
          .assignSceneToSet(database: database, sceneId: "scene-1", setId: setId)
          .maybeValueOrFail;

      expect(secondLinkId, firstLinkId);
      expect(await sceneIdsOfSet(setId), ["scene-1"]);
    });

    test("removeSceneFromSet tombstones the link", () async {
      final setId = await createSetInNewLocation("Cuisine");
      await locationsService
          .assignSceneToSet(database: database, sceneId: "scene-1", setId: setId)
          .maybeValueOrFail;

      await locationsService
          .removeSceneFromSet(database: database, sceneId: "scene-1", setId: setId)
          .okOrFail;

      expect(await sceneIdsOfSet(setId), isEmpty);
    });

    test("a link onto a tombstoned scene is left out of the set that holds it", () async {
      final setId = await createSetInNewLocation("Cuisine");
      await locationsService
          .assignSceneToSet(database: database, sceneId: "scene-1", setId: setId)
          .maybeValueOrFail;

      await (database.update(database.ocptScenesTable)..where((row) => row.id.equals("scene-1")))
          .write(const OcptScenesTableCompanion(isDeleted: Value(true)));

      expect(await sceneIdsOfSet(setId), isEmpty);
    });

    test("loadScenes reads the screenplay's live scenes in source order", () async {
      final scenes = await locationsService
          .loadScenes(database: database, screenplayId: "screenplay-1", episodeNumber: null)
          .valueOrFail;

      expect(scenes.map((scene) => scene.id), ["scene-1", "scene-2"]);
      expect(scenes.map((scene) => scene.displayNumber), ["1", "2"]);
    });

    test("loadScenes carries the given episode number onto every scene's displayNumber", () async {
      final scenes = await locationsService
          .loadScenes(database: database, screenplayId: "screenplay-1", episodeNumber: 2)
          .valueOrFail;

      expect(scenes.map((scene) => scene.displayNumber), ["2.1", "2.2"]);
    });

    group("firstLinkedSceneOf", () {
      test("names null while the set carries no live link at all", () async {
        final setId = await createSetInNewLocation("Cuisine");

        expect(
          await locationsService
              .firstLinkedSceneOf(database: database, setId: setId)
              .maybeValueOrFail,
          isNull,
        );
      });

      test("picks the earlier scene of the same episode when linked to two", () async {
        final setId = await createSetInNewLocation("Cuisine");
        await locationsService
            .assignSceneToSet(database: database, sceneId: "scene-2", setId: setId)
            .maybeValueOrFail;
        await locationsService
            .assignSceneToSet(database: database, sceneId: "scene-1", setId: setId)
            .maybeValueOrFail;

        final first = await locationsService
            .firstLinkedSceneOf(database: database, setId: setId)
            .maybeValueOrFail;

        expect(first, (sceneId: "scene-1", screenplayId: "screenplay-1"));
      });

      test("picks the earlier episode's own scene over a later episode's earlier one", () async {
        await (database.update(database.ocptScreenplaysTable)
              ..where((row) => row.id.equals("screenplay-1")))
            .write(const OcptScreenplaysTableCompanion(sortKey: Value("b")));
        await database
            .into(database.ocptScreenplaysTable)
            .insert(
              OcptScreenplaysTableCompanion.insert(
                id: "screenplay-0",
                title: "Episode 0",
                updatedAt: DateTime.now(),
                sortKey: const Value("a"),
              ),
            );
        await database
            .into(database.ocptScenesTable)
            .insert(
              OcptScenesTableCompanion.insert(
                id: "scene-0",
                screenplayId: "screenplay-0",
                position: 5,
                heading: "INT. GRENIER - JOUR",
                charStart: 0,
                charEnd: 10,
              ),
            );

        final setId = await createSetInNewLocation("Cuisine");
        // scene-1 (position 0 of screenplay-1, the later episode) is linked first, scene-0
        // (position 5 of screenplay-0, the earlier episode) linked after — episode order must
        // still win over insertion order and over the raw scene position.
        await locationsService
            .assignSceneToSet(database: database, sceneId: "scene-1", setId: setId)
            .maybeValueOrFail;
        await locationsService
            .assignSceneToSet(database: database, sceneId: "scene-0", setId: setId)
            .maybeValueOrFail;

        final first = await locationsService
            .firstLinkedSceneOf(database: database, setId: setId)
            .maybeValueOrFail;

        expect(first, (sceneId: "scene-0", screenplayId: "screenplay-0"));
      });
    });
  });
}
