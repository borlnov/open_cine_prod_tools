// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/constants/ocpt_asset_file_types.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_file_digest.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_document_reader.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_file_content.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_referenced_file_access.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/ocpt_owned_document_reading.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_image_spec.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_quiet_tick_kind.dart';
import 'package:path/path.dart' as p;

/// The sizing of each kind of picture a row may still name by the path of a file of the user's.
const _ocptAdoptedPictures = {
  OcptAssetKind.storyboardPanelImage: OcptOwnedImageSpec.storyboardPanelImage,
  OcptAssetKind.floorPlanUnderlay: OcptOwnedImageSpec.floorPlanUnderlay,
  OcptAssetKind.personPhoto: OcptOwnedImageSpec.resourcePhoto,
  OcptAssetKind.locationPhoto: OcptOwnedImageSpec.resourcePhoto,
  OcptAssetKind.elementPhoto: OcptOwnedImageSpec.resourcePhoto,
};

/// The kinds of documents a row may still name that way, copied as they are.
const _ocptAdoptedDocuments = {OcptAssetKind.document, OcptAssetKind.receipt};

/// The name the image of an owned asset is written under.
final _ocptOwnedImageName = RegExp(
  '^[0-9a-f]{$ocptOwnedImageShortDigestLength}\\$ocptOwnedImageExtension\$',
);

/// The name the document of an owned asset is written under.
final _ocptOwnedDocumentName = RegExp(
  '^[0-9a-f]{$ocptOwnedImageShortDigestLength}\\.(${ocptDocumentFileExtensions.join('|')})\$',
);

/// What a row gains once the app owns its picture.
typedef _OcptOwnedCopy = ({
  String path,
  String contentDigest,
  String? thumbnailDigest,
  int byteLength,
  List<String> written,
});

/// Turn the photos, documents, receipts, storyboard images and floor plan underlays a project
/// still references, by the absolute path of a file of the user's, into files the app owns beside
/// the project (`docs/adr/0045-storyboard-images-and-underlays-are-owned.md`), so that they reach
/// the other devices. A picture is reduced and given a thumbnail, a document is copied as it is.
///
/// The row is updated in place: the same asset, its path now relative to the project file, with
/// the digests and the size of the files. A row whose files are neither beside the project nor
/// made from a file this device may follow and has is left as it is, for a device that has it, and
/// tried again at the next opening. The user's own file is read, never written.
///
/// Which file of the user's may be read is [OcptReferencedFileAccess]'s answer: what is read here
/// is then sent to everyone, with no gesture of the person owning it.
///
/// The writes are nobody's edit and are recorded as the engine's (`sync_quiet_ticks`), so that a
/// picture another device replaced or removed meanwhile raises no conflict.
class OcptReferencedFileAdoptionService extends AbsOcptService {
  /// Resolves the device id the writes of this service are stamped with.
  final OcptDeviceIdGetter deviceId;

  /// The reader of the projects this device joined.
  final OcptJoinedProjectsGetter joinedProjects;

  /// What reduces the file of the user's to the two files of an owned image.
  final OcptOwnedImageEncoder encoder;

  /// What writes those files.
  final OcptOwnedImageStore store;

  /// What reads a document of the user's.
  final OcptOwnedDocumentReader reader;

  /// Completed once the last run asked for is done: runs go one at a time.
  Future<void> _lastRun = Future.value();

  /// Class constructor
  OcptReferencedFileAdoptionService({
    required super.logger,
    required this.deviceId,
    required this.joinedProjects,
    this.encoder = const OcptOwnedImageEncoder(),
    this.store = const OcptOwnedImageStore(),
    this.reader = const OcptOwnedDocumentReader(),
  });

  /// Copy, one file at a time, what [database], the file of the project at [projectFilePath],
  /// still references, and answer the ids of the assets copied, each also told to [onAdopted] as
  /// soon as its row is written.
  ///
  /// A run asked for while another is going waits for it, then looks at what it left.
  /// [isStillOpen] is asked before each file and before writing it: once it answers false the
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

  /// Copy every file [database] still references, see [adopt].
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
                (table) =>
                    table.kind.isInValues([
                      ..._ocptAdoptedPictures.keys,
                      ..._ocptAdoptedDocuments,
                    ]) &
                    table.isDeleted.not(),
              )
              ..orderBy([(table) => OrderingTerm.asc(table.id)]))
            .get();

    // Loaded at the first file read from its own place, then kept for the run.
    Future<OcptReferencedFileAccess>? loaded;
    Future<OcptReferencedFileAccess> access() async => loaded ??= OcptReferencedFileAccess.load(
      database: database,
      projectFilePath: projectFilePath,
      deviceId: await deviceId(),
      joinedProjects: joinedProjects,
    );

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
        access: access,
      );
      if (copy == null) {
        continue;
      }
      if (await _keep(
        database: database,
        row: row,
        projectFilePath: projectFilePath,
        copy: copy,
        isStillOpen: isStillOpen,
      )) {
        adopted.add(row.id);
        onAdopted?.call(row.id);
      }
    }

    return adopted;
  }

  /// Point the row read at [copy] and answer whether it was. When it is not, the files written
  /// for the copy are taken back ([_takeBackUnnamed]).
  Future<bool> _keep({
    required OcptProjectDatabase database,
    required OcptAssetRow row,
    required String projectFilePath,
    required _OcptOwnedCopy copy,
    required bool Function() isStillOpen,
  }) async {
    var isKept = false;
    try {
      if (isStillOpen()) {
        isKept = await _writeRow(database: database, read: row, copy: copy);
      }
    } finally {
      if (!isKept && copy.written.isNotEmpty) {
        await _takeBackUnnamed(
          database: database,
          assetId: row.id,
          projectFilePath: projectFilePath,
          written: copy.written,
        );
      }
    }

    return isKept;
  }

  /// Take back the files [written] for the asset [assetId] that its row does not name, asking the
  /// row what it holds now: another device's identical copy may have been merged meanwhile. When
  /// the database can no longer be asked, a project closed among others, they are all left: a file
  /// no row names costs some room, a file a row names and lacks costs the picture.
  Future<void> _takeBackUnnamed({
    required OcptProjectDatabase database,
    required String assetId,
    required String projectFilePath,
    required List<String> written,
  }) async {
    final (:isAsked, :path) = await _namedPathOf(database, assetId);
    if (!isAsked) {
      return;
    }

    await store.takeBack(
      projectFilePath: projectFilePath,
      relativePaths: [
        for (final file in written)
          if (path == null || (file != path && file != ocptOwnedImageThumbnailPathOf(path))) file,
      ],
    );
  }

  /// Get the path the row [assetId] holds, null when it is gone, and whether the database could be
  /// asked.
  Future<({bool isAsked, String? path})> _namedPathOf(
    OcptProjectDatabase database,
    String assetId,
  ) async {
    var named = (isAsked: false, path: null as String?);
    try {
      final row = await (database.select(
        database.ocptAssetsTable,
      )..where((table) => table.id.equals(assetId) & table.isDeleted.not())).getSingleOrNull();
      named = (isAsked: true, path: row?.path);
    } catch (error, stackTrace) {
      logger.w("A written file is left: ${error.runtimeType}", null, stackTrace);
    }

    return named;
  }

  /// Get the owned files of [row]: the ones already beside the project, else the ones made from
  /// the file it names, else null. A file that cannot be read or written is logged by its type and
  /// answers null, so that the other rows are still copied.
  Future<_OcptOwnedCopy?> _copyOf({
    required OcptProjectDatabase database,
    required OcptAssetRow row,
    required String projectFilePath,
    required bool Function() isStillOpen,
    required Future<OcptReferencedFileAccess> Function() access,
  }) async {
    _OcptOwnedCopy? copy;
    try {
      copy =
          await _copyOnDisk(row: row, projectFilePath: projectFilePath) ??
          await _copyFromOriginal(
            database: database,
            row: row,
            projectFilePath: projectFilePath,
            isStillOpen: isStillOpen,
            access: access,
          );
    } on Exception catch (error, stackTrace) {
      logger.w("A file could not be copied: ${error.runtimeType}", null, stackTrace);
    }

    return copy;
  }

  /// Get the files already beside the project for the asset of [row], as a version restored from
  /// before the copy leaves them, or null when there are none whole. A file is taken only when its
  /// bytes are the ones its name stands for.
  Future<_OcptOwnedCopy?> _copyOnDisk({
    required OcptAssetRow row,
    required String projectFilePath,
  }) async {
    final relativeFolder = ocptOwnedAssetFolderOfId(row.id);
    final folderPath = relativeFolder == null
        ? null
        : ocptOwnedAssetFolderLocalPathOf(projectFilePath, relativeFolder);
    final folder = folderPath == null ? null : Directory(folderPath);
    if (folder == null || !folder.existsSync()) {
      return null;
    }

    final isDocument = _ocptAdoptedDocuments.contains(row.kind);
    final expected = isDocument ? _ocptOwnedDocumentName : _ocptOwnedImageName;
    // Sorted, so that two devices holding the same files take the same one.
    final names = [
      for (final entry in folder.listSync())
        if (entry is File && expected.hasMatch(p.basename(entry.path))) p.basename(entry.path),
    ]..sort();
    for (final name in names) {
      final path = '$relativeFolder/$name';
      final bytes = await store.read(projectFilePath: projectFilePath, relativePath: path);
      final thumbnailBytes = isDocument
          ? null
          : await store.read(
              projectFilePath: projectFilePath,
              relativePath: ocptOwnedImageThumbnailPathOf(path),
            );
      if (bytes == null || (!isDocument && thumbnailBytes == null)) {
        continue;
      }

      final contentDigest = await ocptFileDigestOf(bytes);
      final named = ocptOwnedDocumentRelativePath(
        assetId: row.id,
        contentDigest: contentDigest,
        extension: p.extension(name).substring(1),
      );
      if (named == path) {
        return (
          path: path,
          contentDigest: contentDigest,
          thumbnailDigest: thumbnailBytes == null ? null : await ocptFileDigestOf(thumbnailBytes),
          byteLength: bytes.length,
          written: const <String>[],
        );
      }
    }

    return null;
  }

  /// Read the file [row] names and write the files the app owns of it, or answer null when this
  /// device has no such file or may not follow its path, it cannot be taken, the project was closed
  /// while it was read (a closed project, which may be deleted next, gets no folder) or the files
  /// on disk are not the ones made.
  Future<_OcptOwnedCopy?> _copyFromOriginal({
    required OcptProjectDatabase database,
    required OcptAssetRow row,
    required String projectFilePath,
    required bool Function() isStillOpen,
    required Future<OcptReferencedFileAccess> Function() access,
  }) async {
    final source = (await access()).localPathOf(row);
    if (source.isEmpty || !File(source).existsSync()) {
      return null;
    }

    final content = await _contentOf(row.kind, XFile(source));
    if (content == null || !isStillOpen()) {
      return null;
    }

    final path = content.relativePathOf(row.id);
    final files = {
      path: content.contentDigest,
      if (content.thumbnailDigest case final digest?) ocptOwnedImageThumbnailPathOf(path): digest,
    };
    final written = [
      for (final file in files.keys)
        if (!store.holds(projectFilePath: projectFilePath, relativePath: file)) file,
    ];
    var isWhole = false;
    try {
      await content.write(store: store, projectFilePath: projectFilePath, relativePath: path);
      // The store leaves a file already there alone, so what is on disk may be another one.
      isWhole = true;
      for (final MapEntry(key: file, value: digest) in files.entries) {
        isWhole = isWhole && await _holds(projectFilePath, file, digest);
      }
    } finally {
      if (!isWhole) {
        await _takeBackUnnamed(
          database: database,
          assetId: row.id,
          projectFilePath: projectFilePath,
          written: written,
        );
      }
    }
    if (!isWhole) {
      logger.w("A file could not be copied: a damaged file is in the way");
      return null;
    }

    return (
      path: path,
      contentDigest: content.contentDigest,
      thumbnailDigest: content.thumbnailDigest,
      byteLength: content.byteLength,
      written: written,
    );
  }

  /// Get what the app keeps of [file], named by a row of kind [kind]: the reduced picture or the
  /// document as it is, or null when it cannot be taken, which is logged.
  Future<OcptOwnedFileContent?> _contentOf(OcptAssetKind kind, XFile file) async {
    final spec = _ocptAdoptedPictures[kind];
    if (spec != null) {
      // A plan or a board was imported whatever its extension; a photo of the resources is taken
      // only as a picker would have.
      final image = spec == OcptOwnedImageSpec.resourcePhoto
          ? await encoder.encodePickedPhoto(file, spec: spec)
          : await encoder.encodeFile(file, spec: spec);
      if (image == null) {
        logger.w("A file could not be copied: it could not be read as an image");
      }

      return image == null ? null : OcptOwnedPictureContent(image);
    }

    final reading = await reader.read(file);
    if (reading is OcptOwnedDocumentRead) {
      return OcptOwnedDocumentContent(reading.document);
    }
    logger.w("A file could not be copied: ${reading.runtimeType}");

    return null;
  }

  /// Tell whether the file at [relativePath] beside the project hashes to [digest].
  Future<bool> _holds(String projectFilePath, String relativePath, String digest) async {
    final bytes = await store.read(projectFilePath: projectFilePath, relativePath: relativePath);

    return bytes != null && await ocptFileDigestOf(bytes) == digest;
  }

  /// Point the row [read] at [copy] and answer whether it was written: not when it was removed or
  /// pointed elsewhere while its file was being read.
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
