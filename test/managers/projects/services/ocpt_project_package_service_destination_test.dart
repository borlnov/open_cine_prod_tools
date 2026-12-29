// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';

import 'package:act_test_utility/act_test_utility.dart';
import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_package_destination_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_package_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/types/ocpt_page_format.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_package_status.dart';
import 'package:path/path.dart' as p;

/// Run the tests of where [OcptProjectPackageService.readPackage] unpacks a package.
void main() {
  // The service reports its soft failures through appLogger(), which requires a global manager
  // instance to be set; merely accessing it creates the (otherwise unused) singleton.
  setUpAll(() => OcptGlobalManager.instance);

  const service = OcptProjectPackageService(logger: SilentLogger());

  late Directory workspace;
  late String packagePath;
  late Directory importsParent;

  setUp(() async {
    workspace = Directory.systemTemp.createTempSync("ocpt_package_destination_test_");
    final projectPath = p.join(workspace.path, "project.ocpt");
    packagePath = p.join(workspace.path, "sent", "Les Vagues.ocptz");
    importsParent = Directory(p.join(workspace.path, "imports"))..createSync(recursive: true);

    final database = OcptProjectDatabase(File(projectPath));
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
    await database.close();

    final exported = await service.writePackage(
      deviceId: 'test-device',
      projectFilePath: projectPath,
      packageFilePath: packagePath,
      projectName: "Les Vagues",
      appVersion: "0.1.0",
      exportedAt: DateTime.utc(2026, 8, 19, 14),
      joinedProjects: const OcptJoinedProjects([]),
    );
    expect(exported.status, OcptProjectPackageStatus.ok);
  });

  tearDown(() => workspace.deleteSync(recursive: true));

  /// Add the entries [added] to a copy of the package, and return the copy's path.
  Future<String> repackagedWith(Map<String, List<int>> added) async {
    final archive = ZipDecoder().decodeStream(InputFileStream(packagePath));
    final targetPath = p.join(p.dirname(packagePath), "repackaged.ocptz");

    final encoder = ZipFileEncoder();
    encoder.create(targetPath);
    try {
      for (final entry in archive.files) {
        if (entry.isFile) {
          encoder.addArchiveFile(ArchiveFile.bytes(entry.name, entry.readBytes()!));
        }
      }
      for (final entry in added.entries) {
        encoder.addArchiveFile(ArchiveFile.bytes(entry.key, entry.value));
      }
    } finally {
      await encoder.close();
    }

    return targetPath;
  }

  Future<String> escapingPackage() => repackagedWith({
    "assets/a/b/photo.txt": utf8.encode("written before the escape"),
    "../evil.txt": utf8.encode("never outside"),
  });

  group("the folder a package is unpacked into", () {
    test(
      "refuses an existing folder of the same name with destinationExists, leaving it untouched",
      () async {
        final clashingFolder = Directory(p.join(importsParent.path, "Les Vagues"))
          ..createSync(recursive: true);
        File(p.join(clashingFolder.path, "already-here.txt"))
            .writeAsStringSync("somebody else's project");

        final imported = await service.readPackage(
          packageFilePath: packagePath,
          parentDirectoryPath: importsParent.path,
        );

        expect(imported.status, OcptProjectPackageStatus.destinationExists);
        expect(
          File(p.join(clashingFolder.path, "already-here.txt")).readAsStringSync(),
          "somebody else's project",
        );
        expect(clashingFolder.listSync().map((entry) => p.basename(entry.path)), [
          "already-here.txt",
        ]);
      },
    );

    test(
      "unpacks into the first free numbered folder when asked to, naming the one taken",
      () async {
        final clashingFolder = Directory(p.join(importsParent.path, "Les Vagues"))
          ..createSync(recursive: true);
        File(p.join(clashingFolder.path, "already-here.txt")).writeAsStringSync("another project");
        Directory(p.join(importsParent.path, "Les Vagues (2)")).createSync();

        final imported = await service.readPackage(
          packageFilePath: packagePath,
          parentDirectoryPath: importsParent.path,
          numberIfTaken: true,
        );

        expect(imported.status, OcptProjectPackageStatus.ok);
        final report = imported.value!;
        expect(
          report.projectFilePath,
          p.join(importsParent.path, "Les Vagues (3)", "Les Vagues (3).ocpt"),
        );
        expect(File(report.projectFilePath).existsSync(), isTrue);
        expect(report.takenProjectFilePath, p.join(clashingFolder.path, "Les Vagues.ocpt"));
        expect(
          File(p.join(clashingFolder.path, "already-here.txt")).readAsStringSync(),
          "another project",
        );
      },
    );

    test("names no taken folder when the destination is free, even when asked to number", () async {
      final imported = await service.readPackage(
        packageFilePath: packagePath,
        parentDirectoryPath: importsParent.path,
        numberIfTaken: true,
      );

      expect(imported.status, OcptProjectPackageStatus.ok);
      expect(imported.value!.takenProjectFilePath, isNull);
      expect(
        imported.value!.projectFilePath,
        p.join(importsParent.path, "Les Vagues", "Les Vagues.ocpt"),
      );
    });

    test("an empty parent folder named after the project is filled directly", () async {
      final named = Directory(p.join(importsParent.path, "Les Vagues"))..createSync();

      final imported = await service.readPackage(
        packageFilePath: packagePath,
        parentDirectoryPath: named.path,
      );

      expect(imported.status, OcptProjectPackageStatus.ok);
      expect(imported.value!.projectFilePath, p.join(named.path, "Les Vagues.ocpt"));
      expect(File(imported.value!.projectFilePath).existsSync(), isTrue);
      expect(Directory(p.join(named.path, "Les Vagues")).existsSync(), isFalse);
      expect(imported.value!.takenProjectFilePath, isNull);
    });

    test(
      "a parent folder named after the project that holds files gets the usual folder",
      () async {
        final named = Directory(p.join(importsParent.path, "Les Vagues"))..createSync();
        File(p.join(named.path, "notes.txt")).writeAsStringSync("mine");

        final imported = await service.readPackage(
          packageFilePath: packagePath,
          parentDirectoryPath: named.path,
        );

        expect(imported.status, OcptProjectPackageStatus.ok);
        expect(
          imported.value!.projectFilePath,
          p.join(named.path, "Les Vagues", "Les Vagues.ocpt"),
        );
      },
    );

    test("a folder named after the project that already holds its file is the taken one", () async {
      final named = Directory(p.join(importsParent.path, "Les Vagues"))..createSync();
      File(p.join(named.path, "Les Vagues.ocpt")).writeAsStringSync("a project");

      final refused = await service.readPackage(
        packageFilePath: packagePath,
        parentDirectoryPath: named.path,
      );

      expect(refused.status, OcptProjectPackageStatus.destinationExists);
      expect(named.listSync().map((entry) => p.basename(entry.path)), ["Les Vagues.ocpt"]);

      final numbered = await service.readPackage(
        packageFilePath: packagePath,
        parentDirectoryPath: named.path,
        numberIfTaken: true,
      );

      expect(numbered.status, OcptProjectPackageStatus.ok);
      expect(
        numbered.value!.projectFilePath,
        p.join(importsParent.path, "Les Vagues (2)", "Les Vagues (2).ocpt"),
      );
      expect(numbered.value!.takenProjectFilePath, p.join(named.path, "Les Vagues.ocpt"));
      expect(Directory(p.join(named.path, "Les Vagues")).existsSync(), isFalse);
    });

    test("a failed import into a folder named for the project removes what it wrote", () async {
      final named = Directory(p.join(importsParent.path, "Les Vagues"))..createSync();

      final imported = await service.readPackage(
        packageFilePath: await escapingPackage(),
        parentDirectoryPath: named.path,
      );

      expect(imported.status, OcptProjectPackageStatus.unreadableArchive);
      expect(named.existsSync(), isTrue);
      expect(named.listSync(), isEmpty);
    });

    test("a folder named for the project holding only system files is filled directly", () async {
      final named = Directory(p.join(importsParent.path, "Les Vagues"))..createSync();
      File(p.join(named.path, ".DS_Store")).writeAsStringSync("finder");
      File(p.join(named.path, "Thumbs.db")).writeAsStringSync("explorer");
      File(p.join(named.path, "desktop.ini")).writeAsStringSync("explorer");

      final imported = await service.readPackage(
        packageFilePath: packagePath,
        parentDirectoryPath: named.path,
      );

      expect(imported.status, OcptProjectPackageStatus.ok);
      expect(imported.value!.projectFilePath, p.join(named.path, "Les Vagues.ocpt"));
      expect(File(p.join(named.path, ".DS_Store")).readAsStringSync(), "finder");
      expect(File(p.join(named.path, "Thumbs.db")).existsSync(), isTrue);
      expect(File(p.join(named.path, "desktop.ini")).existsSync(), isTrue);
    });

    test("a failed import into a folder holding a system file leaves that file", () async {
      final named = Directory(p.join(importsParent.path, "Les Vagues"))..createSync();
      File(p.join(named.path, ".DS_Store")).writeAsStringSync("finder");

      final imported = await service.readPackage(
        packageFilePath: await escapingPackage(),
        parentDirectoryPath: named.path,
      );

      expect(imported.status, OcptProjectPackageStatus.unreadableArchive);
      expect(named.listSync().map((entry) => p.basename(entry.path)), [".DS_Store"]);
      expect(File(p.join(named.path, ".DS_Store")).readAsStringSync(), "finder");
    });

    test("a failed import never deletes a file someone added to the folder meanwhile", () {
      final folder = Directory(p.join(importsParent.path, "Les Vagues"))..createSync();
      final written = File(p.join(folder.path, "Les Vagues.ocpt"))..writeAsStringSync("half");
      final nestedWritten = File(p.join(folder.path, "assets", "a.png"))
        ..createSync(recursive: true);
      final foreign = File(p.join(folder.path, "notes.txt"))..writeAsStringSync("mine");
      final foreignNested = File(p.join(folder.path, "assets", "mine.png"))
        ..writeAsStringSync("mine");

      OcptProjectPackageDestinationOps.removeWritten(
        logger: const SilentLogger(),
        destinationDirectory: folder,
        writtenPaths: [written.path, nestedWritten.path],
      );

      expect(written.existsSync(), isFalse);
      expect(nestedWritten.existsSync(), isFalse);
      expect(foreign.readAsStringSync(), "mine");
      expect(foreignNested.readAsStringSync(), "mine");
    });

    test("a folder that cannot be read answers ioError without throwing", () async {
      final locked = Directory(p.join(importsParent.path, "locked"))..createSync();
      Process.runSync("chmod", ["000", locked.path]);
      addTearDown(() => Process.runSync("chmod", ["755", locked.path]));
      if (_canList(locked)) {
        return;
      }

      final imported = await service.readPackage(
        packageFilePath: packagePath,
        parentDirectoryPath: locked.path,
      );

      expect(imported.status, OcptProjectPackageStatus.ioError);
    });

    test("a folder named for the project that cannot be listed answers ioError", () async {
      final named = Directory(p.join(importsParent.path, "Les Vagues"))..createSync();
      Process.runSync("chmod", ["000", named.path]);
      addTearDown(() => Process.runSync("chmod", ["755", named.path]));
      // A process that may read it anyway (root) cannot show the failure.
      if (_canList(named)) {
        return;
      }

      final imported = await service.readPackage(
        packageFilePath: packagePath,
        parentDirectoryPath: named.path,
      );

      expect(imported.status, OcptProjectPackageStatus.ioError);
    });
  });
}

/// Tell whether [directory] can be listed.
bool _canList(Directory directory) {
  var canList = true;
  try {
    directory.listSync();
  } on FileSystemException {
    canList = false;
  }

  return canList;
}
