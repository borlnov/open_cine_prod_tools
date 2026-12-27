// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_file_digest.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_image_spec.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_quiet_tick_kind.dart';
import 'package:path/path.dart' as p;

/// The sizing of each kind of picture a row may still name by the path of a file of the user's.
const _ocptAdoptedKinds = {
  OcptAssetKind.storyboardPanelImage: OcptOwnedImageSpec.storyboardPanelImage,
  OcptAssetKind.floorPlanUnderlay: OcptOwnedImageSpec.floorPlanUnderlay,
};

/// The name the image of an owned asset is written under.
final _ocptOwnedImageName = RegExp(
  '^[0-9a-f]{$ocptOwnedImageShortDigestLength}\\$ocptOwnedImageExtension\$',
);

/// What a row gains once the app owns its picture.
typedef _OcptOwnedCopy = ({
  String path,
  String contentDigest,
  String thumbnailDigest,
  int byteLength,
});

/// Turn the storyboard images and floor plan underlays a project still references, by the absolute
/// path of a file of the user's, into files the app owns beside the project
/// (`docs/adr/0039-owned-photos-next-to-the-project.md`), so that they reach the other devices.
///
/// The row is updated in place: the same asset, its path now relative to the project file, with
/// the digests and the size of the files. A row whose files are neither beside the project nor
/// made from a file this device has is left as it is, for a device that has it. The user's own file
/// is read, never written.
///
/// **In a project paired to a relay, a path another device wrote does not have this one read its
/// file**, unless the file lies inside the folder of the project: what is read here is then sent to
/// everyone, with no gesture of the person owning it.
///
/// The writes are nobody's edit and are recorded as the engine's (`sync_quiet_ticks`), so that a
/// picture another device replaced or removed meanwhile raises no conflict.
class OcptReferencedImageAdoptionService extends AbsOcptService {
  /// Resolves the device id the writes of this service are stamped with.
  final OcptDeviceIdGetter deviceId;

  /// What reduces the file of the user's to the two files of an owned image.
  final OcptOwnedImageEncoder encoder;

  /// What writes those files.
  final OcptOwnedImageStore store;

  /// Completed once the last run asked for is done: runs go one at a time.
  Future<void> _lastRun = Future.value();

  /// Class constructor
  OcptReferencedImageAdoptionService({
    required super.logger,
    required this.deviceId,
    this.encoder = const OcptOwnedImageEncoder(),
    this.store = const OcptOwnedImageStore(),
  });

  /// Copy, one picture at a time, what [database], the file of the project at [projectFilePath],
  /// still references, and answer the ids of the assets copied, each also told to [onAdopted] as
  /// soon as its row is written.
  ///
  /// A run asked for while another is going waits for it, then looks at what it left.
  /// [isStillOpen] is asked before each picture and before writing it: once it answers false the
  /// run stops.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<List<String>>> adopt({
    required OcptProjectDatabase database,
    required String projectFilePath,
    bool Function()? isStillOpen,
    void Function(String assetId)? onAdopted,
  }) => guardResult("adopt", () {
    final run = _lastRun.then(
      (_) => _adoptAll(
        database: database,
        projectFilePath: projectFilePath,
        isStillOpen: isStillOpen ?? () => true,
        onAdopted: onAdopted,
      ),
    );
    _lastRun = run.then((_) {}, onError: (_) {});

    return run;
  });

  /// Copy every picture [database] still references, see [adopt].
  Future<List<String>> _adoptAll({
    required OcptProjectDatabase database,
    required String projectFilePath,
    required bool Function() isStillOpen,
    required void Function(String assetId)? onAdopted,
  }) async {
    final adopted = <String>[];
    if (!isStillOpen() || database.refusesUserWrite("adopt")) {
      return adopted;
    }

    final rows =
        await (database.select(database.ocptAssetsTable)
              ..where(
                (table) => table.kind.isInValues(_ocptAdoptedKinds.keys) & table.isDeleted.not(),
              )
              ..orderBy([(table) => OrderingTerm.asc(table.id)]))
            .get();

    for (final row in rows) {
      // A row whose id names no folder of its own has nowhere to be copied to.
      if (!ocptIsReferencedAssetPath(row.path) || ocptOwnedAssetFolderOfId(row.id) == null) {
        continue;
      }
      if (!isStillOpen()) {
        break;
      }

      final copy = await _copyOf(
        database: database,
        row: row,
        projectFilePath: projectFilePath,
        isStillOpen: isStillOpen,
      );
      if (copy == null || !isStillOpen()) {
        continue;
      }
      if (await _writeRow(database: database, read: row, copy: copy)) {
        adopted.add(row.id);
        onAdopted?.call(row.id);
      }
    }

    return adopted;
  }

  /// Get the owned files of the picture of [row]: the ones already beside the project, else the
  /// ones made from the file it names, else null. A file that cannot be read or written is logged
  /// by its type and answers null, so that the other pictures are still copied.
  Future<_OcptOwnedCopy?> _copyOf({
    required OcptProjectDatabase database,
    required OcptAssetRow row,
    required String projectFilePath,
    required bool Function() isStillOpen,
  }) async {
    _OcptOwnedCopy? copy;
    try {
      copy =
          await _copyOnDisk(assetId: row.id, projectFilePath: projectFilePath) ??
          await _copyFromOriginal(
            database: database,
            row: row,
            projectFilePath: projectFilePath,
            isStillOpen: isStillOpen,
          );
    } on Exception catch (error, stackTrace) {
      logger.w("A picture could not be copied: ${error.runtimeType}", null, stackTrace);
    }

    return copy;
  }

  /// Get the image and thumbnail already beside the project for the asset [assetId], as a version
  /// restored from before the copy leaves them, or null when there are none whole. The image is
  /// taken only when its bytes are the ones its name stands for.
  Future<_OcptOwnedCopy?> _copyOnDisk({
    required String assetId,
    required String projectFilePath,
  }) async {
    final relativeFolder = ocptOwnedAssetFolderOfId(assetId);
    final folderPath = relativeFolder == null
        ? null
        : ocptOwnedAssetFolderLocalPathOf(projectFilePath, relativeFolder);
    final folder = folderPath == null ? null : Directory(folderPath);
    if (folder == null || !folder.existsSync()) {
      return null;
    }

    // Sorted, so that two devices holding the same files take the same one.
    final names = [
      for (final entry in folder.listSync())
        if (entry is File && _ocptOwnedImageName.hasMatch(p.basename(entry.path)))
          p.basename(entry.path),
    ]..sort();
    for (final name in names) {
      final path = '$relativeFolder/$name';
      final thumbnailBytes = await store.read(
        projectFilePath: projectFilePath,
        relativePath: ocptOwnedImageThumbnailPathOf(path),
      );
      final imageBytes = await store.read(projectFilePath: projectFilePath, relativePath: path);
      if (thumbnailBytes == null || imageBytes == null) {
        continue;
      }

      final contentDigest = await ocptFileDigestOf(imageBytes);
      if (ocptOwnedImageRelativePath(assetId: assetId, contentDigest: contentDigest) == path) {
        return (
          path: path,
          contentDigest: contentDigest,
          thumbnailDigest: await ocptFileDigestOf(thumbnailBytes),
          byteLength: imageBytes.length,
        );
      }
    }

    return null;
  }

  /// Reduce the file [row] names and write the two files of its picture, or answer null when this
  /// device has no such file or may not read it ([_readablePathOf]), it is no picture, the project
  /// was closed while it was reduced (a closed project, which may be deleted next, gets no folder)
  /// or the files on disk are not the ones reduced.
  Future<_OcptOwnedCopy?> _copyFromOriginal({
    required OcptProjectDatabase database,
    required OcptAssetRow row,
    required String projectFilePath,
    required bool Function() isStillOpen,
  }) async {
    // A path written by another system names nothing here.
    if (!p.isAbsolute(row.path) || !File(row.path).existsSync()) {
      return null;
    }

    final source = await _readablePathOf(
      database: database,
      row: row,
      projectFilePath: projectFilePath,
    );
    if (source == null) {
      return null;
    }

    final image = await encoder.encodeFile(XFile(source), spec: _ocptAdoptedKinds[row.kind]!);
    if (image == null) {
      logger.w("A picture could not be copied: it could not be read as an image");
      return null;
    }
    if (!isStillOpen()) {
      return null;
    }

    final path = ocptOwnedImageRelativePath(assetId: row.id, contentDigest: image.contentDigest);
    await store.write(projectFilePath: projectFilePath, imagePath: path, image: image);
    // The store leaves a file already there alone, so what is on disk may be another one.
    if (!await _holds(projectFilePath, path, image.contentDigest) ||
        !await _holds(
          projectFilePath,
          ocptOwnedImageThumbnailPathOf(path),
          image.thumbnailDigest,
        )) {
      logger.w("A picture could not be copied: a damaged file is in the way");
      return null;
    }

    return (
      path: path,
      contentDigest: image.contentDigest,
      thumbnailDigest: image.thumbnailDigest,
      byteLength: image.byteLength,
    );
  }

  /// Get the path the file [row] names may be read at, or null when it may not be.
  ///
  /// It may in a project paired to no relay, when this device wrote the path of the row or no
  /// stamp says who did, and when the file lies inside the folder of the project, as the rows of
  /// an imported package or of a joining snapshot do. For that last case both are resolved, so
  /// that neither a link nor `..` passes for the folder, and the resolved file is the one read.
  Future<String?> _readablePathOf({
    required OcptProjectDatabase database,
    required OcptAssetRow row,
    required String projectFilePath,
  }) async {
    final pairings = await database.select(database.ocptSyncPairingsTable).get();
    if (pairings.isEmpty) {
      return row.path;
    }

    final stamp =
        await (database.select(database.ocptRowFieldVersionsTable)..where(
              (table) =>
                  table.targetTableName.equals(database.ocptAssetsTable.actualTableName) &
                  table.rowId.equals(row.id) &
                  table.columnName.equals(database.ocptAssetsTable.path.name),
            ))
            .getSingleOrNull();
    if (stamp == null || stamp.deviceId == await deviceId()) {
      return row.path;
    }

    final folder = await Directory(p.dirname(projectFilePath)).resolveSymbolicLinks();
    final file = await File(row.path).resolveSymbolicLinks();

    return p.isWithin(folder, file) ? file : null;
  }

  /// Tell whether the file at [relativePath] beside the project hashes to [digest].
  Future<bool> _holds(String projectFilePath, String relativePath, String digest) async {
    final bytes = await store.read(projectFilePath: projectFilePath, relativePath: relativePath);

    return bytes != null && await ocptFileDigestOf(bytes) == digest;
  }

  /// Point the row [read] at [copy] and answer whether it was written: not when it was removed or
  /// pointed elsewhere while its picture was being reduced.
  Future<bool> _writeRow({
    required OcptProjectDatabase database,
    required OcptAssetRow read,
    required _OcptOwnedCopy copy,
  }) => database.transaction(() async {
    final current = await (database.select(
      database.ocptAssetsTable,
    )..where((table) => table.id.equals(read.id) & table.isDeleted.not())).getSingleOrNull();
    if (current == null || current.path != read.path) {
      return false;
    }

    final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptAssetsTable,
      rowId: current.id,
      current: current,
      next: current.copyWith(
        path: copy.path,
        label: current.label.isEmpty ? _fileNameOf(current.path) : current.label,
        contentDigest: Value(copy.contentDigest),
        thumbnailDigest: Value(copy.thumbnailDigest),
        byteLength: Value(copy.byteLength),
      ),
      stamps: stamps,
    );
    await database
        .into(database.ocptSyncQuietTicksTable)
        .insertOnConflictUpdate(
          OcptSyncQuietTicksTableCompanion.insert(
            deviceId: stamps.deviceId,
            version: stamps.version,
            kind: OcptQuietTickKind.engine.name,
          ),
        );
    await stamps.flush(database);

    return true;
  });

  /// Get the name of the file [path] names, whichever system wrote it.
  String _fileNameOf(String path) =>
      p.isAbsolute(path) ? p.basename(path) : p.windows.basename(path);
}
