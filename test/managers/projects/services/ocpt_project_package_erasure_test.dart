// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:archive/archive_io.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_erased_files_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_package_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_referenced_file_adoption_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_manifest.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_parked_changeset_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../../ocpt_result_expectations.dart';

/// Answer that this device joined no project.
Future<OcptJoinedProjects> _noneJoined() async => const OcptJoinedProjects([]);

/// Run the test of what the package, and so the snapshot a joiner gets, keeps of an erasure.
void main() {
  // The sweep and the adoption log through `appLogger()`, which needs a global manager instance.
  setUpAll(() => OcptGlobalManager.instance);

  test('the package scrubs the conflicts and decisions about an erased person, and drops the '
      'parked changesets', () async {
    final directory = await Directory.systemTemp.createTemp('ocpt_package_erasure_');
    addTearDown(() => directory.delete(recursive: true));
    final projectPath = p.join(directory.path, 'movie.ocpt');
    final database = OcptProjectDatabase(File(projectPath));
    await database.into(database.ocptPeopleTable).insert(OcptPeopleTableCompanion.insert(id: 'p1'));
    await database.into(database.ocptPeopleTable).insert(OcptPeopleTableCompanion.insert(id: 'p2'));
    await database
        .into(database.ocptPersonErasuresTable)
        .insert(
          OcptPersonErasuresTableCompanion.insert(personId: 'p1', erasedAt: DateTime.utc(2026)),
        );
    await database
        .into(database.ocptTasksTable)
        .insert(
          OcptTasksTableCompanion.insert(
            id: 't1',
            startDate: DateTime.utc(2026),
            deadline: DateTime.utc(2026),
          ),
        );
    await database
        .into(database.ocptTaskAssigneesTable)
        .insert(OcptTaskAssigneesTableCompanion.insert(id: 'a1', taskId: 't1', personId: 'p1'));
    await database
        .into(database.ocptSyncConflictsTable)
        .insert(
          OcptSyncConflictsTableCompanion.insert(
            id: 'c-assignee',
            kind: OcptSyncConflictKind.fieldOverwritten,
            targetTableName: 'task_assignees',
            rowId: 'a1',
            loserText: const Value('who took it on'),
            detectedAt: DateTime.utc(2026),
          ),
        );
    for (final (id, rowId, value) in [
      ('c-person', 'p1', 'note about the person'),
      ('c-id', 'loc-1', '"p1"'),
      ('c-kept', 'p2', 'note about somebody else'),
    ]) {
      await database
          .into(database.ocptSyncConflictsTable)
          .insert(
            OcptSyncConflictsTableCompanion.insert(
              id: id,
              kind: OcptSyncConflictKind.fieldOverwritten,
              targetTableName: id == 'c-id' ? 'locations' : 'people',
              rowId: rowId,
              loserText: Value(value),
              detectedAt: DateTime.utc(2026),
            ),
          );
    }
    await database
        .into(database.ocptSyncConflictsTable)
        .insert(
          OcptSyncConflictsTableCompanion.insert(
            id: 'c-card',
            kind: OcptSyncConflictKind.editVersusDelete,
            targetTableName: 'locations',
            rowId: 'loc-2',
            loserText: Value(ocptEncodeFieldValues({'notes': 'keep me', 'contactPersonId': 'p1'})),
            detectedAt: DateTime.utc(2026),
          ),
        );
    await database
        .into(database.ocptSyncConflictDecisionsTable)
        .insert(
          OcptSyncConflictDecisionsTableCompanion.insert(
            id: 'd1',
            conflictId: 'c-person',
            choice: 'keep',
            outcomeText: const Value('decided about the person'),
            outcomeDigest: 'x',
            deviceId: 'device-a',
            decidedAt: DateTime.utc(2026),
          ),
        );
    await database
        .into(database.ocptSyncParkedChangesetsTable)
        .insert(
          OcptSyncParkedChangesetsTableCompanion.insert(
            relayId: 'r',
            sequence: 1,
            changesetId: 'c',
            originDeviceId: 'z',
            payload: Uint8List.fromList('person p1'.codeUnits),
            reason: OcptParkedChangesetReason.newerPeer,
            parkedAt: DateTime.utc(2026),
          ),
        );
    await database.close();

    final packagePath = p.join(directory.path, 'movie.ocptpkg');
    await const OcptProjectPackageService(logger: SilentLogger()).writePackage(
      deviceId: 'test-device',
      projectFilePath: projectPath,
      packageFilePath: packagePath,
      projectName: 'Movie',
      appVersion: '0.1.0',
      exportedAt: DateTime.utc(2026),
      joinedProjects: const OcptJoinedProjects([]),
    );
    final entry = ZipDecoder()
        .decodeStream(InputFileStream(packagePath))
        .files
        .firstWhere((file) => file.name == ocptPackageDatabaseEntry);
    final stagedPath = p.join(directory.path, 'staged.sqlite');
    File(stagedPath).writeAsBytesSync(entry.content);
    final staged = sqlite3.open(stagedPath);
    addTearDown(staged.dispose);

    final conflicts = {
      for (final row in staged.select('SELECT id, loser_text, is_deleted FROM sync_conflicts'))
        row['id'] as String: (row['loser_text'] as String, row['is_deleted'] as int),
    };
    expect(conflicts['c-person'], ('', 1));
    expect(conflicts['c-id'], ('', 1));
    expect(conflicts['c-assignee'], ('', 1));
    expect(conflicts['c-card'], (ocptEncodeFieldValues({'notes': 'keep me'}), 0));
    expect(conflicts['c-kept'], ('note about somebody else', 0));
    final decision = staged.select('SELECT outcome_text, is_deleted FROM sync_conflict_decisions');
    expect(decision.single['outcome_text'], '');
    expect(decision.single['is_deleted'], 1);
    expect(staged.select('SELECT * FROM sync_parked_changesets'), isEmpty);
    expect(staged.select('SELECT * FROM person_erasures'), hasLength(1));
  });

  test("neither the package nor a joiner's copy carries the files of an erased person", () async {
    final directory = await Directory.systemTemp.createTemp('ocpt_package_erased_files_');
    addTearDown(() => directory.delete(recursive: true));
    final projectPath = p.join(directory.path, 'movie.ocpt');
    final database = OcptProjectDatabase(File(projectPath));
    await database.into(database.ocptPeopleTable).insert(OcptPeopleTableCompanion.insert(id: 'p1'));
    await database
        .into(database.ocptPersonErasuresTable)
        .insert(
          OcptPersonErasuresTableCompanion.insert(personId: 'p1', erasedAt: DateTime.utc(2026)),
        );
    await database
        .into(database.ocptAssetsTable)
        .insert(
          OcptAssetsTableCompanion.insert(
            id: 'photo',
            kind: OcptAssetKind.personPhoto,
            path: '',
            personId: const Value('p1'),
            contentDigest: const Value('0123456789abcdef'),
            addedAt: DateTime.utc(2026),
            isDeleted: const Value(true),
          ),
        );
    await database.close();
    // A file not swept yet is still in the folder.
    File(p.join(directory.path, 'assets', 'photo', '0123456789abcdef.jpg'))
      ..createSync(recursive: true)
      ..writeAsStringSync('face');

    for (final leavesOutDigestedFiles in [false, true]) {
      final packagePath = p.join(directory.path, '$leavesOutDigestedFiles.ocptpkg');
      await const OcptProjectPackageService(logger: SilentLogger()).writePackage(
        deviceId: 'test-device',
        projectFilePath: projectPath,
        packageFilePath: packagePath,
        projectName: 'Movie',
        appVersion: '0.1.0',
        exportedAt: DateTime.utc(2026),
        leavesOutDigestedFiles: leavesOutDigestedFiles,
        joinedProjects: const OcptJoinedProjects([]),
      );
      final names = [
        for (final file in ZipDecoder().decodeStream(InputFileStream(packagePath)).files) file.name,
      ];

      expect(names.where((name) => name.startsWith('assets/')), isEmpty);
    }
  });

  test('erasing a person also removes what an import unpacked under its own name', () async {
    final directory = await Directory.systemTemp.createTemp('ocpt_imported_erasure_');
    addTearDown(() => directory.delete(recursive: true));
    final source = Directory(p.join(directory.path, 'source'))..createSync();
    final projectPath = p.join(source.path, 'movie.ocpt');
    final original = OcptProjectDatabase(File(projectPath));
    await original.into(original.ocptPeopleTable).insert(OcptPeopleTableCompanion.insert(id: 'p1'));
    for (final (id, kind, name) in [
      ('release', OcptAssetKind.document, 'Release Ana.PDF'),
      ('photo', OcptAssetKind.personPhoto, 'Ana.heic'),
    ]) {
      final file = File(p.join(source.path, name))..writeAsStringSync(name);
      await original
          .into(original.ocptAssetsTable)
          .insert(
            OcptAssetsTableCompanion.insert(
              id: id,
              kind: kind,
              path: file.path,
              personId: const Value('p1'),
              addedAt: DateTime.utc(2026),
            ),
          );
    }
    await original.close();

    const packages = OcptProjectPackageService(logger: SilentLogger());
    final packagePath = p.join(directory.path, 'movie.ocptpkg');
    await packages.writePackage(
      deviceId: 'test-device',
      projectFilePath: projectPath,
      packageFilePath: packagePath,
      projectName: 'Movie',
      appVersion: '0.1.0',
      exportedAt: DateTime.utc(2026),
      joinedProjects: const OcptJoinedProjects([]),
    );
    final destination = Directory(p.join(directory.path, 'imported'))..createSync();
    final imported = await packages.readPackage(
      packageFilePath: packagePath,
      parentDirectoryPath: destination.path,
    );
    final importedPath = imported.value!.projectFilePath;
    final database = OcptProjectDatabase(File(importedPath));
    addTearDown(database.close);

    List<String> filesUnder(String assetId) {
      final folder = Directory(p.join(p.dirname(importedPath), 'assets', assetId));

      return folder.existsSync()
          ? [for (final entry in folder.listSync()) p.basename(entry.path)]
          : const [];
    }

    await OcptReferencedFileAdoptionService(
      logger: const SilentLogger(),
      deviceId: () async => 'test-device',
      joinedProjects: _noneJoined,
    ).adopt(database: database, projectFilePath: importedPath).valueOrFail;
    expect(filesUnder('release'), hasLength(2), reason: 'the unpacked file and the owned copy');
    expect(filesUnder('photo'), ['Ana.heic']);

    await database
        .into(database.ocptPersonErasuresTable)
        .insert(
          OcptPersonErasuresTableCompanion.insert(personId: 'p1', erasedAt: DateTime.utc(2026)),
        );
    await database
        .update(database.ocptAssetsTable)
        .write(const OcptAssetsTableCompanion(path: Value(''), isDeleted: Value(true)));
    await const OcptErasedFilesService(logger: SilentLogger())
        .sweep(database: database, projectFilePath: importedPath)
        .valueOrFail;

    expect(filesUnder('release'), isEmpty);
    expect(filesUnder('photo'), isEmpty);
    expect(File(p.join(source.path, 'Release Ana.PDF')).existsSync(), isTrue);
  });
}
