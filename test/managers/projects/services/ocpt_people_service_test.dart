// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_people_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_candidates_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_day_part_slot.dart';
import 'package:open_cine_prod_tools/types/ocpt_image_rights_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:path/path.dart' as p;

import '../../../ocpt_result_expectations.dart';
import '../../../owned_file_test_doubles.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// Run the tests of [OcptPeopleService].
void main() {
  // Refusing a write on a previewed version logs through appLogger(), which requires a global
  // manager instance to be set; merely accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  Future<String> testDeviceId() async => "test-device";
  final assetsService = OcptAssetsService(logger: const SilentLogger(), deviceId: testDeviceId);
  final peopleService = OcptPeopleService(
    logger: const SilentLogger(),
    deviceId: testDeviceId,
    assetsService: assetsService,
    roleCandidatesService: OcptRoleCandidatesService(
      logger: const SilentLogger(),
      deviceId: testDeviceId,
    ),
    joinedProjects: _noneJoined,
  );

  late OcptProjectDatabase database;
  late Directory directory;
  late String projectFile;

  setUp(() {
    database = OcptProjectDatabase.memory();
    directory = Directory.systemTemp.createTempSync("ocpt_people_service_");
    projectFile = p.join(directory.path, "movie.ocpt");
  });

  tearDown(() async {
    await database.close();
    directory.deleteSync(recursive: true);
  });

  /// Get the files written beside the project, by path relative to its folder.
  List<String> writtenFiles() => [
    for (final entity in directory.listSync(recursive: true))
      if (entity is File) p.relative(entity.path, from: directory.path),
  ]..sort();

  /// Every live person row, in `sortKey` order.
  Future<List<OcptPersonRow>> readPeople() =>
      (database.select(database.ocptPeopleTable)
            ..where((row) => row.isDeleted.equals(false))
            ..orderBy([(row) => OrderingTerm.asc(row.sortKey)]))
          .get();

  /// The person row [id], tombstoned or not.
  Future<OcptPersonRow> readPerson(String id) =>
      (database.select(database.ocptPeopleTable)..where((row) => row.id.equals(id))).getSingle();

  /// The asset row [id], tombstoned or not.
  Future<OcptAssetRow> readAsset(String id) =>
      (database.select(database.ocptAssetsTable)..where((row) => row.id.equals(id))).getSingle();

  /// Whether the asset row [id] has been tombstoned.
  Future<bool> readAssetIsDeleted(String id) async => (await readAsset(id)).isDeleted;

  /// Every version stamp the project currently holds, keyed by `<table>/<row>/<column>` — the same
  /// shape `OcptShotListService`'s own stamping tests read `row_field_versions` back through.
  Future<Map<String, OcptRowFieldVersionRow>> readStamps() async => {
    for (final stamp in await database.select(database.ocptRowFieldVersionsTable).get())
      "${stamp.targetTableName}/${stamp.rowId}/${stamp.columnName}": stamp,
  };

  group("people CRUD and ordering", () {
    test("createPerson appends at the end and loadPeople reads it back", () async {
      final firstId = (await peopleService.createPerson(database: database).valueOrFail);
      final secondId = (await peopleService.createPerson(database: database).valueOrFail);

      final people = await peopleService
          .loadPeople(database: database, projectFilePath: projectFile)
          .valueOrFail;
      expect(people.map((person) => person.id), [firstId, secondId]);
    });

    test("createPerson in the middle keeps sortKey ordering", () async {
      final firstId = (await peopleService.createPerson(database: database).valueOrFail);
      final secondId = (await peopleService.createPerson(database: database).valueOrFail);

      await peopleService
          .reorderPerson(database: database, personId: secondId, newPosition: 0)
          .okOrFail;
      final thirdId = (await peopleService.createPerson(database: database).valueOrFail);
      await peopleService
          .reorderPerson(database: database, personId: thirdId, newPosition: 1)
          .okOrFail;

      final rows = await readPeople();
      expect(rows.map((row) => row.id), [secondId, thirdId, firstId]);
    });

    test("updatePerson only touches the fields it's given a Value for", () async {
      final id = (await peopleService.createPerson(database: database).valueOrFail);

      await peopleService
          .updatePerson(
            database: database,
            personId: id,
            firstName: const Value("Clara"),
            lastName: const Value("Martin"),
            email: const Value("clara@example.com"),
          )
          .okOrFail;

      final row = await readPerson(id);
      expect(row.firstName, "Clara");
      expect(row.lastName, "Martin");
      expect(row.email, "clara@example.com");
      expect(row.phone, ""); // untouched, still its column default
    });

    test("reorderPerson moves a person by writing exactly one row", () async {
      final firstId = (await peopleService.createPerson(database: database).valueOrFail);
      final secondId = (await peopleService.createPerson(database: database).valueOrFail);
      final thirdId = (await peopleService.createPerson(database: database).valueOrFail);

      final keysBefore = {for (final row in await readPeople()) row.id: row.sortKey};
      await peopleService
          .reorderPerson(database: database, personId: firstId, newPosition: 2)
          .okOrFail;
      final keysAfter = {for (final row in await readPeople()) row.id: row.sortKey};

      expect((await readPeople()).map((row) => row.id), [secondId, thirdId, firstId]);
      expect(keysAfter.keys.where((id) => keysAfter[id] != keysBefore[id]), [firstId]);
    });

    test("a delete writes a tombstone and the row disappears from every read", () async {
      final firstId = (await peopleService.createPerson(database: database).valueOrFail);
      final secondId = (await peopleService.createPerson(database: database).valueOrFail);

      await peopleService.deletePerson(database: database, personId: firstId).okOrFail;

      final people = await peopleService
          .loadPeople(database: database, projectFilePath: projectFile)
          .valueOrFail;
      expect(people.map((person) => person.id), [secondId]);

      final tombstoned = await readPerson(firstId);
      expect(tombstoned.isDeleted, isTrue);
    });
  });

  group("erasure", () {
    test("deletePerson blanks every personal column and keeps id/sortKey/colorIndex", () async {
      final id = (await peopleService.createPerson(database: database).valueOrFail);
      await peopleService
          .updatePerson(
            database: database,
            personId: id,
            firstName: const Value("Clara"),
            lastName: const Value("Martin"),
            email: const Value("clara@example.com"),
            phone: const Value("0600000000"),
            addressLine1: const Value("1 rue de la Paix"),
            addressLine2: const Value("3e étage"),
            postalCode: const Value("75002"),
            city: const Value("Paris"),
            region: const Value("Île-de-France"),
            country: const Value("France"),
            colorIndex: const Value(3),
            birthDate: Value(DateTime(2000)),
            minorNotes: const Value("n/a"),
            maxDailyPresenceMinutes: const Value(480),
            isTransportAutonomous: const Value(true),
            accommodationNotes: const Value("Chez Camille"),
            travelNotes: const Value("Carte de fidélité 1234"),
            dietaryNotes: const Value("Végétarienne"),
            allergies: const Value("Arachides"),
            sizeTop: const Value("38"),
            sizeBottom: const Value("38"),
            sizeShoes: const Value("39"),
            hmcNotes: const Value("Cicatrice au menton"),
            imageRightsStatus: const Value(OcptImageRightsStatus.signed),
            imageRightsDate: Value(DateTime(2026)),
            notes: const Value("Ponctuelle"),
          )
          .okOrFail;

      final sortKeyBefore = (await readPerson(id)).sortKey;

      await peopleService.deletePerson(database: database, personId: id).okOrFail;

      final row = await readPerson(id);
      expect(row.isDeleted, isTrue);
      // Kept, since they aren't personal data.
      expect(row.id, id);
      expect(row.sortKey, sortKeyBefore);
      expect(row.colorIndex, 3);
      // Blanked, since they are personal data.
      expect(row.firstName, "");
      expect(row.lastName, "");
      expect(row.email, "");
      expect(row.phone, "");
      expect(row.addressLine1, "");
      expect(row.addressLine2, "");
      expect(row.postalCode, "");
      expect(row.city, "");
      expect(row.region, "");
      expect(row.country, "");
      expect(row.birthDate, isNull);
      expect(row.minorNotes, "");
      expect(row.maxDailyPresenceMinutes, isNull);
      expect(row.isTransportAutonomous, isNull);
      expect(row.accommodationNotes, "");
      expect(row.travelNotes, "");
      expect(row.dietaryNotes, "");
      expect(row.allergies, "");
      expect(row.sizeTop, "");
      expect(row.sizeBottom, "");
      expect(row.sizeShoes, "");
      expect(row.hmcNotes, "");
      expect(row.imageRightsStatus, OcptImageRightsStatus.notApplicable);
      expect(row.imageRightsDate, isNull);
      expect(row.imageRightsAssetId, isNull);
      expect(row.photoAssetId, isNull);
      expect(row.notes, "");
    });

    test("deletePerson erases the free text of the rows hanging off the person", () async {
      final id = (await peopleService.createPerson(database: database).valueOrFail);
      await peopleService
          .addPosition(
            database: database,
            personId: id,
            positionId: "soundEngineer",
            customLabel: "",
          )
          .maybeValueOrFail;
      await peopleService
          .addSkill(database: database, personId: id, label: "Permis B, allemand")
          .maybeValueOrFail;
      await peopleService
          .addUnavailability(
            database: database,
            personId: id,
            startDate: DateTime(2026, 8, 14),
            endDate: DateTime(2026, 8, 14),
            slot: OcptDayPartSlot.fullDay,
            reason: "Mariage de sa sœur",
          )
          .maybeValueOrFail;

      await peopleService.deletePerson(database: database, personId: id).okOrFail;

      // Tombstoned along with the person they hang off: they describe somebody who is gone.
      final positions = await (database.select(
        database.ocptPersonPositionsTable,
      )..where((row) => row.personId.equals(id))).get();
      final skills = await (database.select(
        database.ocptPersonSkillsTable,
      )..where((row) => row.personId.equals(id))).get();
      final unavailabilities = await (database.select(
        database.ocptPersonUnavailabilitiesTable,
      )..where((row) => row.personId.equals(id))).get();

      expect(positions.single.isDeleted, isTrue);
      expect(skills.single.isDeleted, isTrue);
      expect(unavailabilities.single.isDeleted, isTrue);

      // And the free text about the person is gone from the file, not merely unreachable: an
      // erasure is about what the `.ocpt` stops holding, whatever screen still reads it.
      expect(skills.single.label, "");
      expect(unavailabilities.single.reason, "");

      // A crew position describes the production rather than the person, and identifies nobody once
      // the row it hangs off holds no name, so it survives as it stood.
      expect(positions.single.positionId, "soundEngineer");
    });

    test("deletePerson takes back what the person had taken on", () async {
      final id = (await peopleService.createPerson(database: database).valueOrFail);
      final otherId = (await peopleService.createPerson(database: database).valueOrFail);
      await database
          .into(database.ocptTasksTable)
          .insert(
            OcptTasksTableCompanion.insert(
              id: "task-1",
              startDate: DateTime(2026, 4),
              deadline: DateTime(2026, 4, 12),
            ),
          );
      for (final (assigneeId, personId) in [("assignee-1", id), ("assignee-2", otherId)]) {
        await database
            .into(database.ocptTaskAssigneesTable)
            .insert(
              OcptTaskAssigneesTableCompanion.insert(
                id: assigneeId,
                taskId: "task-1",
                personId: personId,
              ),
            );
      }

      await peopleService.deletePerson(database: database, personId: id).okOrFail;

      final rows = await database.select(database.ocptTaskAssigneesTable).get();
      expect(
        {for (final row in rows) row.id: row.isDeleted},
        {"assignee-1": true, "assignee-2": false},
      );
    });

    test("deletePerson records the erasure in local_erasures", () async {
      final id = (await peopleService.createPerson(database: database).valueOrFail);

      await peopleService.deletePerson(database: database, personId: id).okOrFail;

      final erasure = await (database.select(
        database.ocptLocalErasuresTable,
      )..where((row) => row.personId.equals(id))).getSingle();
      expect(erasure.personId, id);
    });

    test("deletePerson twice is idempotent: one erasure row, no error", () async {
      final id = (await peopleService.createPerson(database: database).valueOrFail);

      await peopleService.deletePerson(database: database, personId: id).okOrFail;
      await peopleService.deletePerson(database: database, personId: id).okOrFail;

      final erasures = await (database.select(
        database.ocptLocalErasuresTable,
      )..where((row) => row.personId.equals(id))).get();
      expect(erasures, hasLength(1));
    });
  });

  group("referenced files", () {
    test("setPersonPhoto copies the picture and points the person at it", () async {
      final id = (await peopleService.createPerson(database: database).valueOrFail);

      final assetId = (await peopleService
          .setPersonPhoto(
            database: database,
            personId: id,
            projectFilePath: projectFile,
            image: testOwnedImage("clara.jpg"),
            label: "clara.jpg",
          )
          .valueOrFail);

      expect((await readPerson(id)).photoAssetId, assetId);

      final people = await peopleService
          .loadPeople(database: database, projectFilePath: projectFile)
          .valueOrFail;
      expect(people.single.photo?.label, "clara.jpg");
      expect(people.single.photo?.kind, OcptAssetKind.personPhoto);
    });

    test("a photo is written with its thumbnail, under a relative path with its digests", () async {
      final id = await peopleService.createPerson(database: database).valueOrFail;
      final image = testOwnedImage("clara.jpg");

      final assetId = await peopleService
          .setPersonPhoto(
            database: database,
            personId: id,
            projectFilePath: projectFile,
            image: image,
            label: "clara.jpg",
          )
          .valueOrFail;

      final row = await readAsset(assetId);
      expect(
        row.path,
        ocptOwnedImageRelativePath(assetId: assetId, contentDigest: image.contentDigest),
      );
      expect(row.contentDigest, image.contentDigest);
      expect(row.thumbnailDigest, image.thumbnailDigest);
      expect(row.byteLength, image.byteLength);
      expect(writtenFiles(), [row.path, ocptOwnedImageThumbnailPathOf(row.path)]..sort());
      expect(File(p.join(directory.path, row.path)).readAsBytesSync(), image.imageBytes);
    });

    test("a release is written as it is, with no thumbnail, under its own name", () async {
      final id = await peopleService.createPerson(database: database).valueOrFail;
      final document = testOwnedDocument("Release.pdf");

      final assetId = await peopleService
          .setImageRightsDocument(
            database: database,
            personId: id,
            projectFilePath: projectFile,
            document: document,
          )
          .valueOrFail;

      final row = await readAsset(assetId);
      expect(
        row.path,
        ocptOwnedDocumentRelativePath(
          assetId: assetId,
          contentDigest: document.contentDigest,
          extension: "pdf",
        ),
      );
      expect(row.label, "Release.pdf");
      expect(row.contentDigest, document.contentDigest);
      expect(row.thumbnailDigest, isNull);
      expect(row.byteLength, document.byteLength);
      expect(writtenFiles(), [row.path]);
      expect(File(p.join(directory.path, row.path)).readAsBytesSync(), document.bytes);
    });

    test("nothing is written for a person who is gone", () async {
      final id = await peopleService.createPerson(database: database).valueOrFail;
      await peopleService.deletePerson(database: database, personId: id).okOrFail;

      for (final personId in [id, "nobody"]) {
        expect(
          await peopleService
              .setPersonPhoto(
                database: database,
                personId: personId,
                projectFilePath: projectFile,
                image: testOwnedImage("clara.jpg"),
                label: "clara.jpg",
              )
              .maybeValueOrFail,
          isNull,
        );
        expect(
          await peopleService
              .setImageRightsDocument(
                database: database,
                personId: personId,
                projectFilePath: projectFile,
                document: testOwnedDocument("Release.pdf"),
              )
              .maybeValueOrFail,
          isNull,
        );
      }

      expect(writtenFiles(), isEmpty);
      expect(await database.select(database.ocptAssetsTable).get(), isEmpty);
    });

    test("referencing a second photo tombstones the first, an orphan being no history", () async {
      final id = (await peopleService.createPerson(database: database).valueOrFail);

      final firstId = (await peopleService
          .setPersonPhoto(
            database: database,
            personId: id,
            projectFilePath: projectFile,
            image: testOwnedImage("first.jpg"),
            label: "first.jpg",
          )
          .valueOrFail);
      final secondId = (await peopleService
          .setPersonPhoto(
            database: database,
            personId: id,
            projectFilePath: projectFile,
            image: testOwnedImage("second.jpg"),
            label: "second.jpg",
          )
          .valueOrFail);

      expect(await readAssetIsDeleted(firstId), isTrue);
      expect(await readAssetIsDeleted(secondId), isFalse);

      final people = await peopleService
          .loadPeople(database: database, projectFilePath: projectFile)
          .valueOrFail;
      expect(people.single.photo?.label, "second.jpg");
    });

    test("clearPersonPhoto tombstones the row and nulls the column", () async {
      final id = (await peopleService.createPerson(database: database).valueOrFail);
      final assetId = (await peopleService
          .setPersonPhoto(
            database: database,
            personId: id,
            projectFilePath: projectFile,
            image: testOwnedImage("clara.jpg"),
            label: "clara.jpg",
          )
          .valueOrFail);

      await peopleService.clearPersonPhoto(database: database, personId: id).okOrFail;

      expect(await readAssetIsDeleted(assetId), isTrue);
      expect((await readPerson(id)).photoAssetId, isNull);
      expect(
        (await peopleService
                .loadPeople(database: database, projectFilePath: projectFile)
                .valueOrFail)
            .single
            .photo,
        isNull,
      );
    });

    test("setImageRightsDocument never touches the status a release stands at", () async {
      final id = (await peopleService.createPerson(database: database).valueOrFail);
      await peopleService
          .updatePerson(
            database: database,
            personId: id,
            imageRightsStatus: const Value(OcptImageRightsStatus.toGenerate),
          )
          .okOrFail;

      await peopleService
          .setImageRightsDocument(
            database: database,
            personId: id,
            projectFilePath: projectFile,
            document: testOwnedDocument("cession.pdf"),
          )
          .maybeValueOrFail;

      // Filing a draft is not the same claim as filing a signature: the badge stays the only thing
      // that says where the release stands.
      final row = await readPerson(id);
      expect(row.imageRightsStatus, OcptImageRightsStatus.toGenerate);
      expect(row.imageRightsAssetId, isNotNull);

      final people = await peopleService
          .loadPeople(database: database, projectFilePath: projectFile)
          .valueOrFail;
      expect(people.single.imageRightsDocument?.label, "cession.pdf");
    });

    test("a person's photo and release are two references, not one", () async {
      final id = (await peopleService.createPerson(database: database).valueOrFail);

      await peopleService
          .setPersonPhoto(
            database: database,
            personId: id,
            projectFilePath: projectFile,
            image: testOwnedImage("clara.jpg"),
            label: "clara.jpg",
          )
          .maybeValueOrFail;
      await peopleService
          .setImageRightsDocument(
            database: database,
            personId: id,
            projectFilePath: projectFile,
            document: testOwnedDocument("cession.pdf"),
          )
          .maybeValueOrFail;

      // Referencing one must not tombstone the other: they are different columns of one row, and
      // the replacement rule is per column.
      final person =
          (await peopleService
                  .loadPeople(database: database, projectFilePath: projectFile)
                  .valueOrFail)
              .single;
      expect(person.photo?.label, "clara.jpg");
      expect(person.imageRightsDocument?.label, "cession.pdf");
    });

    test("a photo whose row was tombstoned behind its column resolves to null", () async {
      final id = (await peopleService.createPerson(database: database).valueOrFail);
      final assetId = (await peopleService
          .setPersonPhoto(
            database: database,
            personId: id,
            projectFilePath: projectFile,
            image: testOwnedImage("clara.jpg"),
            label: "clara.jpg",
          )
          .valueOrFail);

      await assetsService.removeAsset(database: database, assetId: assetId).okOrFail;

      // The column still names the row; the row is gone, and "no photo" is what that means.
      expect((await readPerson(id)).photoAssetId, assetId);
      expect(
        (await peopleService
                .loadPeople(database: database, projectFilePath: projectFile)
                .valueOrFail)
            .single
            .photo,
        isNull,
      );
    });

    test("deletePerson blanks the path of every file the person referenced", () async {
      final id = (await peopleService.createPerson(database: database).valueOrFail);
      final photoId = (await peopleService
          .setPersonPhoto(
            database: database,
            personId: id,
            projectFilePath: projectFile,
            image: testOwnedImage("clara-martin.jpg"),
            label: "clara-martin.jpg",
          )
          .valueOrFail);
      final documentId = (await peopleService
          .setImageRightsDocument(
            database: database,
            personId: id,
            projectFilePath: projectFile,
            document: testOwnedDocument("cession-clara-martin.pdf"),
          )
          .valueOrFail);

      await peopleService.deletePerson(database: database, personId: id).okOrFail;

      // A tombstone alone would leave the person's name, and where their photograph sits, written
      // in the file — an erasure is about what the `.ocpt` stops holding.
      for (final assetId in [photoId, documentId]) {
        final row = await readAsset(assetId);
        expect(row.isDeleted, isTrue);
        expect(row.path, isEmpty);
        expect(row.label, isEmpty);
      }
    });

    test("deletePerson uncasts the roles the person played, stamping each", () async {
      final id = await peopleService.createPerson(database: database).valueOrFail;
      final otherId = await peopleService.createPerson(database: database).valueOrFail;
      await database
          .into(database.ocptRolesTable)
          .insert(
            OcptRolesTableCompanion.insert(
              id: "role-1",
              name: "LÉA",
              kind: OcptRoleKind.speaking,
              personId: Value(id),
            ),
          );
      await database
          .into(database.ocptRolesTable)
          .insert(
            OcptRolesTableCompanion.insert(
              id: "role-2",
              name: "PAUL",
              kind: OcptRoleKind.speaking,
              personId: Value(otherId),
            ),
          );

      await peopleService.deletePerson(database: database, personId: id).okOrFail;

      final roles = {
        for (final row in await database.select(database.ocptRolesTable).get()) row.id: row,
      };
      expect(roles["role-1"]!.personId, isNull);
      expect(roles["role-2"]!.personId, otherId);
      final stamps = await database.select(database.ocptRowFieldVersionsTable).get();
      expect(
        stamps.where(
          (stamp) =>
              stamp.targetTableName == "roles" &&
              stamp.rowId == "role-1" &&
              stamp.columnName == "personId",
        ),
        hasLength(1),
      );
    });
  });

  group("positions, skills and unavailabilities", () {
    test("addPosition appends and loadPeople reads it back in order", () async {
      final personId = (await peopleService.createPerson(database: database).valueOrFail);

      await peopleService
          .addPosition(
            database: database,
            personId: personId,
            positionId: "director",
            customLabel: "",
          )
          .maybeValueOrFail;
      await peopleService
          .addPosition(database: database, personId: personId, positionId: "", customLabel: "Régie")
          .maybeValueOrFail;

      final people = await peopleService
          .loadPeople(database: database, projectFilePath: projectFile)
          .valueOrFail;
      final positions = people.single.positions;
      expect(positions.map((position) => position.positionId), ["director", ""]);
      expect(positions.map((position) => position.customLabel), ["", "Régie"]);
    });

    test("removePosition tombstones it and it disappears from loadPeople", () async {
      final personId = (await peopleService.createPerson(database: database).valueOrFail);
      final positionId = (await peopleService
          .addPosition(
            database: database,
            personId: personId,
            positionId: "director",
            customLabel: "",
          )
          .valueOrFail);

      await peopleService.removePosition(database: database, id: positionId).okOrFail;

      final people = await peopleService
          .loadPeople(database: database, projectFilePath: projectFile)
          .valueOrFail;
      expect(people.single.positions, isEmpty);
    });

    test("reorderPositions moves one by writing exactly one row", () async {
      final personId = (await peopleService.createPerson(database: database).valueOrFail);
      final ids = [
        for (var i = 0; i < 3; i++)
          (await peopleService
              .addPosition(
                database: database,
                personId: personId,
                positionId: "position$i",
                customLabel: "",
              )
              .valueOrFail),
      ];

      await peopleService
          .reorderPositions(
            database: database,
            personId: personId,
            orderedIds: [ids[1], ids[2], ids[0]],
          )
          .okOrFail;

      final people = await peopleService
          .loadPeople(database: database, projectFilePath: projectFile)
          .valueOrFail;
      expect(people.single.positions.map((position) => position.id), [ids[1], ids[2], ids[0]]);
    });

    test("skills round trip: add, update, reorder, remove", () async {
      final personId = (await peopleService.createPerson(database: database).valueOrFail);
      final firstId = (await peopleService
          .addSkill(database: database, personId: personId, label: "Permis B")
          .valueOrFail);
      final secondId = (await peopleService
          .addSkill(database: database, personId: personId, label: "Anglais")
          .valueOrFail);

      await peopleService
          .updateSkill(database: database, id: firstId, label: "Permis B et C1")
          .okOrFail;
      await peopleService
          .reorderSkills(database: database, personId: personId, orderedIds: [secondId, firstId])
          .okOrFail;

      var people = await peopleService
          .loadPeople(database: database, projectFilePath: projectFile)
          .valueOrFail;
      expect(people.single.skills.map((skill) => skill.id), [secondId, firstId]);
      expect(
        people.single.skills.singleWhere((skill) => skill.id == firstId).label,
        "Permis B et C1",
      );

      await peopleService.removeSkill(database: database, id: secondId).okOrFail;
      people = await peopleService
          .loadPeople(database: database, projectFilePath: projectFile)
          .valueOrFail;
      expect(people.single.skills.map((skill) => skill.id), [firstId]);
    });

    test("unavailabilities round trip: add, update, remove", () async {
      final personId = (await peopleService.createPerson(database: database).valueOrFail);
      final id = (await peopleService
          .addUnavailability(
            database: database,
            personId: personId,
            startDate: DateTime(2026, 8, 10),
            endDate: DateTime(2026, 8, 12),
            slot: OcptDayPartSlot.fullDay,
            reason: "Tournage d'un autre film",
          )
          .valueOrFail);

      await peopleService
          .updateUnavailability(
            database: database,
            id: id,
            slot: const Value(OcptDayPartSlot.custom),
            startMinute: const Value(14 * 60),
            endMinute: const Value(17 * 60 + 30),
          )
          .okOrFail;

      var people = await peopleService
          .loadPeople(database: database, projectFilePath: projectFile)
          .valueOrFail;
      final unavailability = people.single.unavailabilities.single;
      expect(unavailability.startDate, DateTime(2026, 8, 10));
      expect(unavailability.endDate, DateTime(2026, 8, 12));
      expect(unavailability.slot, OcptDayPartSlot.custom);
      expect(unavailability.startMinute, 14 * 60);
      expect(unavailability.endMinute, 17 * 60 + 30);
      expect(unavailability.reason, "Tournage d'un autre film");

      await peopleService.removeUnavailability(database: database, id: id).okOrFail;
      people = await peopleService
          .loadPeople(database: database, projectFilePath: projectFile)
          .valueOrFail;
      expect(people.single.unavailabilities, isEmpty);
    });
  });

  group("row-field-version stamps", () {
    test("createPerson stamps every column of the new row", () async {
      final personId = (await peopleService.createPerson(database: database).valueOrFail);

      final stamps = await readStamps();
      final person = await readPerson(personId);
      final ownStamps = {
        for (final entry in stamps.entries)
          if (entry.key.startsWith("people/$personId/")) entry.key: entry.value,
      };

      expect(ownStamps.keys, hasLength(person.toJson().length));
      for (final column in person.toJson().keys) {
        final stamp = ownStamps["people/$personId/$column"];
        expect(stamp, isNotNull, reason: "$column should be stamped");
        expect(stamp!.version, 1);
      }
    });

    test("updatePerson stamps only the columns that actually changed", () async {
      final personId = (await peopleService.createPerson(database: database).valueOrFail);
      // Clears what `createPerson` itself stamped, so only `updatePerson`'s own stamps remain.
      await database.delete(database.ocptRowFieldVersionsTable).go();

      await peopleService
          .updatePerson(
            database: database,
            personId: personId,
            firstName: const Value("Camille"),
            lastName: const Value("Ferrand"),
          )
          .okOrFail;

      final stamps = await readStamps();
      final ownKeys = stamps.keys.where((key) => key.startsWith("people/$personId/")).toSet();
      expect(ownKeys, {"people/$personId/firstName", "people/$personId/lastName"});
      expect(stamps["people/$personId/firstName"]!.version, 1);
      expect(stamps["people/$personId/lastName"]!.version, 1);

      // Writing the same values again touches nothing: there is nothing left to stamp.
      await peopleService
          .updatePerson(database: database, personId: personId, firstName: const Value("Camille"))
          .okOrFail;
      expect(await readStamps(), stamps);
    });

    test("deletePerson stamps isDeleted along with every blanked column", () async {
      final personId = (await peopleService.createPerson(database: database).valueOrFail);
      await peopleService
          .updatePerson(
            database: database,
            personId: personId,
            firstName: const Value("Camille"),
            email: const Value("camille@example.com"),
          )
          .okOrFail;
      await database.delete(database.ocptRowFieldVersionsTable).go();

      await peopleService.deletePerson(database: database, personId: personId).okOrFail;

      final stamps = await readStamps();
      final ownKeys = stamps.keys.where((key) => key.startsWith("people/$personId/")).toSet();
      expect(ownKeys, containsAll(["people/$personId/isDeleted", "people/$personId/firstName"]));
      expect(stamps["people/$personId/isDeleted"]!.version, 1);
      // A column already blank (never set) is left unchanged, and is therefore not restamped.
      expect(ownKeys.contains("people/$personId/city"), isFalse);
    });

    test("addPosition stamps every column of the new row", () async {
      final personId = (await peopleService.createPerson(database: database).valueOrFail);
      await database.delete(database.ocptRowFieldVersionsTable).go();

      final positionId = (await peopleService
          .addPosition(
            database: database,
            personId: personId,
            positionId: "director",
            customLabel: "",
          )
          .valueOrFail);

      final stamps = await readStamps();
      final row = await (database.select(
        database.ocptPersonPositionsTable,
      )..where((table) => table.id.equals(positionId))).getSingle();
      final ownStamps = {
        for (final entry in stamps.entries)
          if (entry.key.startsWith("person_positions/$positionId/")) entry.key: entry.value,
      };

      expect(ownStamps.keys, hasLength(row.toJson().length));
      for (final column in row.toJson().keys) {
        expect(ownStamps["person_positions/$positionId/$column"], isNotNull);
      }
    });
  });
}
