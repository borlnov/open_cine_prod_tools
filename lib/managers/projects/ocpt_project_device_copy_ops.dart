// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:open_cine_prod_tools/constants/ocpt_project_file.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_project_move_ops.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

/// Bring a project file onto this device, and take one off it: the files and folders alone, the
/// open project and the recent projects staying `OcptProjectsManager`'s.
///
/// Each method raises what `dart:io` raises unless it says otherwise.
abstract final class OcptProjectDeviceCopyOps {
  /// The suffixes of a project's own file and of those SQLite keeps beside it while it is open or
  /// after a crash: the write-ahead log, its shared memory and the rollback journal.
  static const _sqliteFileSuffixes = ["", "-wal", "-shm", "-journal"];

  /// Copy the project file at [filePath] into a folder of its own inside [parentPath], named after
  /// the file and numbered when that name is taken, and get the path of the copy.
  ///
  /// A copy that fails leaves no folder behind, a failed clean-up being logged to [logger].
  static Future<String> copyInto({
    required String filePath,
    required String parentPath,
    required LogsHelper logger,
  }) async {
    final name = p.basenameWithoutExtension(filePath);
    var directory = Directory(p.join(parentPath, name));
    for (var attempt = 2; directory.existsSync(); attempt++) {
      directory = Directory(p.join(parentPath, "$name ($attempt)"));
    }

    final copyPath = p.join(directory.path, "$name.$ocptProjectFileExtension");
    try {
      await directory.create(recursive: true);
      await File(filePath).copy(copyPath);
    } catch (_) {
      await OcptProjectMoveOps.deleteFolders([directory.path], logger: logger);
      rethrow;
    }

    return copyPath;
  }

  /// Delete the project at [projectFilePath].
  ///
  /// On a phone or a tablet, where [mobileProjectsPath] is the app's own projects folder, the
  /// folder the project sits in goes with it when a join, an import or an open created it for the
  /// project alone. A project created on the device lies in [mobileProjectsPath] itself, beside
  /// the others: only its own files and the folders of its photos go, a folder that cannot be
  /// deleted being logged to [logger].
  ///
  /// On a desktop, where [mobileProjectsPath] is null, the person chose the folder and may keep
  /// their own files in it: only the project's files are deleted, and the folder when nothing is
  /// left in it.
  static Future<void> delete(
    String projectFilePath, {
    required String? mobileProjectsPath,
    required LogsHelper logger,
  }) async {
    final directory = Directory(p.dirname(projectFilePath));
    if (mobileProjectsPath == null) {
      await _deleteFiles(projectFilePath);
      if (directory.existsSync() && directory.listSync().isEmpty) {
        await directory.delete();
      }
    } else if (p.equals(directory.path, mobileProjectsPath)) {
      final photoFolders = _ownedAssetFoldersOf(projectFilePath, logger: logger);
      await _deleteFiles(projectFilePath);
      await OcptProjectMoveOps.deleteFolders(photoFolders, logger: logger);
    } else if (directory.existsSync()) {
      await directory.delete(recursive: true);
    }
  }

  /// Delete the project file at [projectFilePath] and those SQLite keeps beside it.
  static Future<void> _deleteFiles(String projectFilePath) async {
    for (final suffix in _sqliteFileSuffixes) {
      final file = File("$projectFilePath$suffix");
      if (file.existsSync()) {
        await file.delete();
      }
    }
  }

  /// Get the absolute path of the folders the files owned by the project at [projectFilePath] sit
  /// in, read straight out of the project file so that looking at it never migrates it.
  ///
  /// Only folders inside the `assets` one beside the project are answered, since the caller deletes
  /// them: a path that would name anything else is left out. A file that cannot be read has none.
  static List<String> _ownedAssetFoldersOf(String projectFilePath, {required LogsHelper logger}) {
    if (!File(projectFilePath).existsSync()) {
      return const [];
    }

    final assetsPath = p.join(p.dirname(projectFilePath), ocptOwnedAssetsFolderName);
    var folders = const <String>[];
    try {
      final database = sqlite3.open(projectFilePath, mode: OpenMode.readOnly);
      try {
        folders = {
          for (final row in database.select('SELECT path FROM assets'))
            if (ocptIsOwnedAssetPath(row['path'] as String))
              p.normalize(p.dirname(ocptAssetLocalPathOf(projectFilePath, row['path'] as String))),
        }.where((folder) => p.isWithin(assetsPath, folder)).toList();
      } finally {
        database.dispose();
      }
    } catch (error, stackTrace) {
      logger.w("A project's own files can't be listed: ${error.runtimeType}", null, stackTrace);
    }

    return folders;
  }
}
