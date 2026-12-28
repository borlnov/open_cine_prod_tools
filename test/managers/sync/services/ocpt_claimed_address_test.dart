// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_test_utility/act_test_utility.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_merge_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_codec.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_changeset.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_stamp.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_resolve_outcome.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// The device of the replica under test.
const _ownDevice = 'device-a';

/// A file of this computer that no member may make a row name.
const _address = '/home/ana/passport.pdf';

/// Run the tests of an address another replica brings under this device's name, or through a
/// conflict.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late OcptSyncReplica replica;
  late OcptProjectDatabase database;

  setUp(() async {
    replica = await OcptSyncReplica.first(_ownDevice);
    database = replica.database;
  });

  tearDown(() => replica.close());

  Future<void> addAsset({String path = '', String? stampedBy, bool isDeleted = false}) async {
    await database
        .into(database.ocptAssetsTable)
        .insert(
          OcptAssetsTableCompanion.insert(
            id: 'asset-1',
            kind: OcptAssetKind.document,
            path: path,
            addedAt: DateTime.utc(2026),
            isDeleted: Value(isDeleted),
          ),
        );
    if (stampedBy != null) {
      await database
          .into(database.ocptRowFieldVersionsTable)
          .insert(
            OcptRowFieldVersionsTableCompanion.insert(
              targetTableName: 'assets',
              rowId: 'asset-1',
              columnName: 'path',
              version: 1,
              deviceId: stampedBy,
            ),
          );
    }
  }

  Future<String> applyPath(String value, {required String author}) async {
    final merged =
        await OcptMergeService(
          logger: const SilentLogger(),
          deviceId: () async => _ownDevice,
        ).applyChangeset(
          fileDatabase: database,
          changeset: OcptChangeset(
            fieldStamps: [
              OcptFieldStamp(
                tableName: 'assets',
                rowId: 'asset-1',
                columnName: 'path',
                value: value,
                version: 100,
                deviceId: author,
              ),
            ],
          ),
        );
    expect(merged.status.isSuccess, isTrue);

    return (await database.select(database.ocptAssetsTable).getSingle()).path;
  }

  test('an address claiming to be written here is applied as no path', () async {
    await addAsset();

    expect(await applyPath(_address, author: _ownDevice), '');
  });

  test('a server address claiming to be written here is applied as no path', () async {
    await addAsset();

    expect(await applyPath(r'\\server\share\x.jpg', author: _ownDevice), '');
  });

  test("another device's address is applied as it is", () async {
    await addAsset();

    expect(await applyPath(_address, author: 'device-b'), _address);
  });

  test('a row this device holds with that address keeps it when its stamp comes back', () async {
    await addAsset(path: _address, stampedBy: _ownDevice);

    expect(await applyPath(_address, author: _ownDevice), _address);
  });

  test("another device's address is not taken over by claiming it", () async {
    await addAsset(path: _address, stampedBy: 'device-b');

    expect(await applyPath(_address, author: _ownDevice), '');
  });

  Future<OcptConflictResolveOutcome> resolve(
    OcptSyncConflictsTableCompanion conflict,
    OcptConflictChoice choice,
  ) async {
    await database.into(database.ocptSyncConflictsTable).insert(conflict);

    return replica.decide('conflict-1', choice);
  }

  Future<String> heldPath() async =>
      (await database.select(database.ocptAssetsTable).getSingle()).path;

  test('taking the other version never writes an address', () async {
    await addAsset(path: 'assets/asset-1/aa.pdf');

    final outcome = await resolve(
      OcptSyncConflictsTableCompanion.insert(
        id: 'conflict-1',
        kind: OcptSyncConflictKind.fieldOverwritten,
        targetTableName: 'assets',
        rowId: 'asset-1',
        columnName: const Value('path'),
        loserText: Value(ocptEncodeFieldValue(_address)),
        detectedAt: DateTime.utc(2026),
      ),
      OcptConflictChoice.takeOther,
    );

    expect(outcome, OcptConflictResolveOutcome.nothingToResolve);
    expect(await heldPath(), 'assets/asset-1/aa.pdf');
  });

  test('restoring a deleted row brings back everything but an address', () async {
    await addAsset(path: 'assets/asset-1/aa.pdf', isDeleted: true);

    final outcome = await resolve(
      OcptSyncConflictsTableCompanion.insert(
        id: 'conflict-1',
        kind: OcptSyncConflictKind.editVersusDelete,
        targetTableName: 'assets',
        rowId: 'asset-1',
        loserText: Value(ocptEncodeFieldValues({'path': _address, 'label': 'Release'})),
        detectedAt: DateTime.utc(2026),
      ),
      OcptConflictChoice.restore,
    );

    final row = await database.select(database.ocptAssetsTable).getSingle();
    expect(outcome, OcptConflictResolveOutcome.resolved);
    expect(row.path, 'assets/asset-1/aa.pdf');
    expect(row.label, 'Release');
  });
}
