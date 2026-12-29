// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_photo.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_fractional_key.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:uuid/uuid.dart';

/// Reads and writes the continuity photos taken or imported on set: one `assets` row of kind
/// `OcptAssetKind.onSetPhoto` per photo, and the two files the app wrote beside the project.
///
/// A photo is about **exactly one of a sequence, a shot and a take**. Its files are written
/// once and never modified or deleted (`OcptOwnedImageStore`); taking a photo off buries its row,
/// and a shot or a take that is deleted buries its photos (`OcptOnSetPhotoOps`). The row itself is
/// minted and buried by [OcptAssetsService], the only place that creates or tombstones an asset
/// reference.
class OcptOnSetPhotosService extends AbsOcptService {
  /// Resolves the device id every stamp this service makes carries — see [OcptDeviceIdGetter].
  final OcptDeviceIdGetter deviceId;

  /// The service minting and burying the `assets` rows.
  final OcptAssetsService assetsService;

  /// What writes the two files of a photo.
  final OcptOwnedImageStore store;

  /// Class constructor
  const OcptOnSetPhotosService({
    required super.logger,
    required this.deviceId,
    required this.assetsService,
    this.store = const OcptOwnedImageStore(),
  });

  /// Get every live on-set photo of the project, in the order they were added.
  @useResult
  Future<OcptDatabaseResult<List<OcptOnSetPhoto>>> loadPhotos({
    required OcptProjectDatabase database,
  }) => guardResult("loadPhotos", () async {
    final rows =
        await (database.select(database.ocptAssetsTable)
              ..where(
                (table) =>
                    table.kind.equals(OcptAssetKind.onSetPhoto.name) &
                    table.isDeleted.equals(false),
              )
              ..orderBy([
                (table) => OrderingTerm.asc(table.sortKey),
                (table) => OrderingTerm.asc(table.addedAt),
                (table) => OrderingTerm.asc(table.id),
              ]))
            .get();

    return [for (final row in rows) OcptOnSetPhoto.fromRow(row)];
  });

  /// Write the files of [photo] beside the project file [projectFilePath] and the row naming them,
  /// about the shot [shotId], the sequence [sceneId] or the take [takeId] (exactly one of the
  /// three), under [topic] and showing the character [roleId] when it does. [caption] is trimmed.
  /// Answers the id of the new photo, or null when nothing was written.
  ///
  /// The files are written first and the row after: when the row fails, they are taken back. A
  /// file missing under a row is a normal state.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<String>> addPhoto({
    required OcptProjectDatabase database,
    required String projectFilePath,
    required OcptEncodedImage photo,
    String? shotId,
    String? sceneId,
    String? takeId,
    required OcptOnSetTopic topic,
    String? roleId,
    String caption = '',
  }) => guardResult("addPhoto", () async {
    if (database.refusesUserWrite("addPhoto")) {
      return null;
    }

    final subjects = [shotId, sceneId, takeId].where((id) => id != null).length;
    if (subjects != 1) {
      return null;
    }

    final id = const Uuid().v4();
    final path = ocptOwnedImageRelativePath(assetId: id, contentDigest: photo.contentDigest);
    return store.keepIfNamed(
      projectFilePath: projectFilePath,
      relativePath: path,
      write: () => store.write(projectFilePath: projectFilePath, imagePath: path, image: photo),
      name: () async {
        await database.transaction(() async {
          final lastLive =
              await (database.select(database.ocptAssetsTable)
                    ..where(
                      (table) =>
                          table.kind.equals(OcptAssetKind.onSetPhoto.name) &
                          table.isDeleted.equals(false),
                    )
                    ..orderBy([(table) => OrderingTerm.desc(table.sortKey)])
                    ..limit(1))
                  .getSingleOrNull();
          final stamps = await OcptRowStampService.seed(
            database: database,
            deviceId: await deviceId(),
          );
          await assetsService.insertAsset(
            database: database,
            id: id,
            kind: OcptAssetKind.onSetPhoto,
            path: path,
            label: caption.trim(),
            sortKey: ocptFractionalKeyBetween(before: lastLive?.sortKey),
            shotId: shotId,
            sceneId: sceneId,
            takeId: takeId,
            roleId: roleId,
            topic: topic,
            contentDigest: photo.contentDigest,
            thumbnailDigest: photo.thumbnailDigest,
            byteLength: photo.byteLength,
            stamps: stamps,
          );
          await stamps.flush(database);
        });

        return id;
      },
    );
  });

  /// Take the photo [photoId] off: its row becomes a tombstone and its files stay where they are.
  /// A photo that is gone or already off is left alone.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> removePhoto({
    required OcptProjectDatabase database,
    required String photoId,
  }) => guardOutcome("removePhoto", () async {
    if (database.refusesUserWrite("removePhoto")) {
      return;
    }

    await database.transaction(() async {
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await assetsService.tombstoneAsset(database: database, assetId: photoId, stamps: stamps);
      await stamps.flush(database);
    });
  });
}
