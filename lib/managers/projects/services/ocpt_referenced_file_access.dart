// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:drift/drift.dart';

import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_foreign_address.dart';
import 'package:path/path.dart' as p;

/// Which file of this device an `assets` row may be read at.
///
/// A file the app owns is beside the project and always is. A file named by an absolute address is
/// the user's, and following an address a row brought from elsewhere is not harmless: on Windows,
/// merely asking whether `\\server\share` exists sends the user's credentials to that server. So
/// every reader of a row asks here first, and the answer is the empty path, a missing file, without
/// the disk having been touched.
///
/// A project is restricted when it is **or was** shared: it holds a relay pairing, or the delivery
/// cursor of a relay, which stopping a share leaves. The rows another device wrote are still there.
///
/// An address is followed as it stands when the project is not restricted, whoever signed it, since
/// the same person on a new computer is another device; and in a restricted one when this device
/// wrote it or no stamp says who did. One that another device wrote in a restricted project, and
/// every address of a project **this device joined**, whoever it says wrote it, is followed only
/// inside the folder of its own asset, `assets/<assetId>/` beside the project file: where a join
/// and an import unpack the files they carry. The folder of the project is not enough, since a
/// project moved into a large folder would take everything in it. The address has to lie there as
/// written, before it is asked of the disk, and once its links are resolved, so that neither a link
/// nor `..` passes for the folder; the resolved file is the one to read. A joined project was made
/// by somebody else from its first byte, stamps included; which ones were joined is told by the
/// settings of this device (`OcptJoinedProjects`), never by the project file.
///
/// An address of another system names nothing here.
class OcptReferencedFileAccess {
  /// The path of the project file.
  final String projectFilePath;

  /// The id of this device.
  final String deviceId;

  /// Whether an address another device wrote is followed only inside the folder of its asset.
  final bool isRestricted;

  /// Whether this device joined the project, where no address is followed outside its asset's
  /// folder.
  final bool isJoined;

  /// The device that wrote the path of each asset, by asset id, when a stamp says.
  final Map<String, String> pathAuthors;

  /// The folder of the project file as written.
  late final String _folder = p.dirname(p.absolute(projectFilePath));

  /// The folder of the project file once its links are followed, or as written when it cannot be.
  late final String _resolvedFolder = _resolve(Directory(_folder)) ?? _folder;

  /// Create the access of a project whose facts are already read.
  OcptReferencedFileAccess({
    required this.projectFilePath,
    required this.deviceId,
    required this.isRestricted,
    required this.isJoined,
    required this.pathAuthors,
  });

  /// Get the file of [row] on this device, or the empty string when there is none to look for. It
  /// says where to look, not that the file is there.
  String localPathOf(OcptAssetRow row) => localPathFor(assetId: row.id, path: row.path);

  /// Get the file of the asset [assetId] whose row holds [path], as [localPathOf] does.
  String localPathFor({required String assetId, required String path}) {
    if (!ocptIsReferencedAssetPath(path)) {
      return ocptAssetLocalPathOf(projectFilePath, path);
    }
    if (!p.isAbsolute(path)) {
      return '';
    }

    final author = pathAuthors[assetId];
    if (!isJoined && (!isRestricted || author == null || author == deviceId)) {
      return path;
    }

    return _insideAssetFolder(assetId, path);
  }

  /// Get the file [path] names once resolved when it lies inside the folder of the asset
  /// [assetId], else the empty string, as for an id naming no folder. A path lying outside as
  /// written is never asked of the disk, and what is asked is the form that was compared
  /// ([ocptForeignAddressWithin]), not [path].
  String _insideAssetFolder(String assetId, String path) {
    final folder = ocptOwnedAssetFolderOfId(assetId);
    if (folder == null) {
      return '';
    }

    final segments = folder.split('/');
    final resolvedFolder = p.joinAll([_resolvedFolder, ...segments]);
    final written = ocptForeignAddressWithin(
      address: path,
      folders: [
        p.joinAll([_folder, ...segments]),
        resolvedFolder,
      ],
      context: p.context,
    );
    if (written == null) {
      return '';
    }

    final resolved = _resolve(File(written));

    return resolved != null && p.isWithin(resolvedFolder, resolved) ? resolved : '';
  }

  /// Read what decides the access of [database], the project whose file is [projectFilePath], for
  /// the device [deviceId]: whether it is or was shared, whether this device joined it, as
  /// [joinedProjects] tells, and who wrote each path.
  static Future<OcptReferencedFileAccess> load({
    required OcptProjectDatabase database,
    required String projectFilePath,
    required String deviceId,
    required OcptJoinedProjectsGetter joinedProjects,
  }) async {
    final pairings = await database.select(database.ocptSyncPairingsTable).get();
    final isShared =
        pairings.isNotEmpty ||
        (await database.select(database.ocptSyncRelayCursorsTable).get()).isNotEmpty;
    final screenplays = database.ocptScreenplaysTable;
    final screenplayIds = [
      for (final row in await (database.selectOnly(
        screenplays,
      )..addColumns([screenplays.id])).get())
        row.read(screenplays.id)!,
    ];
    final joined = await joinedProjects();
    final isJoined = [null, ...pairings.map((pairing) => pairing.projectId)].any(
      (projectId) => joined.contains(
        projectFilePath: projectFilePath,
        projectId: projectId,
        screenplayIds: screenplayIds,
      ),
    );
    final assets = database.ocptAssetsTable;
    final stamps = isShared && !isJoined
        ? await (database.select(database.ocptRowFieldVersionsTable)..where(
                (table) =>
                    table.targetTableName.equals(assets.actualTableName) &
                    table.columnName.equals(assets.path.name),
              ))
              .get()
        : const <OcptRowFieldVersionRow>[];

    return OcptReferencedFileAccess(
      projectFilePath: projectFilePath,
      deviceId: deviceId,
      isRestricted: isShared,
      isJoined: isJoined,
      pathAuthors: {for (final stamp in stamps) stamp.rowId: stamp.deviceId},
    );
  }

  /// Get the path of [entity] with its links followed, or null when it cannot be read.
  static String? _resolve(FileSystemEntity entity) {
    String? resolved;
    try {
      resolved = entity.resolveSymbolicLinksSync();
    } on FileSystemException {
      resolved = null;
    }

    return resolved;
  }
}
