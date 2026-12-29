// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_file_content.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:uuid/uuid.dart';

/// CRUD over `assets`, the rows referencing a binary file by path — a person's headshot, a
/// location's scouting photos, an element's photo, a signed release, a filming permit.
///
/// {@macro open_cine_prod_tools.tombstones}
///
/// **No byte of a file is ever read, copied or written here.** A caller that owns the file (a
/// continuity photo, a storyboard image, a floor plan underlay) writes it itself before asking for
/// the row, see `docs/adr/0013-binary-assets-referenced-by-path.md` and `OcptAssetsTable`'s own
/// doc comment. A path that resolves to nothing later is a normal state the UI reports rather than
/// an error.
///
/// It exists because **four different owners reference files the same way** and only one of them
/// used to: the row is the same row whether a person, a location or an element owns it, and the
/// only thing that varies is which of the three nullable owner columns is filled. The services that
/// own those subjects (`OcptPeopleService`, `OcptLocationsService`, `OcptElementsService`) take one
/// of these and write their own `…AssetId` column beside the row it mints, since which asset is
/// *the* headshot is a fact about the person rather than about the file.
class OcptAssetsService extends AbsOcptService {
  /// Resolves the device id every stamp this service's own writes carry — see
  /// [OcptDeviceIdGetter]. [insertAsset], [tombstoneAsset] and [erasePersonAssets] never call it:
  /// they write inside a caller's own transaction, and take that caller's own
  /// [OcptRowStampService] instead.
  final OcptDeviceIdGetter deviceId;

  /// Class constructor
  const OcptAssetsService({required super.logger, required this.deviceId});

  /// Insert one `assets` row of [kind] pointing at [path] and return its freshly generated id.
  ///
  /// Exactly one of [personId], [locationId], [elementId] and [budgetEntryId] names the subject for
  /// every kind but `OcptAssetKind.storyboardPanelImage` and `OcptAssetKind.floorPlanUnderlay`,
  /// whose owner points at the asset instead (`OcptAssetsTable`'s own doc comment) — the caller is
  /// what knows which, and passing none for any other kind would produce a row nothing can ever
  /// list.
  ///
  /// [validFrom] and [validUntil] are the document's own validity window — a filming permit runs
  /// from a date to a date — and are null by default, exactly as `OcptAssetsTable.validFrom`'s own
  /// doc comment reads null: "nobody has recorded one", never "valid forever". Meaningless for
  /// anything but a document, and left null by every caller that references a photo.
  ///
  /// An on-set photo (`OcptAssetKind.onSetPhoto`) names none of those four: it is about exactly one
  /// of [sceneId], [shotId] and [takeId], is listed under [topic], may show the character [roleId],
  /// and carries the digests and the [byteLength] of the files the app wrote for it
  /// (`docs/adr/0039-owned-photos-next-to-the-project.md`). Its [path] is then relative to the
  /// project file, and its [id] is given, since the path holds it and so is known before the row.
  /// A storyboard panel image and a floor plan underlay are owned files too, inserted the same way
  /// with their [id], digests and [byteLength], their caller having written the files.
  ///
  /// **Unguarded on purpose**: every caller is a service method that has already refused the write
  /// on a previewed database and is running inside its own transaction, so a second guard here
  /// would answer a question already answered — and answer it too late to roll the rest back.
  /// Stamps through [stamps] — the caller's own instance — rather than resolving a device id of its
  /// own, exactly as `OcptShotListService.detachShotsFromDeletedScenes` does.
  Future<String> insertAsset({
    required OcptProjectDatabase database,
    required OcptAssetKind kind,
    required String path,
    String label = "",
    String sortKey = "",
    String? personId,
    String? locationId,
    String? elementId,
    String? budgetEntryId,
    DateTime? validFrom,
    DateTime? validUntil,
    String? id,
    String? sceneId,
    String? shotId,
    String? takeId,
    String? roleId,
    OcptOnSetTopic? topic,
    String? contentDigest,
    String? thumbnailDigest,
    int? byteLength,
    required OcptRowStampService? stamps,
  }) async {
    final assetId = id ?? const Uuid().v4();

    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptAssetsTable,
      rowId: assetId,
      current: null,
      next: OcptAssetRow(
        id: assetId,
        kind: kind,
        path: path,
        label: label,
        addedAt: DateTime.now(),
        sortKey: sortKey,
        isDeleted: false,
        personId: personId,
        locationId: locationId,
        elementId: elementId,
        budgetEntryId: budgetEntryId,
        validFrom: validFrom,
        validUntil: validUntil,
        sceneId: sceneId,
        shotId: shotId,
        takeId: takeId,
        roleId: roleId,
        topic: topic,
        contentDigest: contentDigest,
        thumbnailDigest: thumbnailDigest,
        byteLength: byteLength,
      ),
      stamps: stamps,
    );

    return assetId;
  }

  /// Insert the `assets` row of the file the app owns holding [content], whose files the caller has
  /// written at `content.relativePathOf(assetId)`, and return [assetId].
  ///
  /// The subject is named as [insertAsset] names it, and the same rules apply: unguarded, inside
  /// the caller's transaction, stamping through [stamps].
  Future<String> insertOwnedAsset({
    required OcptProjectDatabase database,
    required String assetId,
    required OcptAssetKind kind,
    required OcptOwnedFileContent content,
    required String label,
    String? personId,
    String? locationId,
    String? elementId,
    String? budgetEntryId,
    String sortKey = "",
    required OcptRowStampService? stamps,
  }) => insertAsset(
    database: database,
    id: assetId,
    kind: kind,
    path: content.relativePathOf(assetId),
    label: label,
    personId: personId,
    locationId: locationId,
    elementId: elementId,
    budgetEntryId: budgetEntryId,
    sortKey: sortKey,
    contentDigest: content.contentDigest,
    thumbnailDigest: content.thumbnailDigest,
    byteLength: content.byteLength,
    stamps: stamps,
  );

  /// Tombstone the `assets` row [assetId], if there is one.
  ///
  /// **Unguarded, for the reason [insertAsset] is**: this is the half of a replacement that runs
  /// inside a caller's transaction — a column pointing at one file has no history worth keeping,
  /// only an orphan to tombstone. [removeAsset] is the guarded entry point a user's own "remove
  /// this file" gesture goes through. Stamps through [stamps], for the same reason [insertAsset]
  /// does.
  Future<void> tombstoneAsset({
    required OcptProjectDatabase database,
    required String assetId,
    required OcptRowStampService? stamps,
  }) async {
    final current = await (database.select(
      database.ocptAssetsTable,
    )..where((table) => table.id.equals(assetId))).getSingleOrNull();

    if (current == null) {
      return;
    }

    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptAssetsTable,
      rowId: assetId,
      current: current,
      next: current.copyWith(isDeleted: true),
      stamps: stamps,
    );
  }

  /// Drop the reference [assetId] holds, on a user's own gesture.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> removeAsset({
    required OcptProjectDatabase database,
    required String assetId,
  }) => guardOutcome("removeAsset", () async {
    if (database.refusesUserWrite("removeAsset")) {
      return;
    }

    await database.transaction(() async {
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await tombstoneAsset(database: database, assetId: assetId, stamps: stamps);
      await stamps.flush(database);
    });
  });

  /// Update the validity window of `assets` row [assetId] — a user typing, or clearing, the dates
  /// on a document such as a filming permit — to the fields passed as something other than
  /// [Value.absent]. Passing `Value(null)` clears a date already recorded: a production deciding it
  /// no longer wants to track one is as real a gesture as setting it.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> updateAssetValidity({
    required OcptProjectDatabase database,
    required String assetId,
    Value<DateTime?> validFrom = const Value.absent(),
    Value<DateTime?> validUntil = const Value.absent(),
  }) => guardOutcome("updateAssetValidity", () async {
    if (database.refusesUserWrite("updateAssetValidity")) {
      return;
    }

    final companion = OcptAssetsTableCompanion(validFrom: validFrom, validUntil: validUntil);

    await database.transaction(() async {
      final current = await (database.select(
        database.ocptAssetsTable,
      )..where((table) => table.id.equals(assetId) & table.isDeleted.not())).getSingleOrNull();

      if (current == null) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptAssetsTable,
        rowId: assetId,
        current: current,
        next: current.copyWithCompanion(companion),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Tombstone every `assets` row belonging to person [personId] **and blanks its path and its
  /// label**, the erasure half of `OcptPeopleService.deletePerson`.
  ///
  /// A tombstone alone would not do here. An asset's `path` is personal data in its own right — an
  /// absolute path routinely names the person (`…/cession-droits-Jean-Dupont.pdf`) and always says
  /// where a photograph of them sits on this machine — so erasing somebody has to stop the file
  /// from holding it, exactly as `person_skills.label` and `person_unavailabilities.reason` are
  /// blanked rather than merely tombstoned. The digests are kept, which say which copies to delete:
  /// the app's own files beside the project go (`OcptErasedFilesService`). **The user's original
  /// file is not touched**: it is not the app's, and removing a person from a production does not
  /// mean deleting a document off somebody's disk.
  ///
  /// **Unguarded, for the reason [insertAsset] is**: it runs inside `deletePerson`'s transaction.
  /// Its mirror on the version side is `OcptProjectVersionsPayloadOps.scrubErasedPeople`, and the
  /// two must be kept in step by hand. Stamps through [stamps], for the same reason [insertAsset]
  /// does.
  Future<void> erasePersonAssets({
    required OcptProjectDatabase database,
    required String personId,
    required OcptRowStampService? stamps,
  }) async {
    final rows = await (database.select(
      database.ocptAssetsTable,
    )..where((table) => table.personId.equals(personId))).get();

    for (final row in rows) {
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptAssetsTable,
        rowId: row.id,
        current: row,
        next: row.copyWith(isDeleted: true, path: '', label: ''),
        stamps: stamps,
      );
    }
  }
}
