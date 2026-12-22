// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_foundation/act_foundation.dart';
import 'package:open_cine_prod_tools/constants/ocpt_project_file.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_package_status.dart';
import 'package:path/path.dart' as p;

/// Where a project package is unpacked: the refusal when there is one, the folder, the name its
/// file carries, the project file a taken destination already holds, and whether the folder is the
/// one the person picked.
typedef OcptProjectPackageDestinationPlan = ({
  OcptProjectPackageStatus? refusal,
  Directory destinationDirectory,
  String folderName,
  String? takenProjectFilePath,
  bool isReusingParent,
});

/// The files a file manager adds to a folder on its own, which leave a folder empty to the person.
const _systemFileNames = {'.ds_store', 'thumbs.db', 'desktop.ini'};

/// Decide where a project package is unpacked, and undo a failed unpacking in a folder the person
/// picked.
///
/// `OcptProjectPackageService.readPackage` holds the reasoning; this class holds the work and
/// borrows its logger.
abstract final class OcptProjectPackageDestinationOps {
  /// Decide where the project is unpacked: the folder, the name its file carries, whether the
  /// folder is the one the person picked, and the project file a taken destination already holds.
  ///
  /// The usual destination is `<parent>/<name>`. A [parentDirectoryPath] that is itself named
  /// [baseFolderName] (compared without regard to case on Windows and macOS, whose folders are
  /// not case sensitive) is the person's own folder for this project: when it is empty, or holds
  /// only the files a file manager adds on its own, the project is unpacked directly into it, and
  /// when it already holds `<name>.ocpt` it is the taken destination, so a second import is
  /// refused, or with [numberIfTaken] unpacked into a numbered folder beside it, and a copy is
  /// never nested inside. A folder that cannot be read answers
  /// [OcptProjectPackageStatus.ioError].
  static OcptProjectPackageDestinationPlan plan({
    required MixinActLogger logger,
    required String parentDirectoryPath,
    required String baseFolderName,
    required bool numberIfTaken,
  }) {
    OcptProjectPackageDestinationPlan? planned;
    try {
      planned = _plan(
        parentDirectoryPath: parentDirectoryPath,
        baseFolderName: baseFolderName,
        numberIfTaken: numberIfTaken,
        logger: logger,
      );
    } on FileSystemException catch (error, stackTrace) {
      logger.e("A destination folder can't be read: ${error.runtimeType}", null, stackTrace);
    }

    return planned ??
        (
          refusal: OcptProjectPackageStatus.ioError,
          destinationDirectory: Directory(parentDirectoryPath),
          folderName: baseFolderName,
          takenProjectFilePath: null,
          isReusingParent: false,
        );
  }

  /// Remove what a failed import wrote into [destinationDirectory], a folder the person picked.
  ///
  /// The folder stays: only the files this import wrote, the paths in [writtenPaths], are deleted,
  /// one at a time, and then the folders it made that are left empty, deepest first, so a file
  /// someone added there meanwhile is never touched.
  static void removeWritten({
    required MixinActLogger logger,
    required Directory destinationDirectory,
    required List<String> writtenPaths,
  }) {
    final folders = <String>{};
    for (final path in writtenPaths) {
      try {
        final file = File(path);
        if (file.existsSync()) {
          file.deleteSync();
        }
      } catch (error, stackTrace) {
        logger.w(
          "A file of a failed import can't be removed: ${error.runtimeType}",
          null,
          stackTrace,
        );
      }

      var folder = p.dirname(path);
      while (p.isWithin(destinationDirectory.path, folder)) {
        folders.add(folder);
        folder = p.dirname(folder);
      }
    }

    final deepestFirst = folders.toList()..sort((a, b) => b.length.compareTo(a.length));
    for (final folder in deepestFirst) {
      try {
        final directory = Directory(folder);
        if (directory.existsSync() && directory.listSync().isEmpty) {
          directory.deleteSync();
        }
      } catch (error, stackTrace) {
        logger.w(
          "A folder of a failed import can't be removed: ${error.runtimeType}",
          null,
          stackTrace,
        );
      }
    }
  }

  /// Decide the destination, letting a folder that cannot be read throw.
  static OcptProjectPackageDestinationPlan _plan({
    required MixinActLogger logger,
    required String parentDirectoryPath,
    required String baseFolderName,
    required bool numberIfTaken,
  }) {
    var destinationParent = parentDirectoryPath;
    String? takenProjectFilePath;
    var isTaken = false;

    final parentName = p.basename(parentDirectoryPath);
    final isNamedForProject = Platform.isWindows || Platform.isMacOS
        ? parentName.toLowerCase() == baseFolderName.toLowerCase()
        : parentName == baseFolderName;
    if (isNamedForProject && Directory(parentDirectoryPath).existsSync()) {
      final content = Directory(parentDirectoryPath).listSync();
      if (content.every(
        (entry) => _systemFileNames.contains(p.basename(entry.path).toLowerCase()),
      )) {
        return (
          refusal: null,
          destinationDirectory: Directory(parentDirectoryPath),
          folderName: baseFolderName,
          takenProjectFilePath: null,
          isReusingParent: true,
        );
      }

      final ownProjectFile = p.join(
        parentDirectoryPath,
        "$baseFolderName.$ocptProjectFileExtension",
      );
      if (File(ownProjectFile).existsSync()) {
        isTaken = true;
        takenProjectFilePath = ownProjectFile;
        destinationParent = p.dirname(parentDirectoryPath);
      }
    }

    var folderName = baseFolderName;
    if (!isTaken && Directory(p.join(parentDirectoryPath, baseFolderName)).existsSync()) {
      isTaken = true;
      takenProjectFilePath = p.join(
        parentDirectoryPath,
        baseFolderName,
        "$baseFolderName.$ocptProjectFileExtension",
      );
    }

    if (isTaken) {
      if (!numberIfTaken) {
        logger.w("The import of a package is refused: its destination folder already exists");

        return (
          refusal: OcptProjectPackageStatus.destinationExists,
          destinationDirectory: Directory(parentDirectoryPath),
          folderName: baseFolderName,
          takenProjectFilePath: null,
          isReusingParent: false,
        );
      }

      var attempt = 2;
      while (Directory(p.join(destinationParent, "$baseFolderName ($attempt)")).existsSync()) {
        attempt++;
      }
      folderName = "$baseFolderName ($attempt)";
    }

    return (
      refusal: null,
      destinationDirectory: Directory(p.join(destinationParent, folderName)),
      folderName: folderName,
      takenProjectFilePath: takenProjectFilePath,
      isReusingParent: false,
    );
  }
}
