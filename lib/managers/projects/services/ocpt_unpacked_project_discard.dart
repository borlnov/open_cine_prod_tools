// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_foundation/act_foundation.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_package_destination_ops.dart';
import 'package:path/path.dart' as p;

/// What takes back a project that was unpacked and is not to be kept.
abstract final class OcptUnpackedProjectDiscard {
  /// Delete what unpacking the project file [projectFilePath] wrote: the paths in [writtenPaths],
  /// the database's own companion files, and, unless [keepsFolder], the folder once empty. Nothing
  /// else is touched, and a failure is reported to [logger] without being raised.
  static void discard({
    required MixinActLogger logger,
    required String projectFilePath,
    required List<String> writtenPaths,
    required bool keepsFolder,
  }) {
    final folder = Directory(p.dirname(projectFilePath));
    OcptProjectPackageDestinationOps.removeWritten(
      logger: logger,
      destinationDirectory: folder,
      writtenPaths: [
        ...writtenPaths,
        for (final suffix in const ['-wal', '-shm', '-journal']) '$projectFilePath$suffix',
      ],
    );

    try {
      if (!keepsFolder && folder.existsSync() && folder.listSync().isEmpty) {
        folder.deleteSync();
      }
    } catch (error) {
      logger.w("A folder can't be deleted: ${error.runtimeType}");
    }
  }
}
