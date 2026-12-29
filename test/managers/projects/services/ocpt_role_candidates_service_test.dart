// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_people_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_candidates_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_index_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_candidate_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_candidate_status_lead.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';

import '../../../ocpt_result_expectations.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// Run the tests of [OcptRoleCandidatesService].
void main() {
  // Refusing a write on a previewed version logs through appLogger(), which requires a global
  // manager instance to be set; merely accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  Future<String> testDeviceId() async => "test-device";
  final assetsService = OcptAssetsService(logger: const SilentLogger(), deviceId: testDeviceId);
  final candidatesService = OcptRoleCandidatesService(
    logger: const SilentLogger(),
    deviceId: testDeviceId,
  );
  final roleIndexService = OcptRoleIndexService(
    logger: const SilentLogger(),
    elementsService: OcptElementsService(
      logger: const SilentLogger(),
      assetsService: assetsService,
      deviceId: testDeviceId,
      joinedProjects: _noneJoined,
    ),
    roleCandidatesService: candidatesService,
    deviceId: testDeviceId,
  );
  final peopleService = OcptPeopleService(
    logger: const SilentLogger(),
    deviceId: testDeviceId,
    assetsService: assetsService,
    roleCandidatesService: candidatesService,
    joinedProjects: _noneJoined,
  );

  late OcptProjectDatabase database;

  setUp(() {
    database = OcptProjectDatabase.memory();
  });

  tearDown(() async {
    await database.close();
  });

  /// Inserts the role [id] named [name] and returns its id.
  Future<String> createRole(String id, {String name = "CLARA"}) async {
    await database
        .into(database.ocptRolesTable)
        .insert(
          OcptRolesTableCompanion.insert(
            id: id,
            name: name,
            kind: OcptRoleKind.speaking,
            sortKey: Value(id),
          ),
        );

    return id;
  }

  /// Inserts the person [id] called [firstName] and returns their id.
  Future<String> createPerson(String id, {String firstName = "Camille"}) async {
    await database
        .into(database.ocptPeopleTable)
        .insert(OcptPeopleTableCompanion.insert(id: id, firstName: Value(firstName)));

    return id;
  }

  /// The candidacy row [id], tombstoned or not.
  Future<OcptRoleCandidateRow> readCandidate(String id) => (database.select(
    database.ocptRoleCandidatesTable,
  )..where((row) => row.id.equals(id))).getSingle();

  /// Every version stamp the project currently holds, keyed by `<table>/<row>/<column>` — the same
  /// shape `OcptShotListService`'s own stamping tests read `row_field_versions` back through.
  Future<Map<String, OcptRowFieldVersionRow>> readStamps() async => {
    for (final stamp in await database.select(database.ocptRowFieldVersionsTable).get())
      "${stamp.targetTableName}/${stamp.rowId}/${stamp.columnName}": stamp,
  };

  /// Every live candidacy row of the project, in `sortKey` order.
  Future<List<OcptRoleCandidateRow>> readCandidates() =>
      (database.select(database.ocptRoleCandidatesTable)
            ..where((row) => row.isDeleted.equals(false))
            ..orderBy([(row) => OrderingTerm.asc(row.sortKey)]))
          .get();

  /// The person role [roleId] is cast with, or null while it is uncast.
  Future<String?> readCasting(String roleId) async => (await (database.select(
    database.ocptRolesTable,
  )..where((row) => row.id.equals(roleId))).getSingle()).personId;

  group("candidates CRUD and ordering", () {
    test("addCandidate appends after the role's other candidates", () async {
      await createRole("role-1");
      await createPerson("person-1");
      await createPerson("person-2");

      final firstId = await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .maybeValueOrFail;
      final secondId = await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-2")
          .maybeValueOrFail;

      expect((await readCandidates()).map((row) => row.id), [firstId, secondId]);
      expect((await readCandidate(firstId!)).status, OcptRoleCandidateStatus.spotted);
      expect((await readCandidate(firstId)).auditionedOn, isNull);
    });

    test("addCandidate on a pair the role already carries is a no-op", () async {
      await createRole("role-1");
      await createPerson("person-1");

      final firstId = await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .maybeValueOrFail;
      final againId = await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .maybeValueOrFail;

      expect(againId, firstId);
      expect(await readCandidates(), hasLength(1));
    });

    test("addCandidate revives a removed candidacy, notes and status included", () async {
      await createRole("role-1");
      await createPerson("person-1");

      final id = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .valueOrFail);
      await candidatesService
          .updateCandidate(database: database, candidateId: id, notes: const Value("Très juste"))
          .okOrFail;
      await candidatesService
          .setStatus(
            database: database,
            candidateId: id,
            status: OcptRoleCandidateStatus.shortlisted,
          )
          .okOrFail;
      await candidatesService.removeCandidate(database: database, candidateId: id).okOrFail;

      final revivedId = await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .maybeValueOrFail;

      expect(revivedId, id);
      final revived = await readCandidate(id);
      expect(revived.isDeleted, isFalse);
      expect(revived.notes, "Très juste");
      expect(revived.status, OcptRoleCandidateStatus.shortlisted);
    });

    test("the same person seen for two parts is two candidacies", () async {
      await createRole("role-1");
      await createRole("role-2", name: "MARC");
      await createPerson("person-1");

      final firstId = await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .maybeValueOrFail;
      final secondId = await candidatesService
          .addCandidate(database: database, roleId: "role-2", personId: "person-1")
          .maybeValueOrFail;

      expect(secondId, isNot(firstId));
      expect(await readCandidates(), hasLength(2));
    });

    test("updateCandidate writes the date and the notes, and nothing else", () async {
      await createRole("role-1");
      await createPerson("person-1");
      final id = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .valueOrFail);

      await candidatesService
          .updateCandidate(
            database: database,
            candidateId: id,
            auditionedOn: Value(DateTime.utc(2026, 2, 12)),
            notes: const Value("Fragile, exactly right"),
          )
          .okOrFail;

      final candidate = await readCandidate(id);
      expect(candidate.auditionedOn, DateTime.utc(2026, 2, 12));
      expect(candidate.notes, "Fragile, exactly right");
      expect(candidate.status, OcptRoleCandidateStatus.spotted);
    });

    test("reorderCandidate writes exactly one row", () async {
      await createRole("role-1");
      await createPerson("person-1");
      await createPerson("person-2");
      await createPerson("person-3");

      final firstId = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .valueOrFail);
      final secondId = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-2")
          .valueOrFail);
      final thirdId = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-3")
          .valueOrFail);

      final untouchedSortKey = (await readCandidate(secondId)).sortKey;

      await candidatesService
          .reorderCandidate(
            database: database,
            roleId: "role-1",
            candidateId: thirdId,
            newPosition: 0,
          )
          .okOrFail;

      expect((await readCandidates()).map((row) => row.id), [thirdId, firstId, secondId]);
      expect((await readCandidate(secondId)).sortKey, untouchedSortKey);
    });

    test("removeCandidate tombstones the candidacy and leaves the person alone", () async {
      await createRole("role-1");
      await createPerson("person-1");
      final id = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .valueOrFail);

      await candidatesService.removeCandidate(database: database, candidateId: id).okOrFail;

      expect((await readCandidate(id)).isDeleted, isTrue);
      final person = await (database.select(
        database.ocptPeopleTable,
      )..where((row) => row.id.equals("person-1"))).getSingle();
      expect(person.isDeleted, isFalse);
    });
  });

  group("the retained rule", () {
    late String firstCandidateId;
    late String secondCandidateId;

    setUp(() async {
      await createRole("role-1");
      await createPerson("person-1");
      await createPerson("person-2", firstName: "Sam");

      firstCandidateId = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .valueOrFail);
      secondCandidateId = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-2")
          .valueOrFail);
    });

    test("retaining a candidate casts the part with them", () async {
      await candidatesService
          .retainCandidate(database: database, candidateId: firstCandidateId)
          .okOrFail;

      expect((await readCandidate(firstCandidateId)).status, OcptRoleCandidateStatus.retained);
      expect(await readCasting("role-1"), "person-1");
    });

    test("retaining a candidate turns every other one still in the running down", () async {
      // The part is cast: the people who were still possibilities did not get it, and the row
      // says so rather than leaving them at the status they happened to hold when it was decided.
      await candidatesService
          .setStatus(
            database: database,
            candidateId: secondCandidateId,
            status: OcptRoleCandidateStatus.shortlisted,
          )
          .okOrFail;

      await candidatesService
          .retainCandidate(database: database, candidateId: firstCandidateId)
          .okOrFail;

      expect((await readCandidate(firstCandidateId)).status, OcptRoleCandidateStatus.retained);
      expect((await readCandidate(secondCandidateId)).status, OcptRoleCandidateStatus.notRetained);
    });

    test("every status still in the running is turned down by a retaining", () async {
      for (final status in OcptRoleCandidateStatus.values.where(
        (status) => status.isStillALead && status != OcptRoleCandidateStatus.retained,
      )) {
        await candidatesService
            .setStatus(database: database, candidateId: secondCandidateId, status: status)
            .okOrFail;

        await candidatesService
            .retainCandidate(database: database, candidateId: firstCandidateId)
            .okOrFail;

        expect(
          (await readCandidate(secondCandidateId)).status,
          OcptRoleCandidateStatus.notRetained,
          reason: "for $status",
        );
      }
    });

    test("a candidate already out of the running keeps the status that says how", () async {
      // The three closed statuses are three different facts, and none of them is "we turned them
      // down": somebody who declined did not lose the part to this casting, they were out of it
      // before it was decided.
      for (final status in OcptRoleCandidateStatus.values.where((status) => !status.isStillALead)) {
        await candidatesService
            .setStatus(database: database, candidateId: secondCandidateId, status: status)
            .okOrFail;

        await candidatesService
            .retainCandidate(database: database, candidateId: firstCandidateId)
            .okOrFail;

        expect((await readCandidate(secondCandidateId)).status, status, reason: "for $status");
      }
    });

    test("retaining a second candidate turns the first down and recasts the part", () async {
      await candidatesService
          .retainCandidate(database: database, candidateId: firstCandidateId)
          .okOrFail;
      await candidatesService
          .retainCandidate(database: database, candidateId: secondCandidateId)
          .okOrFail;

      expect((await readCandidate(firstCandidateId)).status, OcptRoleCandidateStatus.notRetained);
      expect((await readCandidate(secondCandidateId)).status, OcptRoleCandidateStatus.retained);
      expect(await readCasting("role-1"), "person-2");
    });

    test("dropping the retained candidate does not bring the turned-down ones back", () async {
      await candidatesService
          .retainCandidate(database: database, candidateId: firstCandidateId)
          .okOrFail;
      expect((await readCandidate(secondCandidateId)).status, OcptRoleCandidateStatus.notRetained);

      await candidatesService
          .unretainCandidate(database: database, candidateId: firstCandidateId)
          .okOrFail;

      // The cast column comes back, the other rows do not: what each of them held before the
      // retaining is recorded nowhere, and this service guesses nothing.
      expect(await readCasting("role-1"), isNull);
      expect((await readCandidate(secondCandidateId)).status, OcptRoleCandidateStatus.notRetained);
    });

    test("dropping the retained candidate leaves the part uncast", () async {
      await candidatesService
          .retainCandidate(database: database, candidateId: firstCandidateId)
          .okOrFail;

      await candidatesService
          .unretainCandidate(database: database, candidateId: firstCandidateId)
          .okOrFail;

      expect((await readCandidate(firstCandidateId)).status, OcptRoleCandidateStatus.seen);
      expect(await readCasting("role-1"), isNull);
    });

    test("any status taken away from the retained one clears the casting too", () async {
      // Every one of them, not a listed few: the cast column was written by exactly the status
      // being taken away, so leaving it for any reason at all has to give the column back.
      for (final status in OcptRoleCandidateStatus.values.where(
        (status) => status != OcptRoleCandidateStatus.retained,
      )) {
        await candidatesService
            .retainCandidate(database: database, candidateId: firstCandidateId)
            .okOrFail;
        expect(await readCasting("role-1"), isNotNull, reason: "before moving to $status");

        await candidatesService
            .setStatus(database: database, candidateId: firstCandidateId, status: status)
            .okOrFail;

        expect((await readCandidate(firstCandidateId)).status, status);
        expect(await readCasting("role-1"), isNull, reason: "after moving to $status");
      }
    });

    test(
      "turning the retained candidate down uncasts the part, as any other move away does",
      () async {
        // `notRetained` is the mirror of `retained` and the likeliest way a production changes its
        // mind, so it gets its own case beside the walk above rather than only being one of its
        // iterations.
        await candidatesService
            .retainCandidate(database: database, candidateId: firstCandidateId)
            .okOrFail;

        await candidatesService
            .setStatus(
              database: database,
              candidateId: firstCandidateId,
              status: OcptRoleCandidateStatus.notRetained,
            )
            .okOrFail;

        expect((await readCandidate(firstCandidateId)).status, OcptRoleCandidateStatus.notRetained);
        expect(await readCasting("role-1"), isNull);
      },
    );

    test("removing the retained candidate leaves the part uncast", () async {
      await candidatesService
          .retainCandidate(database: database, candidateId: firstCandidateId)
          .okOrFail;

      await candidatesService
          .removeCandidate(database: database, candidateId: firstCandidateId)
          .okOrFail;

      expect((await readCandidate(firstCandidateId)).isDeleted, isTrue);
      expect(await readCasting("role-1"), isNull);
    });

    test("removing a candidate nobody retained leaves the casting alone", () async {
      await candidatesService
          .retainCandidate(database: database, candidateId: firstCandidateId)
          .okOrFail;

      await candidatesService
          .removeCandidate(database: database, candidateId: secondCandidateId)
          .okOrFail;

      expect(await readCasting("role-1"), "person-1");
    });

    test("a part cast by hand keeps its candidates, and they keep their hands off it", () async {
      // The role sheet's own picker, which writes `roles.personId` alone and touches no candidacy.
      await roleIndexService
          .updateRole(database: database, roleId: "role-1", personId: const Value("person-1"))
          .okOrFail;

      await candidatesService
          .setStatus(
            database: database,
            candidateId: secondCandidateId,
            status: OcptRoleCandidateStatus.declined,
          )
          .okOrFail;

      expect(await readCasting("role-1"), "person-1");
      expect((await readCandidate(firstCandidateId)).status, OcptRoleCandidateStatus.spotted);
    });

    test("retaining a candidate of one part leaves another part's casting alone", () async {
      await createRole("role-2", name: "MARC");
      final otherCandidateId = (await candidatesService
          .addCandidate(database: database, roleId: "role-2", personId: "person-1")
          .valueOrFail);
      await candidatesService
          .retainCandidate(database: database, candidateId: otherCandidateId)
          .okOrFail;

      await candidatesService
          .retainCandidate(database: database, candidateId: firstCandidateId)
          .okOrFail;

      expect((await readCandidate(otherCandidateId)).status, OcptRoleCandidateStatus.retained);
      expect(await readCasting("role-2"), "person-1");
      expect(await readCasting("role-1"), "person-1");
    });

    test("setStatus on a candidacy that isn't there writes nothing", () async {
      await candidatesService
          .retainCandidate(database: database, candidateId: firstCandidateId)
          .okOrFail;

      await candidatesService
          .setStatus(
            database: database,
            candidateId: "nobody",
            status: OcptRoleCandidateStatus.retained,
          )
          .okOrFail;

      expect((await readCandidate(firstCandidateId)).status, OcptRoleCandidateStatus.retained);
      expect(await readCasting("role-1"), "person-1");
    });
  });

  group("the cascades", () {
    test("deleting a role carries its candidates off, and leaves the people", () async {
      await createRole("role-1");
      await createPerson("person-1");
      final candidateId = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .valueOrFail);

      await roleIndexService.deleteRole(database: database, roleId: "role-1").okOrFail;

      expect((await readCandidate(candidateId)).isDeleted, isTrue);
      final person = await (database.select(
        database.ocptPeopleTable,
      )..where((row) => row.id.equals("person-1"))).getSingle();
      expect(person.isDeleted, isFalse);
    });

    test("erasing a person tombstones their candidacies and blanks the notes", () async {
      await createRole("role-1");
      await createRole("role-2", name: "MARC");
      await createPerson("person-1");
      await createPerson("person-2", firstName: "Sam");

      final erasedCandidateId = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .valueOrFail);
      await candidatesService
          .updateCandidate(
            database: database,
            candidateId: erasedCandidateId,
            auditionedOn: Value(DateTime.utc(2026, 2, 12)),
            notes: const Value("Fragile, exactly right for the part"),
          )
          .okOrFail;
      final otherCandidateId = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-2")
          .valueOrFail);
      // A second part the same erased person was seen for: every candidacy of theirs goes, not
      // only the first one found.
      final secondPartCandidateId = (await candidatesService
          .addCandidate(database: database, roleId: "role-2", personId: "person-1")
          .valueOrFail);

      await peopleService.deletePerson(database: database, personId: "person-1").okOrFail;

      final erased = await readCandidate(erasedCandidateId);
      expect(erased.isDeleted, isTrue);
      expect(erased.notes, isEmpty);
      // The status and the date say nothing about somebody the row no longer names, and nothing in
      // this schema is ever hard-deleted.
      expect(erased.auditionedOn, DateTime.utc(2026, 2, 12));
      expect((await readCandidate(secondPartCandidateId)).isDeleted, isTrue);

      // Somebody else's candidacy for the same part is untouched.
      final other = await readCandidate(otherCandidateId);
      expect(other.isDeleted, isFalse);
    });

    test("erasing the person a part is cast with uncasts the part", () async {
      await createRole("role-1");
      await createPerson("person-1");
      final candidateId = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .valueOrFail);
      await candidatesService
          .retainCandidate(database: database, candidateId: candidateId)
          .okOrFail;

      await peopleService.deletePerson(database: database, personId: "person-1").okOrFail;

      expect(await readCasting("role-1"), isNull);
    });
  });

  group("loading", () {
    test("joins each candidacy with the person it names, in sortKey order", () async {
      await createRole("role-1");
      await createPerson("person-1");
      await createPerson("person-2", firstName: "Sam");
      final firstId = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .valueOrFail);
      final secondId = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-2")
          .valueOrFail);

      final people = await peopleService
          .loadPeople(database: database, projectFilePath: '/projects/test.ocpt')
          .valueOrFail;
      final candidatesByRoleId = await candidatesService
          .loadCandidatesByRoleId(database: database, people: people)
          .valueOrFail;

      final candidates = candidatesByRoleId["role-1"]!;
      expect(candidates.map((candidate) => candidate.id), [firstId, secondId]);
      expect(candidates.first.person.firstName, "Camille");
      expect(candidates.last.person.firstName, "Sam");
      expect(candidates.first.isRetained, isFalse);
    });

    test("leaves out a candidacy whose person is gone, and every tombstoned one", () async {
      await createRole("role-1");
      await createPerson("person-1");
      await createPerson("person-2", firstName: "Sam");
      await createPerson("person-3", firstName: "Alex");
      final keptId = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .valueOrFail);
      final erasedPersonCandidateId = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-2")
          .valueOrFail);
      final removedId = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-3")
          .valueOrFail);

      await candidatesService.removeCandidate(database: database, candidateId: removedId).okOrFail;
      await peopleService.deletePerson(database: database, personId: "person-2").okOrFail;

      final candidatesByRoleId = await candidatesService
          .loadCandidatesByRoleId(
            database: database,
            people: await peopleService
                .loadPeople(database: database, projectFilePath: '/projects/test.ocpt')
                .valueOrFail,
          )
          .valueOrFail;

      expect(candidatesByRoleId["role-1"]!.map((candidate) => candidate.id), [keptId]);
      expect(erasedPersonCandidateId, isNot(keptId));
    });
  });

  group("a previewed version", () {
    test("refuses every write, and writes nothing at all", () async {
      final preview = OcptProjectDatabase.memory(isPreview: true);
      await preview
          .into(preview.ocptRolesTable)
          .insert(
            OcptRolesTableCompanion.insert(
              id: "role-1",
              name: "CLARA",
              kind: OcptRoleKind.speaking,
            ),
          );
      await preview
          .into(preview.ocptPeopleTable)
          .insert(OcptPeopleTableCompanion.insert(id: "person-1"));

      final candidateId = await candidatesService
          .addCandidate(database: preview, roleId: "role-1", personId: "person-1")
          .maybeValueOrFail;

      expect(candidateId, isNull);
      expect(await preview.select(preview.ocptRoleCandidatesTable).get(), isEmpty);

      await preview.close();
    });

    test("refuses to retain, so the previewed casting can't move", () async {
      final preview = OcptProjectDatabase.memory(isPreview: true);
      await preview
          .into(preview.ocptRolesTable)
          .insert(
            OcptRolesTableCompanion.insert(
              id: "role-1",
              name: "CLARA",
              kind: OcptRoleKind.speaking,
            ),
          );
      await preview
          .into(preview.ocptPeopleTable)
          .insert(OcptPeopleTableCompanion.insert(id: "person-1"));
      await preview
          .into(preview.ocptRoleCandidatesTable)
          .insert(
            OcptRoleCandidatesTableCompanion.insert(
              id: "candidate-1",
              roleId: "role-1",
              personId: "person-1",
            ),
          );

      await candidatesService
          .retainCandidate(database: preview, candidateId: "candidate-1")
          .okOrFail;

      final candidate = await preview.select(preview.ocptRoleCandidatesTable).getSingle();
      expect(candidate.status, OcptRoleCandidateStatus.seen);
      final role = await preview.select(preview.ocptRolesTable).getSingle();
      expect(role.personId, isNull);

      await preview.close();
    });
  });

  group("row-field-version stamps", () {
    test("addCandidate stamps every column of the new row, the defaults at the floor", () async {
      await createRole("role-1");
      await createPerson("person-1");

      final candidateId = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .valueOrFail);

      final stamps = await readStamps();
      final candidate = await readCandidate(candidateId);
      final ownStamps = {
        for (final entry in stamps.entries)
          if (entry.key.startsWith("role_candidates/$candidateId/")) entry.key: entry.value,
      };

      expect(ownStamps.keys, hasLength(candidate.toJson().length));
      for (final column in candidate.toJson().keys) {
        final stamp = ownStamps["role_candidates/$candidateId/$column"];
        expect(stamp, isNotNull, reason: "$column should be stamped");
        // What nobody typed is a floor, which never beats what somebody types.
        const floors = {"status", "notes", "sortKey", "auditionedOn"};
        expect(stamp!.version, floors.contains(column) ? 0 : 1, reason: column);
      }
    });

    test("updateCandidate stamps only the columns that actually changed", () async {
      await createRole("role-1");
      await createPerson("person-1");
      final candidateId = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .valueOrFail);
      await database.delete(database.ocptRowFieldVersionsTable).go();

      await candidatesService
          .updateCandidate(
            database: database,
            candidateId: candidateId,
            notes: const Value("Bonne présence"),
          )
          .okOrFail;

      final stamps = await readStamps();
      expect(stamps.keys.where((key) => key.startsWith("role_candidates/$candidateId/")).toSet(), {
        "role_candidates/$candidateId/notes",
      });

      // Writing the same value again touches nothing: there is nothing left to stamp.
      await candidatesService
          .updateCandidate(
            database: database,
            candidateId: candidateId,
            notes: const Value("Bonne présence"),
          )
          .okOrFail;
      expect(await readStamps(), stamps);
    });

    test("removeCandidate stamps isDeleted on the candidacy", () async {
      await createRole("role-1");
      await createPerson("person-1");
      final candidateId = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .valueOrFail);
      await database.delete(database.ocptRowFieldVersionsTable).go();

      await candidatesService
          .removeCandidate(database: database, candidateId: candidateId)
          .okOrFail;

      final stamps = await readStamps();
      expect(stamps.keys.where((key) => key.startsWith("role_candidates/$candidateId/")).toSet(), {
        "role_candidates/$candidateId/isDeleted",
      });
    });

    test("retainCandidate stamps the role's personId along with the candidacy's status", () async {
      await createRole("role-1");
      await createPerson("person-1");
      final candidateId = (await candidatesService
          .addCandidate(database: database, roleId: "role-1", personId: "person-1")
          .valueOrFail);
      await database.delete(database.ocptRowFieldVersionsTable).go();

      await candidatesService
          .retainCandidate(database: database, candidateId: candidateId)
          .okOrFail;

      final stamps = await readStamps();
      expect(stamps["role_candidates/$candidateId/status"]!.version, 1);
      expect(stamps["roles/role-1/personId"]!.version, 1);
    });
  });
}
