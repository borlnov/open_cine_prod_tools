// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';

/// A sync manager whose files arrive, and whose requests answer, as the test says.
class PhotoFilesSyncManager extends Fake implements OcptSyncManager {
  /// What the next request answers, built in the zone that first reads it.
  late final Completer<OcptBlobStatus> request = Completer();

  /// The ids asked for.
  final asked = <String>[];

  /// The relay project id the project is paired with, or null when it is not.
  String? pairedProjectId;

  /// What announces the files arriving.
  // ignore: close_sinks, a test double that lives as long as its test
  final arrivals = StreamController<Set<OcptAssetKind>>.broadcast();

  /// Answer that no transfer runs.
  @override
  bool get isTransferringAssets => false;

  /// Answer as the test says.
  @override
  Stream<Set<OcptAssetKind>> get assetArrivals => arrivals.stream;

  /// Answer as the test says.
  @override
  Future<OcptBlobStatus> requestAssetImage(String assetId) {
    asked.add(assetId);

    return request.future;
  }

  /// Answer as the test says.
  @override
  Future<String?> loadPairedProjectId(OcptProjectDatabase database) async => pairedProjectId;
}

/// Build the reference of a photo the app owns, whose files are in [folder] when written there.
OcptAssetRef ownedPhoto(
  Directory folder, {
  String id = 'p1',
  OcptAssetKind kind = OcptAssetKind.personPhoto,
}) => OcptAssetRef(
  id: id,
  kind: kind,
  path: 'assets/$id/0123456789abcdef.jpg',
  localPath: '${folder.path}/$id.jpg',
  label: 'face.jpg',
  addedAt: DateTime(2026),
  personId: null,
  locationId: null,
  elementId: null,
  validFrom: null,
  validUntil: null,
);
