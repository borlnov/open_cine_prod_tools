// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_file_content.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_referenced_file_access.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_list_rows.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_image_files.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_annotation.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_panel.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_snapshot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_fractional_key.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_storyboard_annotation_kind.dart';
import 'package:uuid/uuid.dart';

/// CRUD over a screenplay's storyboard: its shots' panels and each panel's light annotation layer.
///
/// [assetsService] is the one place a panel's image `assets` row is minted or tombstoned
/// (`OcptAssetKind.storyboardPanelImage`). The image is a file the app owns beside the project
/// (`docs/adr/0039-owned-photos-next-to-the-project.md`): [replacePanelImage] writes it through
/// [store], and [loadStoryboard] says which of its files are on this device. A row naming a
/// picture by an absolute path is read as it is.
///
/// {@macro open_cine_prod_tools.tombstones}
///
/// **Order is `sortKey`, never `position`** — neither `storyboard_panels` nor
/// `storyboard_annotations` carries a `position` column at all: both are new in a schema version
/// that never needed one.
class OcptStoryboardService extends AbsOcptService {
  /// The service used to mint and tombstone a panel's image `assets` row.
  final OcptAssetsService assetsService;

  /// Resolves the device id every stamp this service's own writes carry — see
  /// [OcptDeviceIdGetter]. [tombstonePanelsOfShot] never calls it: it writes inside a caller's own
  /// transaction, and takes that caller's own [OcptRowStampService] instead.
  final OcptDeviceIdGetter deviceId;

  /// The reader of the projects this device joined.
  final OcptJoinedProjectsGetter joinedProjects;

  /// What writes the two files of a panel's image.
  final OcptOwnedImageStore store;

  /// Class constructor
  const OcptStoryboardService({
    required super.logger,
    required this.assetsService,
    required this.deviceId,
    required this.joinedProjects,
    this.store = const OcptOwnedImageStore(),
  });

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  ///
  /// Initialises the services this one owns, in the order they are listed in its constructor.
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    await assetsService.initLifeCycle();
  }

  /// Load every live panel of screenplay [screenplayId]'s shots, each carrying the files of its
  /// image and its live annotations, keyed by shot id. [projectFilePath] is the project file those
  /// files sit beside.
  ///
  /// Runs one query per table (`storyboard_panels`, `storyboard_annotations`, `assets`), joined in
  /// memory against the screenplay's own live shot ids — the same shape `OcptShotListService
  /// .loadShotList` keeps its own reads to, for the same reason: a storyboard is hundreds of rows,
  /// not millions.
  @useResult
  Future<OcptDatabaseResult<OcptStoryboardSnapshot>> loadStoryboard({
    required OcptProjectDatabase database,
    required String screenplayId,
    required String projectFilePath,
  }) => guardResult("loadStoryboard", () async {
    final shotIds = await _liveShotIdsOfScreenplay(database: database, screenplayId: screenplayId);
    if (shotIds.isEmpty) {
      return OcptStoryboardSnapshot(screenplayId: screenplayId, panelsByShotId: const {});
    }

    final panelRows =
        await (database.select(database.ocptStoryboardPanelsTable)
              ..where((table) => table.shotId.isIn(shotIds) & table.isDeleted.not())
              ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
            .get();

    final panelIds = panelRows.map((row) => row.id).toList(growable: false);

    final annotationRows = panelIds.isEmpty
        ? const <OcptStoryboardAnnotationRow>[]
        : await (database.select(database.ocptStoryboardAnnotationsTable)
                ..where((table) => table.panelId.isIn(panelIds) & table.isDeleted.not())
                ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
              .get();

    final annotationsByPanelId = <String, List<OcptStoryboardAnnotation>>{};
    for (final row in annotationRows) {
      annotationsByPanelId
          .putIfAbsent(row.panelId, () => [])
          .add(OcptStoryboardAnnotation.fromRow(row));
    }

    final imageAssetIds = {
      for (final row in panelRows)
        if (row.imageAssetId != null) row.imageAssetId!,
    };
    final assetById = await _liveAssetsById(database: database, assetIds: imageAssetIds);
    final access = await OcptReferencedFileAccess.load(
      database: database,
      projectFilePath: projectFilePath,
      deviceId: await deviceId(),
      joinedProjects: joinedProjects,
    );

    final panelsByShotId = <String, List<OcptStoryboardPanel>>{};
    for (final row in panelRows) {
      panelsByShotId
          .putIfAbsent(row.shotId, () => [])
          .add(
            OcptStoryboardPanel.fromRow(
              row: row,
              imageFiles: switch (assetById[row.imageAssetId]) {
                final asset? => OcptAssetImageFiles.read(
                  projectFilePath: projectFilePath,
                  path: asset.path,
                  imagePath: access.localPathOf(asset),
                ),
                null => null,
              },
              annotations: annotationsByPanelId[row.id] ?? const [],
            ),
          );
    }

    return OcptStoryboardSnapshot(screenplayId: screenplayId, panelsByShotId: panelsByShotId);
  });

  /// Create a new panel on shot [shotId] in [database], appended after its current last panel, and
  /// return its freshly generated id. No image yet — [replacePanelImage] is what imports one.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<String>> addPanel({
    required OcptProjectDatabase database,
    required String shotId,
  }) => guardResult("addPanel", () async {
    if (database.refusesUserWrite("addPanel")) {
      return null;
    }

    final id = const Uuid().v4();

    await database.transaction(() async {
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await _appendPanel(database: database, panelId: id, shotId: shotId, stamps: stamps);
      await stamps.flush(database);
    });

    return id;
  });

  /// Create a new panel on shot [shotId], appended after its current last panel and holding
  /// [image], whose files are written beside the project file [projectFilePath] with an `assets`
  /// row labelled [label]. Answers the ids of the panel and of its asset, or null when nothing was
  /// written, which is the case of a shot that is deleted.
  ///
  /// The files are written first and the two rows after, in one transaction, so a failure never
  /// leaves a panel without its image.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<({String panelId, String assetId})>> addPanelWithImage({
    required OcptProjectDatabase database,
    required String shotId,
    required String projectFilePath,
    required OcptEncodedImage image,
    required String label,
  }) => guardResult("addPanelWithImage", () async {
    if (database.refusesUserWrite("addPanelWithImage") ||
        await OcptShotListRows.liveShotRowOrNull(database: database, shotId: shotId) == null) {
      return null;
    }

    final panelId = const Uuid().v4();
    final assetId = const Uuid().v4();
    final path = ocptOwnedImageRelativePath(assetId: assetId, contentDigest: image.contentDigest);
    return store.keepIfNamed(
      projectFilePath: projectFilePath,
      relativePath: path,
      write: () => store.write(projectFilePath: projectFilePath, imagePath: path, image: image),
      name: () async {
        ({String panelId, String assetId})? written;
        await database.transaction(() async {
          if (await OcptShotListRows.liveShotRowOrNull(database: database, shotId: shotId) ==
              null) {
            return;
          }

          final stamps = await OcptRowStampService.seed(
            database: database,
            deviceId: await deviceId(),
          );
          await _insertImageAsset(
            database: database,
            assetId: assetId,
            label: label,
            image: image,
            stamps: stamps,
          );
          await _appendPanel(
            database: database,
            panelId: panelId,
            shotId: shotId,
            imageAssetId: assetId,
            stamps: stamps,
          );
          await stamps.flush(database);
          written = (panelId: panelId, assetId: assetId);
        });

        return written;
      },
    );
  });

  /// Replace panel [panelId]'s image with [image]: write its files beside the project file
  /// [projectFilePath], tombstone the previous image `assets` row (if it had one) and mint a fresh
  /// one labelled [label], re-pointing `imageAssetId` — the panel's own [panelId] never changes, so
  /// its annotations and its stamps stay attached to it. Answers the id of the new asset, or null
  /// when nothing was written.
  ///
  /// The files are written first and the row after, as an on-set photo's are: when no row comes to
  /// name them, they are taken back.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<String>> replacePanelImage({
    required OcptProjectDatabase database,
    required String panelId,
    required String projectFilePath,
    required OcptEncodedImage image,
    required String label,
  }) => guardResult("replacePanelImage", () async {
    if (database.refusesUserWrite("replacePanelImage") ||
        await _livePanelRowOrNull(database: database, panelId: panelId) == null) {
      return null;
    }

    final assetId = const Uuid().v4();
    final path = ocptOwnedImageRelativePath(assetId: assetId, contentDigest: image.contentDigest);
    return store.keepIfNamed(
      projectFilePath: projectFilePath,
      relativePath: path,
      write: () => store.write(projectFilePath: projectFilePath, imagePath: path, image: image),
      name: () async {
        String? writtenId;
        await database.transaction(() async {
          final current = await _livePanelRowOrNull(database: database, panelId: panelId);
          if (current == null) {
            return;
          }

          final stamps = await OcptRowStampService.seed(
            database: database,
            deviceId: await deviceId(),
          );

          if (current.imageAssetId != null) {
            await assetsService.tombstoneAsset(
              database: database,
              assetId: current.imageAssetId!,
              stamps: stamps,
            );
          }

          writtenId = await _insertImageAsset(
            database: database,
            assetId: assetId,
            label: label,
            image: image,
            stamps: stamps,
          );

          await OcptRowStampService.writeAndStamp(
            database: database,
            table: database.ocptStoryboardPanelsTable,
            rowId: panelId,
            current: current,
            next: current.copyWith(imageAssetId: Value(writtenId)),
            stamps: stamps,
          );
          await stamps.flush(database);
        });

        return writtenId;
      },
    );
  });

  /// Move panel [panelId] to [newPosition] (0-based) within its own shot's panels, by giving it a
  /// `sortKey` sitting between the two panels it lands between. Writes **exactly one row**.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> reorderPanel({
    required OcptProjectDatabase database,
    required String panelId,
    required int newPosition,
  }) => guardOutcome("reorderPanel", () async {
    if (database.refusesUserWrite("reorderPanel")) {
      return;
    }

    await database.transaction(() async {
      final panel = await _livePanelRowOrNull(database: database, panelId: panelId);
      if (panel == null) {
        return;
      }

      final others = (await _panelRowsOfShot(database: database, shotId: panel.shotId))
        ..removeWhere((row) => row.id == panelId);

      final clampedPosition = newPosition < 0
          ? 0
          : (newPosition > others.length ? others.length : newPosition);

      final sortKey = ocptFractionalKeyBetween(
        before: clampedPosition > 0 ? others[clampedPosition - 1].sortKey : null,
        after: clampedPosition < others.length ? others[clampedPosition].sortKey : null,
      );

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptStoryboardPanelsTable,
        rowId: panelId,
        current: panel,
        next: panel.copyWith(sortKey: sortKey),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Update panel [panelId]'s free comment.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> updatePanelComment({
    required OcptProjectDatabase database,
    required String panelId,
    required String comment,
  }) => guardOutcome("updatePanelComment", () async {
    if (database.refusesUserWrite("updatePanelComment")) {
      return;
    }

    await database.transaction(() async {
      final current = await _livePanelRowOrNull(database: database, panelId: panelId);
      if (current == null) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptStoryboardPanelsTable,
        rowId: panelId,
        current: current,
        next: current.copyWith(comment: comment),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Tombstone panel [panelId], its annotations and its image `assets` row (if it had one), in one
  /// transaction.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> deletePanel({
    required OcptProjectDatabase database,
    required String panelId,
  }) => guardOutcome("deletePanel", () async {
    if (database.refusesUserWrite("deletePanel")) {
      return;
    }

    await database.transaction(() async {
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await _tombstonePanel(database: database, panelId: panelId, stamps: stamps);
      await stamps.flush(database);
    });
  });

  /// Add a mark of [kind] to panel [panelId] at the normalised point/segment `(x1, y1)`-`(x2, y2)`,
  /// appended after the panel's current last mark, and return its freshly
  /// generated id.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<String>> addAnnotation({
    required OcptProjectDatabase database,
    required String panelId,
    required OcptStoryboardAnnotationKind kind,
    required double x1,
    required double y1,
    double x2 = 0,
    double y2 = 0,
    String text = '',
  }) => guardResult("addAnnotation", () async {
    if (database.refusesUserWrite("addAnnotation")) {
      return null;
    }

    final id = const Uuid().v4();

    await database.transaction(() async {
      final existing = await _annotationRowsOfPanel(database: database, panelId: panelId);

      final row = OcptStoryboardAnnotationRow(
        id: id,
        panelId: panelId,
        kind: kind,
        sortKey: ocptFractionalKeyBetween(before: existing.isEmpty ? null : existing.last.sortKey),
        x1: x1,
        y1: y1,
        x2: x2,
        y2: y2,
        labelText: text,
        isDeleted: false,
      );

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptStoryboardAnnotationsTable,
        rowId: id,
        current: null,
        next: row,
        stamps: stamps,
      );
      await stamps.flush(database);
    });

    return id;
  });

  /// Update annotation [annotationId]'s geometry and/or text, whichever is passed as something
  /// other than [Value.absent].
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> updateAnnotation({
    required OcptProjectDatabase database,
    required String annotationId,
    Value<double> x1 = const Value.absent(),
    Value<double> y1 = const Value.absent(),
    Value<double> x2 = const Value.absent(),
    Value<double> y2 = const Value.absent(),
    Value<String> text = const Value.absent(),
  }) => guardOutcome("updateAnnotation", () async {
    if (database.refusesUserWrite("updateAnnotation")) {
      return;
    }

    final companion = OcptStoryboardAnnotationsTableCompanion(
      x1: x1,
      y1: y1,
      x2: x2,
      y2: y2,
      labelText: text,
    );

    await database.transaction(() async {
      final current = await (database.select(
        database.ocptStoryboardAnnotationsTable,
      )..where((table) => table.id.equals(annotationId) & table.isDeleted.not())).getSingleOrNull();
      if (current == null) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptStoryboardAnnotationsTable,
        rowId: annotationId,
        current: current,
        next: current.copyWithCompanion(companion),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Tombstone annotation [annotationId].
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> deleteAnnotation({
    required OcptProjectDatabase database,
    required String annotationId,
  }) => guardOutcome("deleteAnnotation", () async {
    if (database.refusesUserWrite("deleteAnnotation")) {
      return;
    }

    await database.transaction(() async {
      final current = await (database.select(
        database.ocptStoryboardAnnotationsTable,
      )..where((table) => table.id.equals(annotationId) & table.isDeleted.not())).getSingleOrNull();
      if (current == null) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptStoryboardAnnotationsTable,
        rowId: annotationId,
        current: current,
        next: current.copyWith(isDeleted: true),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Tombstone every panel of shot [shotId] — its annotations and its image `assets` row along
  /// with each one — for `OcptShotListService.deleteShot`'s and `.tombstoneShotsOfScreenplay`'s own
  /// cascade.
  ///
  /// **Unguarded**, exactly as `OcptShotListService.tombstoneShotsOfScreenplay` is: its only caller
  /// has already refused the write on a preview connection and is already inside the transaction
  /// removing the shot, so a second guard here would only be able to disagree with the first — and
  /// stamps through [stamps], that caller's own instance, for the same reason.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  Future<void> tombstonePanelsOfShot({
    required OcptProjectDatabase database,
    required String shotId,
    required OcptRowStampService? stamps,
  }) async {
    final panelRows = await _panelRowsOfShot(database: database, shotId: shotId);
    for (final panel in panelRows) {
      await _tombstonePanel(database: database, panelId: panel.id, stamps: stamps, panel: panel);
    }
  }

  /// Tombstone panel [panelId]'s annotations, then the panel itself and its image `assets` row (if
  /// any) — the write body [deletePanel] and [tombstonePanelsOfShot] share, taking [stamps] as
  /// given by whichever transaction is already open around it. [panel] may be passed to skip the
  /// lookup when the caller already has the row (as [tombstonePanelsOfShot] does).
  Future<void> _tombstonePanel({
    required OcptProjectDatabase database,
    required String panelId,
    required OcptRowStampService? stamps,
    OcptStoryboardPanelRow? panel,
  }) async {
    final annotationRows = await _annotationRowsOfPanel(database: database, panelId: panelId);
    for (final row in annotationRows) {
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptStoryboardAnnotationsTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(isDeleted: true),
        stamps: stamps,
      );
    }

    final current = panel ?? await _livePanelRowOrNull(database: database, panelId: panelId);
    if (current == null) {
      return;
    }

    if (current.imageAssetId != null) {
      await assetsService.tombstoneAsset(
        database: database,
        assetId: current.imageAssetId!,
        stamps: stamps,
      );
    }

    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptStoryboardPanelsTable,
      rowId: panelId,
      current: current,
      next: current.copyWith(isDeleted: true),
      stamps: stamps,
    );
  }

  /// Get every live shot id of screenplay [screenplayId].
  Future<List<String>> _liveShotIdsOfScreenplay({
    required OcptProjectDatabase database,
    required String screenplayId,
  }) async {
    final rows = await (database.select(
      database.ocptShotsTable,
    )..where((table) => table.screenplayId.equals(screenplayId) & table.isDeleted.not())).get();
    return rows.map((row) => row.id).toList(growable: false);
  }

  /// Write panel [panelId] after the last one of shot [shotId], holding the image [imageAssetId]
  /// when one is given, stamped through [stamps].
  Future<void> _appendPanel({
    required OcptProjectDatabase database,
    required String panelId,
    required String shotId,
    required OcptRowStampService stamps,
    String? imageAssetId,
  }) async {
    final existing = await _panelRowsOfShot(database: database, shotId: shotId);

    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptStoryboardPanelsTable,
      rowId: panelId,
      current: null,
      next: OcptStoryboardPanelRow(
        id: panelId,
        shotId: shotId,
        sortKey: ocptFractionalKeyBetween(before: existing.isEmpty ? null : existing.last.sortKey),
        imageAssetId: imageAssetId,
        comment: '',
        isDeleted: false,
      ),
      stamps: stamps,
    );
  }

  /// Insert the `assets` row [assetId] of the owned panel image [image], whose files are already
  /// written, labelled [label], stamped through [stamps], and return its id.
  Future<String> _insertImageAsset({
    required OcptProjectDatabase database,
    required String assetId,
    required String label,
    required OcptEncodedImage image,
    required OcptRowStampService stamps,
  }) => assetsService.insertOwnedAsset(
    database: database,
    assetId: assetId,
    kind: OcptAssetKind.storyboardPanelImage,
    content: OcptOwnedPictureContent(image),
    label: label,
    stamps: stamps,
  );

  /// Get every live `assets` row of [assetIds], keyed by id — a row [assetIds] names but that no
  /// longer exists, or is tombstoned, is simply absent from the map, which is how a caller reads
  /// "file reference gone" the same way an unresolved path already reads (ADR 0013).
  Future<Map<String, OcptAssetRow>> _liveAssetsById({
    required OcptProjectDatabase database,
    required Set<String> assetIds,
  }) async {
    if (assetIds.isEmpty) {
      return const {};
    }

    final rows = await (database.select(
      database.ocptAssetsTable,
    )..where((table) => table.id.isIn(assetIds) & table.isDeleted.not())).get();
    return {for (final row in rows) row.id: row};
  }

  /// Get every live panel row of shot [shotId], ordered by `sortKey`.
  Future<List<OcptStoryboardPanelRow>> _panelRowsOfShot({
    required OcptProjectDatabase database,
    required String shotId,
  }) =>
      (database.select(database.ocptStoryboardPanelsTable)
            ..where((table) => table.shotId.equals(shotId) & table.isDeleted.not())
            ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
          .get();

  /// Read back the live panel row [panelId], or null if it doesn't exist or have been tombstoned.
  Future<OcptStoryboardPanelRow?> _livePanelRowOrNull({
    required OcptProjectDatabase database,
    required String panelId,
  }) => (database.select(
    database.ocptStoryboardPanelsTable,
  )..where((table) => table.id.equals(panelId) & table.isDeleted.not())).getSingleOrNull();

  /// Get every live annotation row of panel [panelId], ordered by `sortKey`.
  Future<List<OcptStoryboardAnnotationRow>> _annotationRowsOfPanel({
    required OcptProjectDatabase database,
    required String panelId,
  }) =>
      (database.select(database.ocptStoryboardAnnotationsTable)
            ..where((table) => table.panelId.equals(panelId) & table.isDeleted.not())
            ..orderBy([(table) => OrderingTerm.asc(table.sortKey)]))
          .get();

  /// {@macro act_life_cycle.MixinWithLifeCycleDispose.disposeLifeCycle}
  ///
  /// Disposes the services this one owns, in the reverse order they were initialised.
  @override
  Future<void> disposeLifeCycle() async {
    await assetsService.disposeLifeCycle();

    return super.disposeLifeCycle();
  }
}
