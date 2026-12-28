// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:crypto/crypto.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_name_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_move_status.dart';
import 'package:path/path.dart' as p;

/// Move the open project's file to a new location: the copy, the swap onto the copy, and the
/// clean-up of the old file and of the relay sidecar beside it.
///
/// The swap changes the manager's state, which this class has no access to: it reports it through
/// [moveProject]'s `onSwapped` callback, at the point the old behaviour set it.
abstract final class OcptProjectMoveOps {
  /// Move the `currentProject`'s file to [newFilePath] — the project settings page's own `Move…`
  /// action — and keep it the `currentProject` there.
  ///
  /// Refused with [OcptProjectMoveStatus.noProjectOpen] when no project is open or the open one
  /// sits under a read-only version preview, and with [OcptProjectMoveStatus.fileAlreadyExists]
  /// when a file already sits at [newFilePath], or where the project's relay sidecar would go —
  /// neither ever touches anything. Asking to move a
  /// project to the path it is already at is a silent no-op returning [OcptProjectMoveStatus.ok].
  ///
  /// The move is a copy-then-swap, never an in-place rename: `VACUUM INTO` runs on the still-open
  /// [OcptOpenProjectModel.fileDatabase], which needs no connection to close first and yields a
  /// single, consistent file — including the schema's own `user_version` — even though the source
  /// is being written to right up to the moment it runs. The copy is opened and read back (its
  /// `project_info` row) to make sure it is a real project before anything else happens; only once
  /// that has succeeded is `_currentProject` swapped to point at it, the old connection closed, and
  /// the old file (with its `-wal`/`-shm` companions, if SQLite left any) deleted. Any failure
  /// before the swap deletes the half-written copy and returns [OcptProjectMoveStatus.ioError],
  /// leaving the original file exactly as it was, and takes back the owned files and the folders
  /// the attempt created, never anything that was there before it; a failure deleting the *old*
  /// file after the swap has already happened is only ever logged — the move itself has already
  /// succeeded by then. The old connection that cannot be closed is answered
  /// [OcptProjectMoveStatus.oldFileNotClosed], with the project already swapped and the old file,
  /// the sidecar and the recent-projects entry
  /// left as they were.
  ///
  /// The `<path>.relay.sqlite` sidecar an in-app-hosted relay stores beside the project file, if
  /// one exists, travels with it (with its own `-wal`/`-shm`), renamed first and
  /// copied-then-deleted as a fallback across filesystems. It may hold what the relay alone
  /// received, so one already at the destination is never overwritten, nor any of its companions
  /// paired with another database: the move is refused ([isRelaySidecarTaken]). **This never
  /// checks whether in-app hosting is currently online** for the project being moved: this manager
  /// is a dependency of
  /// `OcptSyncManager`, which `OcptRelayHostManager` itself depends on, so it may never import
  /// either — the dependency rules this whole app follows forbid it (`AGENTS.md`, "Dependencies
  /// never reference their dependents"). A hosted relay keeps the sidecar file open, so moving it
  /// out from under a live server would leave that server writing to a file at a path nothing else
  /// still expects; it is therefore the caller's own responsibility to withhold `Move…` while
  /// hosting is online for this project (`OcptProjectSettingsBloc` reads
  /// `OcptRelayHostManager.state` for exactly that), and this method trusts that it did.
  ///
  /// For the very same reason, **this never touches a running sync session**: `OcptSyncSession` is
  /// owned by `OcptSyncManager`, which this manager may not import either. A session reading or
  /// writing through the very [OcptOpenProjectModel.fileDatabase] connection this closes on a
  /// successful move would find it closed under it; the caller stops the session first and restarts
  /// it against the freshly moved database afterwards, mirroring
  /// `OcptWorkspaceBloc._startSyncSessionIfPaired`'s own start path.
  ///
  /// The files the app owns beside the project (images and their thumbnails, under
  /// `assets/<assetId>/`) travel with it: each asset folder a row of the copy names is copied
  /// beside the new file before anything is swapped, so a failure leaves the original and its
  /// images as they were (a different file already sitting under one of their names is such a
  /// failure, and is not replaced). Once the move has succeeded, the old files that are now at the
  /// destination are deleted one by one ([deleteMovedAssetFiles]). Only the folders of this
  /// project's own rows move, since another project may sit in the same directory.
  ///
  /// The recent-projects entry the old path named is updated to the new one in place
  /// ([OcptPropertiesManager.updateRecentProjectPath]), and [newFilePath]'s own parent folder is
  /// remembered as the next dialog's suggested one ([rememberProjectsDirectory]), exactly as
  /// `createProject` already does for a freshly created project. The project goes by the name its
  /// moved file holds ([OcptProjectNameService.loadName]).
  static Future<ResultWithStatus<OcptProjectMoveStatus, OcptOpenProjectModel>> moveProject({
    required OcptOpenProjectModel? project,
    required String newFilePath,
    required LogsHelper logger,
    required OcptPropertiesManager propertiesManager,
    required OcptProjectNameService projectNameService,
    required void Function(OcptOpenProjectModel movedProject) onSwapped,
    required Future<void> Function(String directoryPath) rememberProjectsDirectory,
  }) async {
    if (project == null || project.isReadOnly) {
      return const ResultWithStatus(status: OcptProjectMoveStatus.noProjectOpen);
    }

    if (p.equals(newFilePath, project.path)) {
      return ResultWithStatus(status: OcptProjectMoveStatus.ok, value: project);
    }

    if (File(newFilePath).existsSync() || isRelaySidecarTaken(project.path, newFilePath)) {
      return const ResultWithStatus(status: OcptProjectMoveStatus.fileAlreadyExists);
    }

    OcptProjectDatabase? newDatabase;
    OcptProjectDatabase? copiedDatabase;
    var movedName = project.name;
    final createdFiles = <String>[];
    final createdDirectories = <String>[];
    var ownedFolders = <String>[];
    var movedFiles = <String>[];
    // A joined project stays one where it goes (ADR 0046), so it is marked there before anything
    // opens the copy.
    if (!await propertiesManager.carryJoinedProjectPath(
      oldPath: project.path,
      newPath: newFilePath,
    )) {
      return const ResultWithStatus(status: OcptProjectMoveStatus.ioError);
    }

    try {
      await createMissingDirectories(File(newFilePath).parent.path, created: createdDirectories);

      // VACUUM INTO takes its target as a plain SQL string expression, not a bindable parameter —
      // the single quotes a path could legitimately contain are doubled, exactly how SQLite's own
      // string-literal escaping works.
      final escapedPath = newFilePath.replaceAll("'", "''");
      await project.fileDatabase.customStatement("VACUUM INTO '$escapedPath'");

      newDatabase = OcptProjectDatabase.alongsideAnother(File(newFilePath));
      final info = await newDatabase.select(newDatabase.ocptProjectInfoTable).getSingleOrNull();
      if (info == null) {
        logger.e(
          "A problem occurred when tried to move project ${project.primaryScreenplayId}: the "
          "copy has no project_info row",
        );
        await newDatabase.close();
      } else {
        // The moved project goes by the name its own file holds, which a rename that arrived since
        // the project was taken may have changed.
        final nameRead = await projectNameService.loadName(database: newDatabase);
        if (!nameRead.isError) {
          movedName = nameRead.value ?? movedName;
        }
        ownedFolders = await ownedAssetFoldersOf(newDatabase);
        movedFiles = await copyOwnedAssetFolders(
          oldPath: project.path,
          newPath: newFilePath,
          folders: ownedFolders,
          createdFiles: createdFiles,
          createdDirectories: createdDirectories,
        );
        copiedDatabase = newDatabase;
      }
    } catch (error, stackTrace) {
      logger.e(
        "A problem occurred when tried to move project ${project.primaryScreenplayId} to "
        "a new location: ${error.runtimeType}",
        null,
        stackTrace,
      );
      await newDatabase?.close();
    }

    if (copiedDatabase == null) {
      await deleteFileIfExists(newFilePath, logger: logger);
      for (final file in createdFiles) {
        await deleteFileIfExists(file, logger: logger);
      }
      await deleteEmptyDirectories(createdDirectories, logger: logger);
      return const ResultWithStatus(status: OcptProjectMoveStatus.ioError);
    }

    final oldPath = project.path;
    final oldFileDatabase = project.fileDatabase;

    final movedProject = OcptOpenProjectModel(
      path: newFilePath,
      name: movedName,
      primaryScreenplayId: project.primaryScreenplayId,
      database: copiedDatabase,
    );
    onSwapped(movedProject);

    var isOldClosed = true;
    try {
      await oldFileDatabase.close();
    } catch (error, stackTrace) {
      logger.e(
        "A problem occurred when tried to close the old file of a moved project: "
        "${error.runtimeType}",
        null,
        stackTrace,
      );
      isOldClosed = false;
    }

    if (!isOldClosed) {
      return const ResultWithStatus(status: OcptProjectMoveStatus.oldFileNotClosed);
    }

    await deleteFileAndWalCompanions(oldPath, logger: logger);
    await deleteMovedAssetFiles(
      projectFilePath: oldPath,
      newFilePath: newFilePath,
      folders: ownedFolders,
      files: movedFiles,
      logger: logger,
    );
    await moveRelaySidecarIfPresent(oldPath: oldPath, newPath: newFilePath, logger: logger);

    await propertiesManager.updateRecentProjectPath(oldPath: oldPath, newPath: newFilePath);
    await propertiesManager.updateRecentProjectName(path: newFilePath, name: movedName);
    await propertiesManager.updateJoinedProjectPath(oldPath: oldPath, newPath: newFilePath);
    await rememberProjectsDirectory(p.dirname(newFilePath));

    logger.i("A project was moved: ${project.primaryScreenplayId}");

    return ResultWithStatus(status: OcptProjectMoveStatus.ok, value: movedProject);
  }

  /// Get the folders, relative to the project file and written with `/`, that the files the app
  /// owns sit in according to the live and buried `assets` rows of [database]: a buried photo keeps
  /// its files, which a version restored later refers to again. A row whose path an erasure emptied
  /// names the folder of its id, where a file the disk refused to delete may remain.
  static Future<List<String>> ownedAssetFoldersOf(OcptProjectDatabase database) async {
    final rows = await database.select(database.ocptAssetsTable).get();

    return {
      for (final row in rows)
        ?row.path.isEmpty ? ocptOwnedAssetFolderOfId(row.id) : ocptOwnedAssetFolderOfPath(row.path),
    }.toList();
  }

  /// Copy each of [folders] (relative to the project file) from beside [oldPath] to beside
  /// [newPath], listing in [createdFiles] and [createdDirectories] the absolute path of each file
  /// and directory it created, so that a failure can take back those alone. A folder missing from
  /// the old side is a normal state, not a failure, and a link inside a folder is not followed.
  ///
  /// A file already there with the same bytes is the same owned file and is left as it is. Anything
  /// else under its name throws a [FileSystemException]: it is not this move's to replace.
  ///
  /// Answer the old files the destination now holds a file of its own for, which a successful move
  /// may delete: one reached from both sides, through a link or a disk that ignores the case, is a
  /// single file and is not listed.
  static Future<List<String>> copyOwnedAssetFolders({
    required String oldPath,
    required String newPath,
    required List<String> folders,
    required List<String> createdFiles,
    required List<String> createdDirectories,
  }) async {
    if (p.equals(p.dirname(oldPath), p.dirname(newPath))) {
      return const [];
    }

    // Every source is listed before anything is written, since the destination may sit inside one
    // of the folders, where the new project file and its companions are not owned files.
    final copies = <(String, String)>[];
    for (final folder in folders) {
      final sourcePath = ocptOwnedAssetFolderLocalPathOf(oldPath, folder);
      final targetPath = ocptOwnedAssetFolderLocalPathOf(newPath, folder);
      if (sourcePath == null || targetPath == null || !Directory(sourcePath).existsSync()) {
        continue;
      }

      await for (final entity in Directory(sourcePath).list(recursive: true, followLinks: false)) {
        if (entity is File && !isNewProjectFile(entity.path, newPath)) {
          copies.add((entity.path, p.join(targetPath, p.relative(entity.path, from: sourcePath))));
        }
      }
    }

    final movedFiles = <String>[];
    for (final (sourcePath, targetPath) in copies) {
      final source = File(sourcePath);
      final target = File(targetPath);
      await createMissingDirectories(target.parent.path, created: createdDirectories);
      switch (FileSystemEntity.typeSync(targetPath, followLinks: false)) {
        case FileSystemEntityType.notFound:
          // Listed before the copy, so that a half-written file is taken back too.
          createdFiles.add(targetPath);
          await source.copy(targetPath);
          movedFiles.add(sourcePath);
        case FileSystemEntityType.file when await hasSameContent(source, target):
          if (!FileSystemEntity.identicalSync(sourcePath, targetPath)) {
            movedFiles.add(sourcePath);
          }
        default:
          throw const FileSystemException("Something else holds the name of an owned file");
      }
    }

    return movedFiles;
  }

  /// Tell whether [path] is the project file [newFilePath] or one of the companions SQLite writes
  /// beside it.
  static bool isNewProjectFile(String path, String newFilePath) =>
      p.basename(path).startsWith(p.basename(newFilePath)) &&
      isSameDirectory(p.dirname(path), p.dirname(newFilePath));

  /// Delete [files], old owned files of [folders] beside [projectFilePath], then the directories of
  /// those folders that are left empty, logging rather than throwing on failure.
  ///
  /// Nothing is deleted recursively. A folder that is itself a link is left as it is with what it
  /// leads to, and so is an empty one that is also the destination's beside [newFilePath].
  static Future<void> deleteMovedAssetFiles({
    required String projectFilePath,
    required String newFilePath,
    required List<String> folders,
    required List<String> files,
    required LogsHelper logger,
  }) async {
    for (final folder in folders) {
      final sourcePath = ocptOwnedAssetFolderLocalPathOf(projectFilePath, folder);
      final targetPath = ocptOwnedAssetFolderLocalPathOf(newFilePath, folder);
      if (sourcePath == null || targetPath == null) {
        continue;
      }

      try {
        await deleteMovedFolderFiles(
          sourcePath: sourcePath,
          targetPath: targetPath,
          files: files,
          logger: logger,
        );
      } catch (error, stackTrace) {
        logger.w("Could not clean up a moved folder: ${error.runtimeType}", null, stackTrace);
      }
    }
  }

  /// Delete those of [files] that sit in the old folder [sourcePath], then its empty directories
  /// unless it is the destination folder [targetPath] too. A [sourcePath] that is not a directory
  /// of its own is left alone.
  static Future<void> deleteMovedFolderFiles({
    required String sourcePath,
    required String targetPath,
    required List<String> files,
    required LogsHelper logger,
  }) async {
    if (FileSystemEntity.typeSync(sourcePath, followLinks: false) !=
        FileSystemEntityType.directory) {
      return;
    }
    for (final file in files.where((file) => p.isWithin(sourcePath, file))) {
      await deleteFileIfExists(file, logger: logger);
    }
    if (isSameDirectory(sourcePath, targetPath)) {
      return;
    }

    final directories = [sourcePath];
    await for (final entity in Directory(sourcePath).list(recursive: true, followLinks: false)) {
      if (entity is Directory) {
        directories.add(entity.path);
      }
    }
    // Outermost first, as the deletion expects them.
    directories.sort((first, second) => first.length.compareTo(second.length));
    await deleteEmptyDirectories(directories, logger: logger);
  }

  /// Tell whether [first] and [second] lead to one and the same directory, links followed. A
  /// missing one is not the other.
  static bool isSameDirectory(String first, String second) =>
      Directory(first).existsSync() &&
      Directory(second).existsSync() &&
      FileSystemEntity.identicalSync(
        Directory(first).resolveSymbolicLinksSync(),
        Directory(second).resolveSymbolicLinksSync(),
      );

  /// Create the directory [path] and the parents it lacks, listing in [created] each one that was
  /// not there, outermost first.
  static Future<void> createMissingDirectories(String path, {required List<String> created}) async {
    final missing = <String>[];
    var current = path;
    while (!Directory(current).existsSync() && p.dirname(current) != current) {
      missing.add(current);
      current = p.dirname(current);
    }

    for (final directory in missing.reversed) {
      await Directory(directory).create();
      created.add(directory);
    }
  }

  /// Tell whether [first] and [second] hold the same bytes, reading neither whole into memory.
  static Future<bool> hasSameContent(File first, File second) async =>
      await first.length() == await second.length() &&
      await sha256.bind(first.openRead()).first == await sha256.bind(second.openRead()).first;

  /// Delete those of [directories] that are empty, listed outermost first, logging rather than
  /// throwing on failure. A directory that holds anything is left as it is.
  static Future<void> deleteEmptyDirectories(
    List<String> directories, {
    required LogsHelper logger,
  }) async {
    for (final path in directories.reversed) {
      try {
        final directory = Directory(path);
        if (directory.existsSync() && await directory.list(followLinks: false).isEmpty) {
          await directory.delete();
        }
      } catch (error, stackTrace) {
        logger.w("Could not delete a folder: ${error.runtimeType}", null, stackTrace);
      }
    }
  }

  /// Delete the folders of owned files [folders] (relative to the project file) beside
  /// [projectFilePath]. Anything that is not one of them is left alone, whatever the caller asks.
  static Future<void> deleteOwnedAssetFolders({
    required String projectFilePath,
    required List<String> folders,
    required LogsHelper logger,
  }) => deleteFolders([
    for (final folder in folders) ?ocptOwnedAssetFolderLocalPathOf(projectFilePath, folder),
  ], logger: logger);

  /// Delete each of [folders] and what they hold, logging rather than throwing on failure.
  static Future<void> deleteFolders(List<String> folders, {required LogsHelper logger}) async {
    for (final folder in folders) {
      try {
        final directory = Directory(folder);
        if (directory.existsSync()) {
          await directory.delete(recursive: true);
        }
      } catch (error, stackTrace) {
        logger.w("Could not delete a folder: ${error.runtimeType}", null, stackTrace);
      }
    }
  }

  /// Tell whether moving the project at [oldPath] to [newPath] would put its relay sidecar where
  /// there is already one, or a companion of one: false when the project has no sidecar, and for
  /// its own files when both paths lead to them.
  static bool isRelaySidecarTaken(String oldPath, String newPath) {
    final oldSidecarPath = p.setExtension(oldPath, ".relay.sqlite");
    if (!File(oldSidecarPath).existsSync()) {
      return false;
    }
    final newSidecarPath = p.setExtension(newPath, ".relay.sqlite");

    return ["", "-wal", "-shm"].any((suffix) {
      final destination = "$newSidecarPath$suffix";
      final type = FileSystemEntity.typeSync(destination, followLinks: false);
      if (type == FileSystemEntityType.notFound) {
        return false;
      }

      final source = "$oldSidecarPath$suffix";
      return !File(source).existsSync() || !FileSystemEntity.identicalSync(source, destination);
    });
  }

  /// Move the `<oldPath minus its extension>.relay.sqlite` sidecar an in-app-hosted relay leaves
  /// beside a project file, along with its own `-wal`/`-shm` companions, to sit beside [newPath]
  /// instead — a no-op when [oldPath] has no such sidecar at all.
  ///
  /// Renamed first, which is instant on the same filesystem; a rename across two different
  /// filesystems fails, so each file falls back to a copy followed by deleting the source. A
  /// failure moving one of the three files is only ever logged: the sidecar holds what a hosted
  /// relay received, not the project itself, and `OcptProjectsManager.moveCurrentProject`
  /// has already succeeded by the time this runs.
  static Future<void> moveRelaySidecarIfPresent({
    required String oldPath,
    required String newPath,
    required LogsHelper logger,
  }) async {
    final oldSidecarPath = p.setExtension(oldPath, ".relay.sqlite");
    if (!File(oldSidecarPath).existsSync()) {
      return;
    }
    final newSidecarPath = p.setExtension(newPath, ".relay.sqlite");

    for (final suffix in ["", "-wal", "-shm"]) {
      final source = File("$oldSidecarPath$suffix");
      if (!source.existsSync()) {
        continue;
      }

      final destinationPath = "$newSidecarPath$suffix";
      try {
        await source.rename(destinationPath);
      } catch (error, stackTrace) {
        // A rename cannot cross file systems, so a failing one is the expected case for a move
        // onto another drive and the copy below is the way through.
        logger.d(
          "Could not rename the relay sidecar file, copying it instead: ${error.runtimeType}",
          null,
          stackTrace,
        );
        try {
          await source.copy(destinationPath);
          await source.delete();
        } catch (error, stackTrace) {
          logger.w("Could not move a relay sidecar file: ${error.runtimeType}", null, stackTrace);
        }
      }
    }
  }

  /// Delete [path] and its SQLite `-wal`/`-shm` companions, if any of the three exist. A failure
  /// deleting any of them is only ever logged, never thrown: by the time this runs the project has
  /// already been moved to its new file, and a leftover fragment of the old one is a cosmetic
  /// annoyance, not a reason to report the move itself as failed.
  static Future<void> deleteFileAndWalCompanions(String path, {required LogsHelper logger}) async {
    for (final candidate in [path, "$path-wal", "$path-shm"]) {
      await deleteFileIfExists(candidate, logger: logger);
    }
  }

  /// Delete [path] if it exists, logging rather than throwing on failure.
  static Future<void> deleteFileIfExists(String path, {required LogsHelper logger}) async {
    try {
      final file = File(path);
      if (file.existsSync()) {
        await file.delete();
      }
    } catch (error, stackTrace) {
      logger.w("Could not delete a file: ${error.runtimeType}", null, stackTrace);
    }
  }
}
