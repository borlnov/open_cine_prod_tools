// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:collection/collection.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/models/ocpt_location.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_edit_bases.dart';

/// Get the bases of the columns [columns] of location [locationId] as [locations] show them, or
/// none when it holds no such location: what a pick or a document is chosen over, and what a peer
/// may have written over since.
OcptEditBases ocptLocationBases(
  List<OcptLocation> locations,
  String locationId,
  Map<String, Object? Function(OcptLocation location)> columns,
) {
  final location = locations.firstWhereOrNull((location) => location.id == locationId);

  return {
    if (location != null)
      ('locations', locationId): {
        for (final entry in columns.entries) entry.key: entry.value(location),
      },
  };
}

/// Get the bases of the columns [columns] of the document [assetId] as the photos and the permits
/// of [locations] show it, or none when none holds it.
OcptEditBases ocptLocationAssetBases(
  List<OcptLocation> locations,
  String assetId,
  Map<String, Object? Function(OcptAssetRef asset)> columns,
) {
  final asset = locations
      .expand((location) => [...location.photos, ?location.permitDocument])
      .firstWhereOrNull((asset) => asset.id == assetId);

  return {
    if (asset != null)
      ('assets', assetId): {for (final entry in columns.entries) entry.key: entry.value(asset)},
  };
}
