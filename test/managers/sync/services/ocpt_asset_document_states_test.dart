// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_ops.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_asset_transfer_reader.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_transfer_failure.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_file_state.dart';

import 'ocpt_asset_transfer_test_doubles.dart';

/// The digest of the document of these tests.
final _digest = blobIdOf([1, 2, 3]);

/// The path of the document of these tests.
const _path = 'assets/d1/0123456789abcdef.pdf';

/// Run the tests of the state each document and receipt is shown in.
void main() {
  late TestDevice device;
  const reader = OcptAssetTransferReader(logger: SilentLogger());

  setUp(() async => device = await TestDevice.create());
  tearDown(() => device.close());

  Future<void> addDocument({
    bool withFile = false,
    OcptAssetKind kind = OcptAssetKind.document,
  }) async {
    await device.database
        .into(device.database.ocptAssetsTable)
        .insert(
          OcptAssetsTableCompanion.insert(
            id: 'd1',
            kind: kind,
            path: _path,
            addedAt: DateTime(2026),
            contentDigest: Value(_digest),
          ),
        );
    if (withFile) {
      await device.writeFile(_path, [1, 2, 3]);
    }
  }

  Future<OcptDocumentFileState?> stateOf({
    bool isShared = true,
    bool isRelaySupported = true,
    Set<String> downloading = const {},
  }) async => (await reader.describeDocuments(
    database: device.database,
    projectFilePath: device.projectFilePath,
    isShared: isShared,
    isRelaySupported: isRelaySupported,
    downloading: downloading,
  ))['d1'];

  Future<void> fail(OcptAssetTransferFailure failure) =>
      OcptAssetTransferOps.recordFailure(device.database, _digest, failure, DateTime(2026));

  for (final kind in [OcptAssetKind.document, OcptAssetKind.receipt]) {
    test('a ${kind.name} on the device is on the device, shared or not', () async {
      await addDocument(withFile: true, kind: kind);

      expect(await stateOf(), OcptDocumentFileState.onDevice);
      expect(await stateOf(isShared: false), OcptDocumentFileState.onDevice);
    });

    test('a ${kind.name} elsewhere may be downloaded', () async {
      await addDocument(kind: kind);

      expect(await stateOf(), OcptDocumentFileState.elsewhere);
      expect(await stateOf(downloading: {_digest}), OcptDocumentFileState.downloading);
    });
  }

  test('a file missing from a project nobody shares is missing', () async {
    await addDocument();

    expect(await stateOf(isShared: false), OcptDocumentFileState.missing);
  });

  test('a relay that carries no files is told', () async {
    await addDocument();

    expect(await stateOf(isRelaySupported: false), OcptDocumentFileState.relayWithoutFiles);
  });

  test('what the last try met is told', () async {
    await addDocument();

    await fail(OcptAssetTransferFailure.unknownBlob);
    expect(await stateOf(), OcptDocumentFileState.notOnRelay);

    for (final failure in [
      OcptAssetTransferFailure.unreachable,
      OcptAssetTransferFailure.rejected,
      OcptAssetTransferFailure.digestMismatch,
    ]) {
      await fail(failure);
      expect(await stateOf(), OcptDocumentFileState.unreachable, reason: failure.name);
    }
  });

  test('a file the relay refused as too large is told where it was added', () async {
    await addDocument(withFile: true);
    await fail(OcptAssetTransferFailure.payloadTooLarge);

    expect(await stateOf(), OcptDocumentFileState.tooLargeForRelay);
    expect(await stateOf(isShared: false), OcptDocumentFileState.onDevice);

    await OcptAssetTransferOps.recordOnRelay(device.database, _digest, DateTime(2026));
    expect(await stateOf(), OcptDocumentFileState.onDevice);
  });

  test('says nothing of pictures', () async {
    await device.addPhoto(TestPhoto('a1', 'cuff'));

    expect(await stateOf(), isNull);
  });
}
