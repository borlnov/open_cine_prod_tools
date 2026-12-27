// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';

/// Answer with a device id of the tests' own.
Future<String> _deviceId() async => "device-1";

/// Mint the assets rows of the pictures referenced below.
const _assets = OcptAssetsService(logger: SilentLogger(), deviceId: _deviceId);

/// Give panel [panelId] the picture referenced at the absolute [path], as a project written before
/// the app kept its own copy of an image holds it. No file is read or written.
Future<void> testReferencePanelImage({
  required OcptProjectDatabase database,
  required String panelId,
  required String path,
}) async {
  final assetId = await _assets.insertAsset(
    database: database,
    kind: OcptAssetKind.storyboardPanelImage,
    path: path,
    stamps: null,
  );
  await (database.update(database.ocptStoryboardPanelsTable)
        ..where((table) => table.id.equals(panelId)))
      .write(OcptStoryboardPanelsTableCompanion(imageAssetId: Value(assetId)));
}

/// Give set [setId] the underlay referenced at the absolute [path], framed at 6 by 4 metres at the
/// origin, as [testReferencePanelImage] does for a panel.
Future<void> testReferenceSetUnderlay({
  required OcptProjectDatabase database,
  required String setId,
  required String path,
}) async {
  final assetId = await _assets.insertAsset(
    database: database,
    kind: OcptAssetKind.floorPlanUnderlay,
    path: path,
    stamps: null,
  );
  await database
      .into(database.ocptFloorPlanSetsTable)
      .insertOnConflictUpdate(
        OcptFloorPlanSetsTableCompanion(
          id: Value(setId),
          underlayAssetId: Value(assetId),
          underlayXM: const Value(0),
          underlayYM: const Value(0),
          underlayWidthM: const Value(6),
          underlayHeightM: const Value(4),
          underlayRotationDeg: const Value(0),
          isDeleted: const Value(false),
        ),
      );
}
