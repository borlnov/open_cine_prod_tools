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

/// The member whose changesets carry the keys under test.
const _otherDevice = 'device-m';

/// A file of this computer that no member may make a row name.
const _address = '/home/ana/passport.pdf';

/// Get the stamps [device] writes for [values] (by Dart column name) of the row [rowId].
List<OcptFieldStamp> _stamps(
  String rowId,
  Map<String, Object?> values, {
  String table = 'assets',
  String device = _otherDevice,
}) => [
  for (final MapEntry(key: column, :value) in values.entries)
    OcptFieldStamp(
      tableName: table,
      rowId: rowId,
      columnName: column,
      value: value,
      version: 100,
      deviceId: device,
    ),
];

/// Get every column of an asset whose `id` is [id].
Map<String, Object?> _wholeAsset(String id) => {
  'id': id,
  'kind': OcptAssetKind.document.name,
  'path': _address,
  'label': 'Forged',
  'sortKey': 'a',
  'addedAt': '2026-01-01T00:00:00.000Z',
  'isDeleted': 0,
};

/// Run the tests of a row group, or a conflict, whose key values name another row than its own.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late OcptSyncReplica replica;
  late OcptProjectDatabase database;

  setUp(() async {
    replica = await OcptSyncReplica.first(_ownDevice);
    database = replica.database;
  });

  tearDown(() => replica.close());

  Future<void> apply(List<OcptFieldStamp> fieldStamps) async {
    final merged =
        await OcptMergeService(
          logger: const SilentLogger(),
          deviceId: () async => _ownDevice,
        ).applyChangeset(
          fileDatabase: database,
          changeset: OcptChangeset(fieldStamps: fieldStamps),
        );

    expect(merged.status.isSuccess, isTrue);
  }

  Future<void> addAsset(String id, {bool isDeleted = false}) async {
    await database
        .into(database.ocptAssetsTable)
        .insert(
          OcptAssetsTableCompanion.insert(
            id: id,
            kind: OcptAssetKind.document,
            path: 'assets/$id/aa.pdf',
            label: const Value('Release'),
            addedAt: DateTime.utc(2026),
            isDeleted: Value(isDeleted),
          ),
        );
    await database
        .into(database.ocptRowFieldVersionsTable)
        .insert(
          OcptRowFieldVersionsTableCompanion.insert(
            targetTableName: 'assets',
            rowId: id,
            columnName: 'path',
            version: 1,
            deviceId: _ownDevice,
          ),
        );
  }

  Future<List<OcptAssetRow>> assets() => database.select(database.ocptAssetsTable).get();

  Future<List<String>> stampedRows(String table) async => [
    for (final stamp in await database.select(database.ocptRowFieldVersionsTable).get())
      if (stamp.targetTableName == table) stamp.rowId,
  ];

  test('a group writing another row, absent here, is dropped whole', () async {
    await apply(_stamps('x', _wholeAsset('y')));

    expect(await assets(), isEmpty);
    expect(await stampedRows('assets'), isEmpty);
  });

  test('a group writing another row of this device leaves it as it was', () async {
    await addAsset('y');

    await apply(_stamps('x', _wholeAsset('y')));

    final row = (await assets()).single;
    expect(row.path, 'assets/y/aa.pdf');
    expect(row.label, 'Release');
    expect(await stampedRows('assets'), ['y']);
  });

  test('a second key stamp that contradicts the row drops the group', () async {
    await apply([
      ..._stamps('x', _wholeAsset('x')),
      ..._stamps('x', {'id': 'y'}),
    ]);

    expect(await assets(), isEmpty);
  });

  test('a key that is no text drops the group', () async {
    await apply(_stamps('5', {..._wholeAsset('x'), 'id': 5}));

    expect(await assets(), isEmpty);
  });

  test('the sound groups beside a dropped one are applied', () async {
    await apply([..._stamps('x', _wholeAsset('y')), ..._stamps('z', _wholeAsset('z'))]);

    expect((await assets()).single.id, 'z');
    expect((await stampedRows('assets')).toSet(), {'z'});
  });

  test('an edit that carries no key column is applied', () async {
    await addAsset('y');

    await apply(_stamps('y', {'label': 'Signed release'}));

    expect((await assets()).single.label, 'Signed release');
  });

  group('a composite key', () {
    // The rows a link names are beside the point here.
    setUp(() => database.customStatement('PRAGMA foreign_keys = OFF'));

    Future<void> addLink(String shotId, String roleId) => database
        .into(database.ocptShotCharactersTable)
        .insert(
          OcptShotCharactersTableCompanion.insert(shotId: shotId, roleId: roleId, position: 0),
        );

    Future<Map<String, int>> positions() async => {
      for (final row in await database.select(database.ocptShotCharactersTable).get())
        '${row.shotId} ${row.roleId}': row.position,
    };

    Future<void> applyLink(String rowId, Map<String, Object?> values) =>
        apply(_stamps(rowId, values, table: 'shot_characters'));

    test('that writes another row is dropped', () async {
      await addLink('shot-2', 'role-1');

      await applyLink('shot-1/role-1', {
        'shotId': 'shot-2',
        'roleId': 'role-1',
        'position': 7,
        'sortKey': 'a',
        'isDeleted': 0,
      });

      expect(await positions(), {'shot-2 role-1': 0});
      expect(await stampedRows('shot_characters'), isEmpty);
    });

    test('carried only in part is dropped when that part contradicts the row', () async {
      await addLink('shot-1', 'role-1');

      await applyLink('shot-1/role-1', {'roleId': 'role-2', 'position': 7});
      await applyLink('shot-1/role-1', {'shotId': 'shot-2', 'position': 7});

      expect(await positions(), {'shot-1 role-1': 0});
    });

    test('carried only in part, or not at all, is applied when it agrees', () async {
      await addLink('shot-1', 'role-1');

      await applyLink('shot-1/role-1', {'roleId': 'role-1', 'position': 7});
      expect(await positions(), {'shot-1 role-1': 7});

      await apply([
        const OcptFieldStamp(
          tableName: 'shot_characters',
          rowId: 'shot-1/role-1',
          columnName: 'position',
          value: 9,
          version: 101,
          deviceId: _otherDevice,
        ),
      ]);
      expect(await positions(), {'shot-1 role-1': 9});
    });

    test('a key whose last part holds the separator is applied', () async {
      await applyLink('shot-1/role/1', {
        'shotId': 'shot-1',
        'roleId': 'role/1',
        'position': 3,
        'sortKey': 'a',
        'isDeleted': 0,
      });

      expect(await positions(), {'shot-1 role/1': 3});
    });
  });

  group('a conflict', () {
    Future<OcptConflictResolveOutcome> resolve(
      OcptSyncConflictsTableCompanion conflict,
      OcptConflictChoice choice,
    ) async {
      await database.into(database.ocptSyncConflictsTable).insert(conflict);

      return replica.decide('conflict-1', choice);
    }

    test('never renames a row by taking the other version', () async {
      await addAsset('x');

      final outcome = await resolve(
        OcptSyncConflictsTableCompanion.insert(
          id: 'conflict-1',
          kind: OcptSyncConflictKind.fieldOverwritten,
          targetTableName: 'assets',
          rowId: 'x',
          columnName: const Value('id'),
          loserText: Value(ocptEncodeFieldValue('y')),
          detectedAt: DateTime.utc(2026),
        ),
        OcptConflictChoice.takeOther,
      );

      expect(outcome, OcptConflictResolveOutcome.nothingToResolve);
      expect((await assets()).single.id, 'x');
    });

    test('never renames a row by restoring it', () async {
      await addAsset('x', isDeleted: true);

      final outcome = await resolve(
        OcptSyncConflictsTableCompanion.insert(
          id: 'conflict-1',
          kind: OcptSyncConflictKind.editVersusDelete,
          targetTableName: 'assets',
          rowId: 'x',
          loserText: Value(ocptEncodeFieldValues({'id': 'y', 'label': 'Signed'})),
          detectedAt: DateTime.utc(2026),
        ),
        OcptConflictChoice.restore,
      );

      final row = (await assets()).single;
      expect(outcome, OcptConflictResolveOutcome.resolved);
      expect(row.id, 'x');
      expect(row.label, 'Signed');
    });
  });
}
