// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';

/// Run the tests of the saves that touch columns that only mean something together.
void main() {
  late OcptProjectDatabase database;

  setUp(() => database = OcptProjectDatabase.memory());

  tearDown(() => database.close());

  /// Insert a position of a person whose both columns a peer stamped, as the peer left them.
  Future<OcptPersonPositionRow> insertPosition({String positionId = 'gaffer'}) async {
    await database.into(database.ocptPeopleTable).insert(OcptPeopleTableCompanion.insert(id: 'p'));
    await database
        .into(database.ocptPersonPositionsTable)
        .insert(
          OcptPersonPositionsTableCompanion.insert(
            id: 'pos',
            personId: 'p',
            positionId: Value(positionId),
            customLabel: const Value('peer label'),
          ),
        );
    await database.batch(
      (batch) => batch.insertAll(database.ocptRowFieldVersionsTable, [
        for (final column in ['positionId', 'customLabel'])
          OcptRowFieldVersionsTableCompanion.insert(
            targetTableName: 'person_positions',
            rowId: 'pos',
            columnName: column,
            version: 5,
            deviceId: 'peer',
          ),
      ]),
    );

    return database.select(database.ocptPersonPositionsTable).getSingle();
  }

  Future<void> save(
    OcptPersonPositionRow current,
    OcptPersonPositionRow next,
    Map<String, Object?> bases,
  ) => database.transaction(() async {
    final stamps = await OcptRowStampService.seed(database: database, deviceId: 'me');
    await OcptRowStampService.writeAndStamp(
      database: database,
      table: database.ocptPersonPositionsTable,
      rowId: 'pos',
      current: current,
      next: next,
      stamps: stamps,
      bases: bases,
    );
    await stamps.flush(database);
  });

  test('a group is written whole from the values of the person, never by half', () async {
    final current = await insertPosition();
    // The person changed the position and left the label at what they saw: the peer's label
    // would otherwise stay beside a position it does not go with.
    await save(current, current.copyWith(positionId: 'dop', customLabel: 'base label'), {
      'positionId': 'gaffer',
      'customLabel': 'base label',
    });

    final stored = await database.select(database.ocptPersonPositionsTable).getSingle();
    expect(stored.positionId, 'dop');
    expect(stored.customLabel, 'base label');
    final stamps = await database.select(database.ocptRowFieldVersionsTable).get();
    expect(
      stamps
          .where((s) => s.deviceId == 'me' && s.targetTableName == 'person_positions')
          .map((s) => s.columnName),
      {'positionId', 'customLabel'},
    );
    final journal = await database.select(database.ocptSyncConflictsTable).get();
    expect(journal.map((c) => c.columnName), contains('customLabel'));
  });

  test('a group none of whose columns is written keeps the peer values', () async {
    final current = await insertPosition();
    await save(current, current.copyWith(positionId: 'gaffer', customLabel: 'base label'), {
      'positionId': 'gaffer',
      'customLabel': 'base label',
    });

    final stored = await database.select(database.ocptPersonPositionsTable).getSingle();
    expect(stored.customLabel, 'peer label');
  });
}
