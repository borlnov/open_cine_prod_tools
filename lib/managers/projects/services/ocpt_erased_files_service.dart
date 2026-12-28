// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_erased_asset_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:path/path.dart' as p;

/// Removes from this device the files of erased people: what the folder `assets/<assetId>/` of
/// each row to erase ([OcptErasedAssetOps]) holds under an owned name, then the folder when that
/// leaves it empty.
///
/// The path of such a row is empty, so the folder is found by the id of the asset. Nothing outside
/// it is touched, a symbolic link there is neither followed nor removed, and a file of the user's,
/// wherever it is, is not the app's to remove. The sweep does the same work however often it runs.
class OcptErasedFilesService extends AbsOcptService {
  /// The ending of a file the store was writing when it was interrupted.
  static const _partialSuffix = '.part';

  /// Class constructor
  const OcptErasedFilesService({required super.logger});

  /// Remove the files of the rows to erase of [database], the writable file of the project at
  /// [projectFilePath], and answer whether any file was removed.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<bool>> sweep({
    required OcptProjectDatabase database,
    required String projectFilePath,
  }) => guardResult("sweep", () async {
    if (database.refusesUserWrite("sweep")) {
      return false;
    }

    var hasRemoved = false;
    for (final row in await OcptErasedAssetOps.loadRows(database)) {
      hasRemoved = _sweepFolderOf(row.id, projectFilePath) || hasRemoved;
    }

    return hasRemoved;
  });

  /// Remove the owned files of the folder of the asset [assetId], then the folder when it is left
  /// empty, and answer whether a file was removed. What the disk refuses stays, and is tried again
  /// by the next sweep.
  bool _sweepFolderOf(String assetId, String projectFilePath) {
    final folder = ocptOwnedAssetFolderOfId(assetId);
    final path = folder == null
        ? null
        : ocptOwnedAssetFolderLocalPathOf(projectFilePath, folder);
    if (path == null ||
        FileSystemEntity.typeSync(path, followLinks: false) != FileSystemEntityType.directory) {
      return false;
    }

    var hasRemoved = false;
    try {
      final directory = Directory(path);
      // Without following links, a link is neither a File nor a Directory here.
      for (final entry in directory.listSync(followLinks: false)) {
        if (entry is File && _isOwnedFile(folder!, p.basename(entry.path))) {
          entry.deleteSync();
          hasRemoved = true;
        }
      }
      if (directory.listSync(followLinks: false).isEmpty) {
        directory.deleteSync();
      }
    } on FileSystemException catch (error) {
      logger.w("A file of an erased person could not be removed: ${error.runtimeType}");
    }

    return hasRemoved;
  }

  /// Tell whether [name] in the folder [folder] is the name of an owned file, or of one still being
  /// written.
  bool _isOwnedFile(String folder, String name) {
    final written = name.endsWith(_partialSuffix)
        ? name.substring(0, name.length - _partialSuffix.length)
        : name;

    return ocptIsOwnedAssetPath('$folder/$written');
  }
}
