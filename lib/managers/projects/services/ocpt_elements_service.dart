// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/abs_ocpt_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_role_link_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_scene_link_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_file_content.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_store.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_referenced_file_access.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/ocpt_joined_projects.dart';
import 'package:open_cine_prod_tools/models/ocpt_role_element_link.dart';
import 'package:open_cine_prod_tools/models/ocpt_scene_element_link.dart';
import 'package:open_cine_prod_tools/models/ocpt_scene_prop_summary.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_element_code.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_first_row_per_key.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_fractional_key.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_status.dart';
import 'package:uuid/uuid.dart';

/// CRUD over the `elements` catalogue and the two kinds of link onto it: the `scene_elements` ones
/// (the *dépouillement*) between a scene and the elements it needs, and the `role_elements` ones
/// between a role and what it wears, carries and is made up with.
///
/// {@macro open_cine_prod_tools.tombstones}
///
/// **Order is `sortKey`, never `position`** — see `OcptShotListService`'s own doc comment. The
/// elements board groups the loaded list by [OcptElement.category] for display, but that grouping
/// is read-time UI work over a single flat `sortKey` order, exactly as the shot list table groups
/// its own flat order by sequence: there is one order to maintain, not one per category.
///
/// **`role_elements` is written from here rather than from `OcptRoleIndexService`** even though the
/// role sheet is where the user adds to it: the row is a link onto an element, it is loaded with
/// the element it names, and one service owning both halves is what keeps the role sheet's card
/// and the element sheet's reverse read-out from ever disagreeing. The role side of it is a read —
/// the card scans the loaded catalogue for the links naming its role — with the single exception of
/// [tombstoneRoleLinksOfRole], the cascade `OcptRoleIndexService.deleteRole` reaches for.
///
/// Neither link table carries a `sortKey`: a scene's elements, like a role's things, are a set the
/// user adds to and removes from rather than a list they reorder (see `OcptSceneElementsTable`'s
/// own doc comment).
class OcptElementsService extends AbsOcptService {
  /// The service minting and tombstoning the `assets` row an element's photo is. Held rather than
  /// reached for, exactly as `OcptPeopleService` and `OcptLocationsService` hold their own.
  final OcptAssetsService assetsService;

  /// {@macro open_cine_prod_tools.serviceDeviceIdGetter}
  final OcptDeviceIdGetter deviceId;

  /// The reader of the projects this device joined.
  final OcptJoinedProjectsGetter joinedProjects;

  /// What writes the files of an element's photo beside the project.
  final OcptOwnedImageStore store;

  /// Class constructor
  const OcptElementsService({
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

  /// Load every live element of [database], in `sortKey` order, each joined with the live
  /// `scene_elements` links pointing at it (themselves in the screenplay's own scene order), the
  /// live `role_elements` ones (in the cast's own `sortKey` order) and with the photo it
  /// references.
  ///
  /// A link's `sceneId` names a **live scene only**: a row whose scene was tombstoned by the last
  /// reconciliation is skipped rather than shown as a scene that no longer exists, and comes back
  /// on its own if the scene does — `OcptSceneIndexService` reuses a scene's id for as long as it
  /// can match it. That is `OcptLocationsService.loadLocations`' own rule for a set's scenes, and
  /// the two must not disagree about what a link onto a vanished scene means.
  @useResult
  Future<OcptDatabaseResult<List<OcptElement>>> loadElements({
    required OcptProjectDatabase database,
    required String projectFilePath,
  }) => guardResult("loadElements", () async {
    final rows = await _liveElementRows(database);
    final elementIds = rows.map((row) => row.id).toList(growable: false);

    final linksByElementId = await _liveSceneLinksByElementId(
      database: database,
      elementIds: elementIds,
    );

    final roleLinksByElementId = await _liveRoleLinksByElementId(
      database: database,
      elementIds: elementIds,
    );

    final assetRows = elementIds.isEmpty
        ? const <OcptAssetRow>[]
        : await (database.select(
            database.ocptAssetsTable,
          )..where((table) => table.elementId.isIn(elementIds) & table.isDeleted.not())).get();

    final access = await OcptReferencedFileAccess.load(
      database: database,
      projectFilePath: projectFilePath,
      deviceId: await deviceId(),
      joinedProjects: joinedProjects,
    );

    final assetsById = {
      for (final row in assetRows)
        row.id: OcptAssetRef.fromRow(row, localPath: access.localPathOf(row)),
    };

    return [
      for (final row in rows)
        OcptElement.fromRow(
          row: row,
          sceneLinks: linksByElementId[row.id] ?? const [],
          roleLinks: roleLinksByElementId[row.id] ?? const [],
          photo: assetsById[row.photoAssetId],
        ),
    ];
  });

  /// Create a new element named [name], of [category] and [sourceKind], in [database], appended at
  /// the end of the catalogue, and return its freshly generated id.
  ///
  /// The element's code is generated here rather than left empty (`ocptElementCodeOf`, numbered
  /// within [category] from the codes the catalogue already carries): every element gets one
  /// without anybody typing it, and a caller that creates an element as a side effect of something
  /// else — the breakdown adding an item from a scene — cannot forget to. It is a default, not a
  /// decision: the sheet's own field overwrites it.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<String>> createElement({
    required OcptProjectDatabase database,
    required String name,
    required OcptElementCategory category,
    required OcptElementSourceKind sourceKind,
  }) => guardResult("createElement", () async {
    if (database.refusesUserWrite("createElement")) {
      return null;
    }

    final existing = await _liveElementRows(database);
    final id = const Uuid().v4();

    await database.transaction(() async {
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptElementsTable,
        rowId: id,
        current: null,
        next: OcptElementRow(
          id: id,
          sortKey: ocptFractionalKeyBetween(
            before: existing.isEmpty ? null : existing.last.sortKey,
          ),
          isDeleted: false,
          category: category,
          subCategory: '',
          name: name,
          code: ocptElementCodeOf(
            category: category,
            existingCodes: existing.map((row) => row.code),
          ),
          quantity: '',
          sourceKind: sourceKind,
          ownerNotes: '',
          storageNotes: '',
          status: OcptElementStatus.toFind,
          isSecured: false,
          isReadyForShoot: false,
          isReturned: false,
          purposeNotes: '',
          notes: '',
        ),
        stamps: stamps,
      );
      await stamps.flush(database);
    });

    return id;
  });

  /// Update the fields of element [elementId] in [database] that are passed as something other
  /// than [Value.absent]. Never touches `sortKey` or `isDeleted`: those only change through
  /// [reorderElement] and [deleteElement].
  ///
  /// `code` is not among the arguments: it is the app's own, minted by [createElement] and
  /// rewritten **here and nowhere else**, whenever [category] genuinely changes (see
  /// [_codeAfterCategoryChangeOf]). A code says which department an item comes from, and nobody can
  /// type one, so an element that moves from props to vehicles and keeps `PRP-4` would be lying
  /// about itself with no way for the user to correct it. Owning that rule here rather than in a
  /// bloc is what makes it true of every mode: the breakdown's own category chips get it without
  /// knowing it exists.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> updateElement({
    required OcptProjectDatabase database,
    required String elementId,
    Value<OcptElementCategory> category = const Value.absent(),
    Value<String> subCategory = const Value.absent(),
    Value<String> name = const Value.absent(),
    Value<String> quantity = const Value.absent(),
    Value<OcptElementSourceKind> sourceKind = const Value.absent(),
    Value<OcptElementStatus> status = const Value.absent(),
    Value<String?> ownerPersonId = const Value.absent(),
    Value<String> ownerNotes = const Value.absent(),
    Value<String?> broughtByPersonId = const Value.absent(),
    Value<String> storageNotes = const Value.absent(),
    Value<bool> isSecured = const Value.absent(),
    Value<bool> isReadyForShoot = const Value.absent(),
    Value<bool> isReturned = const Value.absent(),
    Value<DateTime?> returnDate = const Value.absent(),
    Value<int?> returnMinute = const Value.absent(),
    Value<int?> cost = const Value.absent(),
    Value<String> purposeNotes = const Value.absent(),
    Value<String> notes = const Value.absent(),
    Value<String?> photoAssetId = const Value.absent(),
  }) => guardOutcome("updateElement", () async {
    if (database.refusesUserWrite("updateElement")) {
      return;
    }

    final code = await _codeAfterCategoryChangeOf(
      database: database,
      elementId: elementId,
      category: category,
    );

    final companion = OcptElementsTableCompanion(
      category: category,
      subCategory: subCategory,
      name: name,
      code: code,
      quantity: quantity,
      sourceKind: sourceKind,
      status: status,
      ownerPersonId: ownerPersonId,
      ownerNotes: ownerNotes,
      broughtByPersonId: broughtByPersonId,
      storageNotes: storageNotes,
      isSecured: isSecured,
      isReadyForShoot: isReadyForShoot,
      isReturned: isReturned,
      returnDate: returnDate,
      returnMinute: returnMinute,
      cost: cost,
      purposeNotes: purposeNotes,
      notes: notes,
      photoAssetId: photoAssetId,
    );

    await database.transaction(() async {
      final current = await (database.select(
        database.ocptElementsTable,
      )..where((table) => table.id.equals(elementId) & table.isDeleted.not())).getSingleOrNull();

      if (current == null) {
        return;
      }

      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());
      await OcptRowStampService.writeAndStamp(
        database: database,
        table: database.ocptElementsTable,
        rowId: elementId,
        current: current,
        next: current.copyWithCompanion(companion),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Tombstone element [elementId] in [database] and both kinds of link onto it — the
  /// `scene_elements` ones and the `role_elements` ones — along with it.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> deleteElement({
    required OcptProjectDatabase database,
    required String elementId,
  }) => guardOutcome("deleteElement", () async {
    if (database.refusesUserWrite("deleteElement")) {
      return;
    }

    await database.transaction(() async {
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());

      final sceneElementRows = await (database.select(
        database.ocptSceneElementsTable,
      )..where((table) => table.elementId.equals(elementId) & table.isDeleted.not())).get();
      for (final row in sceneElementRows) {
        await OcptRowStampService.writeAndStamp(
          database: database,
          table: database.ocptSceneElementsTable,
          rowId: row.id,
          current: row,
          next: row.copyWith(isDeleted: true),
          stamps: stamps,
        );
      }

      final roleElementRows = await (database.select(
        database.ocptRoleElementsTable,
      )..where((table) => table.elementId.equals(elementId) & table.isDeleted.not())).get();
      for (final row in roleElementRows) {
        await OcptRowStampService.writeAndStamp(
          database: database,
          table: database.ocptRoleElementsTable,
          rowId: row.id,
          current: row,
          next: row.copyWith(isDeleted: true),
          stamps: stamps,
        );
      }

      // The photo goes with the element: nothing can reach that row any more, which is what makes
      // it an orphan rather than history. Its `photoAssetId` is left pointing at the tombstone,
      // exactly as every other tombstoned link keeps its ids.
      await _tombstoneElementPhoto(database: database, elementId: elementId, stamps: stamps);

      final current = await (database.select(
        database.ocptElementsTable,
      )..where((table) => table.id.equals(elementId))).getSingleOrNull();
      if (current != null) {
        await OcptRowStampService.writeAndStamp(
          database: database,
          table: database.ocptElementsTable,
          rowId: elementId,
          current: current,
          next: current.copyWith(isDeleted: true),
          stamps: stamps,
        );
      }

      await stamps.flush(database);
    });
  });

  /// Copy [image] into the project whose file is [projectFilePath] as element [elementId]'s
  /// photo, labelled [label], replacing whichever file it had, and return the freshly generated id
  /// of the `assets` row, or null when nothing was written, which is the case of an element that is
  /// gone.
  ///
  /// The replaced photo's row is tombstoned in the same transaction, for the reason
  /// `OcptPeopleService.setPersonPhoto` gives: an element has one photo, so a row nothing points at
  /// any more is an orphan rather than history. The files are written first, so a failure never
  /// leaves a row without its file (see
  /// `docs/adr/0045-storyboard-images-and-underlays-are-owned.md`).
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseResult<String>> setElementPhoto({
    required OcptProjectDatabase database,
    required String elementId,
    required String projectFilePath,
    required OcptEncodedImage image,
    String label = "",
  }) => guardResult("setElementPhoto", () async {
    if (database.refusesUserWrite("setElementPhoto") ||
        await _liveElementRowOrNull(database: database, elementId: elementId) == null) {
      return null;
    }

    final assetId = const Uuid().v4();
    final content = OcptOwnedPictureContent(image);
    return store.keepIfNamed(
      projectFilePath: projectFilePath,
      relativePath: content.relativePathOf(assetId),
      write: () => content.write(
        store: store,
        projectFilePath: projectFilePath,
        relativePath: content.relativePathOf(assetId),
      ),
      name: () async {
        String? writtenId;
        await database.transaction(() async {
          final current = await _liveElementRowOrNull(database: database, elementId: elementId);
          if (current == null) {
            return;
          }

          final stamps = await OcptRowStampService.seed(
            database: database,
            deviceId: await deviceId(),
          );

          await _tombstoneElementPhoto(database: database, elementId: elementId, stamps: stamps);

          writtenId = await assetsService.insertOwnedAsset(
            database: database,
            assetId: assetId,
            kind: OcptAssetKind.elementPhoto,
            content: content,
            label: label,
            elementId: elementId,
            stamps: stamps,
          );

          await OcptRowStampService.writeAndStamp(
            database: database,
            table: database.ocptElementsTable,
            rowId: elementId,
            current: current,
            next: current.copyWith(photoAssetId: Value(writtenId)),
            stamps: stamps,
          );

          await stamps.flush(database);
        });

        return writtenId;
      },
    );
  });

  /// Drop element [elementId]'s reference to its photo: the `assets` row is tombstoned and
  /// `photoAssetId` goes back to null. The file itself is never touched.
  ///
  /// {@macro open_cine_prod_tools.tombstones}
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> clearElementPhoto({
    required OcptProjectDatabase database,
    required String elementId,
  }) => guardOutcome("clearElementPhoto", () async {
    if (database.refusesUserWrite("clearElementPhoto")) {
      return;
    }

    await database.transaction(() async {
      final stamps = await OcptRowStampService.seed(database: database, deviceId: await deviceId());

      await _tombstoneElementPhoto(database: database, elementId: elementId, stamps: stamps);

      final current = await (database.select(
        database.ocptElementsTable,
      )..where((table) => table.id.equals(elementId))).getSingleOrNull();
      if (current != null) {
        await OcptRowStampService.writeAndStamp(
          database: database,
          table: database.ocptElementsTable,
          rowId: elementId,
          current: current,
          next: current.copyWith(photoAssetId: const Value(null)),
          stamps: stamps,
        );
      }

      await stamps.flush(database);
    });
  });

  /// Move element [elementId] to [newPosition] (0-based) within the catalogue's flat `sortKey`
  /// order, by giving it a `sortKey` sitting between the two elements it lands between. Writes
  /// **exactly one row**.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  @useResult
  Future<OcptDatabaseOutcome> reorderElement({
    required OcptProjectDatabase database,
    required String elementId,
    required int newPosition,
  }) => guardOutcome("reorderElement", () async {
    if (database.refusesUserWrite("reorderElement")) {
      return;
    }

    await database.transaction(() async {
      final rows = await _liveElementRows(database);
      final current = rows.where((row) => row.id == elementId).firstOrNull;
      if (current == null) {
        return;
      }

      final others = rows.where((row) => row.id != elementId).toList(growable: false);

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
        table: database.ocptElementsTable,
        rowId: elementId,
        current: current,
        next: current.copyWith(sortKey: sortKey),
        stamps: stamps,
      );
      await stamps.flush(database);
    });
  });

  /// Forward to [OcptElementsSceneLinkOps.addSceneElement].
  @useResult
  Future<OcptDatabaseResult<String>> addSceneElement({
    required OcptProjectDatabase database,
    required String sceneId,
    required String elementId,
    String quantity = "",
    String notes = "",
  }) => guardResult(
    "addSceneElement",
    () => OcptElementsSceneLinkOps.addSceneElement(
      database: database,
      sceneId: sceneId,
      elementId: elementId,
      quantity: quantity,
      notes: notes,
      deviceId: deviceId,
    ),
  );

  /// Forward to [OcptElementsSceneLinkOps.updateSceneElement].
  @useResult
  Future<OcptDatabaseOutcome> updateSceneElement({
    required OcptProjectDatabase database,
    required String id,
    Value<String> quantity = const Value.absent(),
    Value<String> notes = const Value.absent(),
  }) => guardOutcome(
    "updateSceneElement",
    () => OcptElementsSceneLinkOps.updateSceneElement(
      database: database,
      id: id,
      quantity: quantity,
      notes: notes,
      deviceId: deviceId,
    ),
  );

  /// Forward to [OcptElementsSceneLinkOps.removeSceneElement].
  @useResult
  Future<OcptDatabaseOutcome> removeSceneElement({
    required OcptProjectDatabase database,
    required String id,
  }) => guardOutcome(
    "removeSceneElement",
    () =>
        OcptElementsSceneLinkOps.removeSceneElement(database: database, id: id, deviceId: deviceId),
  );

  /// Forward to [OcptElementsRoleLinkOps.addRoleElement].
  @useResult
  Future<OcptDatabaseResult<String>> addRoleElement({
    required OcptProjectDatabase database,
    required String roleId,
    required String elementId,
    String notes = "",
  }) => guardResult(
    "addRoleElement",
    () => OcptElementsRoleLinkOps.addRoleElement(
      database: database,
      roleId: roleId,
      elementId: elementId,
      notes: notes,
      deviceId: deviceId,
    ),
  );

  /// Forward to [OcptElementsRoleLinkOps.updateRoleElement].
  @useResult
  Future<OcptDatabaseOutcome> updateRoleElement({
    required OcptProjectDatabase database,
    required String id,
    required String notes,
  }) => guardOutcome(
    "updateRoleElement",
    () => OcptElementsRoleLinkOps.updateRoleElement(
      database: database,
      id: id,
      notes: notes,
      deviceId: deviceId,
    ),
  );

  /// Forward to [OcptElementsRoleLinkOps.removeRoleElement].
  @useResult
  Future<OcptDatabaseOutcome> removeRoleElement({
    required OcptProjectDatabase database,
    required String id,
  }) => guardOutcome(
    "removeRoleElement",
    () => OcptElementsRoleLinkOps.removeRoleElement(database: database, id: id, deviceId: deviceId),
  );

  /// Forward to [OcptElementsRoleLinkOps.tombstoneRoleLinksOfRole].
  Future<void> tombstoneRoleLinksOfRole({
    required OcptProjectDatabase database,
    required String roleId,
    required OcptRowStampService? stamps,
  }) => OcptElementsRoleLinkOps.tombstoneRoleLinksOfRole(
    database: database,
    roleId: roleId,
    stamps: stamps,
  );

  /// Forward to [OcptElementsSceneLinkOps.tombstoneSceneElementsOfScenes].
  Future<void> tombstoneSceneElementsOfScenes({
    required OcptProjectDatabase database,
    required List<String> sceneIds,
    required OcptRowStampService? stamps,
  }) => OcptElementsSceneLinkOps.tombstoneSceneElementsOfScenes(
    database: database,
    sceneIds: sceneIds,
    stamps: stamps,
  );

  /// Forward to [OcptElementsSceneLinkOps.sceneElementsOfScene].
  @useResult
  Future<OcptDatabaseResult<List<OcptSceneElementRow>>> sceneElementsOfScene({
    required OcptProjectDatabase database,
    required String sceneId,
  }) => guardResult(
    "sceneElementsOfScene",
    () => OcptElementsSceneLinkOps.sceneElementsOfScene(database: database, sceneId: sceneId),
  );

  /// Forward to [OcptElementsSceneLinkOps.propsOfScene].
  @useResult
  Future<OcptDatabaseResult<List<OcptScenePropSummary>>> propsOfScene({
    required OcptProjectDatabase database,
    required String sceneId,
  }) => guardResult(
    "propsOfScene",
    () => OcptElementsSceneLinkOps.propsOfScene(database: database, sceneId: sceneId),
  );

  /// Get the code element [elementId] is given as [category] is written onto it: a freshly
  /// generated
  /// one (`ocptElementCodeOf`, numbered within the category it is joining), or [Value.absent] when
  /// there is nothing to rewrite.
  ///
  /// Nothing is rewritten when [category] is absent (the caller is changing something else
  /// entirely), when the element has disappeared underneath (a stale write), or when the category
  /// written is the one the element already had — the last of the three being the one that matters:
  /// [ocptElementCodeOf] answers "the first free number", so regenerating `PRP-2` inside props
  /// would hand it `PRP-4` for no reason at all.
  Future<Value<String>> _codeAfterCategoryChangeOf({
    required OcptProjectDatabase database,
    required String elementId,
    required Value<OcptElementCategory> category,
  }) async {
    if (!category.present) {
      return const Value.absent();
    }

    final rows = await _liveElementRows(database);
    final current = rows.where((row) => row.id == elementId).firstOrNull;
    if (current == null || current.category == category.value) {
      return const Value.absent();
    }

    return Value(
      ocptElementCodeOf(
        category: category.value,
        // The element's own code is left out: it is about to stop belonging to the category it is
        // numbered in, so it must not reserve a number there — and it can never collide with the
        // numbers of the category it is joining.
        existingCodes: [
          for (final row in rows)
            if (row.id != elementId) row.code,
        ],
      ),
    );
  }

  /// Get the row of element [elementId], or null when there is none or it is deleted.
  Future<OcptElementRow?> _liveElementRowOrNull({
    required OcptProjectDatabase database,
    required String elementId,
  }) => (database.select(
    database.ocptElementsTable,
  )..where((table) => table.id.equals(elementId) & table.isDeleted.not())).getSingleOrNull();

  /// Tombstone whichever `assets` row element [elementId] currently names as its photo, if any.
  /// Leaves `photoAssetId` alone: both callers write it themselves. Stamps through [stamps] — the
  /// caller's own instance.
  Future<void> _tombstoneElementPhoto({
    required OcptProjectDatabase database,
    required String elementId,
    required OcptRowStampService? stamps,
  }) async {
    final row = await (database.select(
      database.ocptElementsTable,
    )..where((table) => table.id.equals(elementId))).getSingleOrNull();

    final photoAssetId = row?.photoAssetId;
    if (photoAssetId == null) {
      return;
    }

    await assetsService.tombstoneAsset(database: database, assetId: photoAssetId, stamps: stamps);
  }

  /// Get the live `scene_elements` links of every element of [elementIds], keyed by element id and
  /// ordered by the screenplay's own scene order.
  ///
  /// Ordered by the scene rather than by anything the link carries: `scene_elements` has no
  /// `sortKey` (see its own doc comment), and the only order a reader expects of "the scenes this
  /// prop appears in" is the one they are read in. See [loadElements] for why a link onto a
  /// tombstoned scene is left out rather than reported.
  Future<Map<String, List<OcptSceneElementLink>>> _liveSceneLinksByElementId({
    required OcptProjectDatabase database,
    required List<String> elementIds,
  }) async {
    if (elementIds.isEmpty) {
      return const {};
    }

    final linkRows = await (database.select(
      database.ocptSceneElementsTable,
    )..where((table) => table.elementId.isIn(elementIds) & table.isDeleted.not())).get();
    if (linkRows.isEmpty) {
      return const {};
    }

    final sceneRows =
        await (database.select(database.ocptScenesTable)..where(
              (table) =>
                  table.id.isIn(linkRows.map((row) => row.sceneId).toList(growable: false)) &
                  table.isDeleted.not(),
            ))
            .get();

    final positionBySceneId = {for (final row in sceneRows) row.id: row.position};

    final linksByElementId = <String, List<OcptSceneElementLink>>{};
    for (final link in ocptFirstRowPerKey(
      linkRows,
      key: (row) => '${row.elementId}/${row.sceneId}',
      id: (row) => row.id,
    )) {
      if (positionBySceneId.containsKey(link.sceneId)) {
        linksByElementId
            .putIfAbsent(link.elementId, () => [])
            .add(OcptSceneElementLink.fromRow(link));
      }
    }

    for (final links in linksByElementId.values) {
      links.sort((a, b) => positionBySceneId[a.sceneId]!.compareTo(positionBySceneId[b.sceneId]!));
    }

    return linksByElementId;
  }

  /// Get the live `role_elements` links of every element of [elementIds], keyed by element id and
  /// ordered by the cast's own `sortKey` order.
  ///
  /// Ordered by the role rather than by anything the link carries, for the reason
  /// [_liveSceneLinksByElementId] is ordered by the scene: `role_elements` has no `sortKey`, and
  /// the only order a reader expects of "the roles wearing this coat" is the one the cast list
  /// reads in. A link onto a **tombstoned role** is left out rather than reported, exactly as a
  /// link onto a vanished scene is: a deleted role is gone from every list the mode shows, and a
  /// chip naming it would be the only place it survived.
  Future<Map<String, List<OcptRoleElementLink>>> _liveRoleLinksByElementId({
    required OcptProjectDatabase database,
    required List<String> elementIds,
  }) async {
    if (elementIds.isEmpty) {
      return const {};
    }

    final linkRows = await (database.select(
      database.ocptRoleElementsTable,
    )..where((table) => table.elementId.isIn(elementIds) & table.isDeleted.not())).get();
    if (linkRows.isEmpty) {
      return const {};
    }

    final roleRows =
        await (database.select(database.ocptRolesTable)..where(
              (table) =>
                  table.id.isIn(linkRows.map((row) => row.roleId).toList(growable: false)) &
                  table.isDeleted.not(),
            ))
            .get();

    final sortKeyByRoleId = {for (final row in roleRows) row.id: row.sortKey};

    final linksByElementId = <String, List<OcptRoleElementLink>>{};
    for (final link in ocptFirstRowPerKey(
      linkRows,
      key: (row) => '${row.elementId}/${row.roleId}',
      id: (row) => row.id,
    )) {
      if (sortKeyByRoleId.containsKey(link.roleId)) {
        linksByElementId
            .putIfAbsent(link.elementId, () => [])
            .add(OcptRoleElementLink.fromRow(link));
      }
    }

    for (final links in linksByElementId.values) {
      links.sort((a, b) => sortKeyByRoleId[a.roleId]!.compareTo(sortKeyByRoleId[b.roleId]!));
    }

    return linksByElementId;
  }

  /// Get every live element row of [database], ordered by `sortKey`.
  Future<List<OcptElementRow>> _liveElementRows(OcptProjectDatabase database) =>
      (database.select(database.ocptElementsTable)
            ..where((table) => table.isDeleted.not())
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
