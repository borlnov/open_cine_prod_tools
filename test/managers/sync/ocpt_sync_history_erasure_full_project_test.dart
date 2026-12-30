// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:ocpt_sync_protocol/ocpt_sync_protocol.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_erasure_scrub.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_row_stamp_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_row_stamp_key.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_stored_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_synchronised_tables.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_parked_changeset_reason.dart';

import 'ocpt_sync_history_erasure_test_doubles.dart';
import 'services/ocpt_field_conflict_test_doubles.dart';

/// The labels of the assets that are not the deleted person's, which every cleaning keeps.
const _keptLabels = ['permit-of-the-harbour', 'release-of-grace'];

/// The non-null columns that only take known values, by `table.column`.
const _knownValues = {
  'project_info.page_format': 'usLetter',
  'roles.kind': 'speaking',
  'location_availabilities.kind': 'available',
  'media_cards.kind': 'camera',
  'assets.kind': 'personPhoto',
  'floor_plan_symbols.layer': 'set',
  'recording_devices.kind': 'camera',
  'elements.category': 'prop',
  'elements.source_kind': 'owned',
  'floor_plan_arrows.kind': 'movement',
  'sync_conflicts.kind': 'fieldOverwritten',
  'breakdown_tags.target_kind': 'element',
  'storyboard_annotations.kind': 'movementArrow',
  'budget_revenues.status': 'expected',
  'budget_resources.group_kind': 'subsidy',
  'budget_resources.status': 'pending',
  'shooting_slots.anchor_edge': 'start',
  'budget_commitments.status': 'quoteAccepted',
};

/// Run the tests of the cleaning of a project holding a row in every synchronised table.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late OcptHistoryEnvironment environment;

  setUpAll(() async => environment = await OcptHistoryEnvironment.start());
  setUp(() => environment.open());
  tearDown(() => environment.close());

  /// Write in [device] a row of the table [table], stamped as the app writes it: every nullable
  /// column empty, except those naming a person when [personId] is given, and those [texts] gives.
  Future<void> fill(
    OcptHistoryDevice device,
    TableInfo<Table, Object?> table,
    String rowId, {
    String? personId,
    Map<String, String> texts = const {},
  }) async {
    final values = <String, Object?>{};
    for (final column in table.$columns) {
      final name = column.$name;
      final isKey = table.$primaryKey.contains(column);
      if (column.$nullable) {
        values[name] = name.endsWith('person_id') ? personId : null;
      } else if (isKey || (column.defaultValue == null && column.clientDefault == null)) {
        values[name] =
            _knownValues['${table.actualTableName}.$name'] ??
            switch (column.type) {
              _ when ocptDayColumns.contains('${table.actualTableName}.$name') =>
                ocptStoredTextOfDay(DateTime(2026)),
              DriftSqlType.string => name.endsWith('person_id') ? personId ?? rowId : rowId,
              DriftSqlType.dateTime => DateTime.utc(2026),
              DriftSqlType.bool => false,
              _ => 0,
            };
      }
    }

    values.addAll(texts);

    await device.database.customInsert(
      'INSERT INTO ${table.actualTableName} (${values.keys.join(', ')}) '
      'VALUES (${values.keys.map((_) => '?').join(', ')})',
      variables: [for (final value in values.values) Variable<Object>(value)],
    );
    final stamps = await OcptRowStampService.seed(
      database: device.database,
      deviceId: device.replica.deviceId,
    );
    stamps.stampColumns(
      tableName: table.actualTableName,
      rowId: ocptCompositeRowStampKey([
        for (final column in table.$primaryKey) '${values[column.$name]}',
      ]),
      columnNames: [for (final column in table.$columns) ocptDartFieldName(column.$name)],
    );
    await stamps.flush(device.database);
  }

  /// Write a document labelled [label], of [personId] when given.
  Future<void> addAsset(OcptHistoryDevice device, String label, String? personId) =>
      device.replica.insertRow(
        device.database.ocptAssetsTable,
        label,
        OcptAssetsTableCompanion.insert(
          id: label,
          kind: OcptAssetKind.document,
          path: '/nowhere/$label',
          label: Value(label),
          addedAt: DateTime.utc(2026),
          personId: Value(personId),
        ),
      );

  /// Get the first device with the person to delete, their file, a document of nobody and one of
  /// somebody else.
  Future<OcptHistoryDevice> withAssets(OcptHistoryRelay server) async {
    final a = await environment.firstDevice(server);
    addTearDown(a.close);
    await a.addPerson();
    await a.replica.insertRow(
      a.database.ocptPeopleTable,
      'grace',
      OcptPeopleTableCompanion.insert(id: 'grace', firstName: const Value('Grace')),
    );
    await addAsset(a, _keptLabels.first, null);
    await addAsset(a, _keptLabels.last, 'grace');
    return a;
  }

  /// Serve a relay stopped at the end of the test.
  Future<OcptHistoryRelay> relay() async {
    final server = await environment.relay('one');
    addTearDown(server.stop);
    return server;
  }

  /// Send what [device] wrote to [server], reading nothing from it.
  Future<void> push(OcptHistoryDevice device, OcptHistoryRelay server) async {
    final pushed = await device.replica.changesetService.pushLocalEdits(
      database: device.database,
      storage: server.open(),
      relayId: server.baseUri.toString(),
      deviceId: device.replica.deviceId,
    );
    expect(pushed.status.isSuccess, isTrue);
  }

  /// Get everything the log of [server] holds, as text.
  String logOf(OcptHistoryRelay server) => server.store
      .readSince(ocptHistoryProjectId, OcptSequenceNumber.zero)
      .map((entry) => utf8.decode(entry.envelope.payload))
      .join();

  /// Expect nothing of the person on [server], the other documents kept and the mark written.
  void expectCleaned(OcptHistoryRelay server) {
    expect(server.found(), isEmpty);
    expect(server.mark, isNotNull);
    for (final label in _keptLabels) {
      expect(logOf(server), contains(label));
    }
  }

  test('a changeset is stripped, parked or not, whatever owns its documents', () async {
    final server = await relay();
    final a = await withAssets(server);
    await push(a, server);
    final payload = server.store
        .readSince(ocptHistoryProjectId, OcptSequenceNumber.zero)
        .single
        .envelope
        .payload;
    await a.database
        .into(a.database.ocptSyncParkedChangesetsTable)
        .insert(
          OcptSyncParkedChangesetsTableCompanion.insert(
            relayId: 'elsewhere',
            sequence: 1,
            changesetId: 'parked',
            originDeviceId: 'device-z',
            payload: payload,
            reason: OcptParkedChangesetReason.unreadable,
            parkedAt: DateTime.utc(2026),
          ),
        );

    final stripped = await OcptErasureScrub.stripPayload(
      database: a.database,
      payload: payload,
      erasedIds: {ocptHistoryPersonId},
    );
    await OcptErasureScrub.stripParked(database: a.database, erasedIds: {ocptHistoryPersonId});
    final parked = await a.database.select(a.database.ocptSyncParkedChangesetsTable).getSingle();

    for (final bytes in [stripped!, parked.payload]) {
      final text = utf8.decode(bytes);
      for (final secret in ocptHistorySecrets) {
        expect(text, isNot(contains(secret)));
      }
      for (final label in _keptLabels) {
        expect(text, contains(label));
      }
    }
  });

  test('a log naming documents of everyone and nobody is cleaned', () async {
    final server = await relay();
    final a = await withAssets(server);
    await a.sync(server);
    await a.deletePerson();

    await a.sync(server);

    expectCleaned(server);
  });

  test('what is read naming documents of everyone and nobody is blanked', () async {
    final server = await relay();
    final a = await withAssets(server);
    await a.sync(server);
    final b = await a.copy('b');
    addTearDown(b.close);
    await a.deletePerson();
    await a.sync(server);
    await b.replica.setColumns('assets', _keptLabels.first, {'label': _keptLabels.first});
    await b.replica.setColumns('assets', 'release', {'label': ocptHistoryFileName});
    await push(b, server);
    expect(server.found(), isNotEmpty);

    await a.sync(server);

    expectCleaned(server);
  });

  test('a project holding a row of every table is cleaned', () async {
    final server = await relay();
    final a = await withAssets(server);
    await a.database.customStatement('PRAGMA foreign_keys = OFF');
    for (final table in ocptSynchronisedTables(a.database)) {
      final name = table.actualTableName;
      // The people are written above, and a project has one name, which it holds already.
      if (const {'people', 'person_erasures', 'project_names'}.contains(name)) {
        continue;
      }
      await fill(a, table, '$name-bare');
      await fill(a, table, '$name-grace', personId: 'grace');
    }
    await a.database.customStatement('PRAGMA foreign_keys = ON');
    await a.sync(server);
    await a.deletePerson();

    await a.sync(server);

    expectCleaned(server);
    expect(server.copy, isNotNull);
  });

  test('every text a deletion blanks leaves the relay, its copy included', () async {
    /// Get the text written in [column] of [table], found nowhere else.
    String textOf(String table, String column) => 'zq-$table-$column-qz';
    Map<String, String> textsOf(String table, List<String> columns) => {
      for (final column in columns) column: textOf(table, column),
    };
    const personColumns = [
      'first_name',
      'last_name',
      'email',
      'phone',
      'address_line1',
      'address_line2',
      'postal_code',
      'city',
      'region',
      'country',
      'minor_notes',
      'accommodation_notes',
      'travel_notes',
      'dietary_notes',
      'allergies',
      'measurement_height',
      'measurement_chest',
      'measurement_waist',
      'measurement_hips',
      'size_top',
      'size_bottom',
      'size_shoes',
      'hmc_notes',
      'notes',
    ];
    // By table, the columns holding text of a row only the person owns, or about them.
    const ownedColumns = {
      'person_positions': ['custom_label'],
      'person_skills': ['label'],
      'person_unavailabilities': ['reason'],
      'role_candidates': ['notes'],
      'assets': ['path', 'label'],
      'sync_conflicts': [
        'base_text',
        'winner_text',
        'loser_text',
        'context_before',
        'context_after',
      ],
      'sync_conflict_decisions': ['outcome_text', 'outcome_digest', 'discarded_text'],
    };
    // What the person's notes said when a version of the project was taken.
    final versioned = textOf('project_versions', 'notes');
    final secrets = [
      versioned,
      for (final column in personColumns) textOf('people', column),
      for (final MapEntry(key: table, value: columns) in ownedColumns.entries)
        for (final column in columns) textOf(table, column),
    ];
    // A position's own wording is kept on purpose: it names a job, not the person.
    final kept = textOf('person_positions', 'custom_label');

    final server = await relay();
    final a = await withAssets(server);
    // The rows filled point at rows that do not exist, and are still written by the deletion.
    await a.database.customStatement('PRAGMA foreign_keys = OFF');
    await a.replica.setColumns('people', ocptHistoryPersonId, {'notes': versioned});
    await a.replica.createVersion('Before the deletion');
    await a.replica.setColumns('people', ocptHistoryPersonId, textsOf('people', personColumns));
    for (final table in ocptSynchronisedTables(a.database)) {
      final name = table.actualTableName;
      final columns = ownedColumns[name];
      if (columns == null) {
        continue;
      }
      await fill(
        a,
        table,
        '$name-ada',
        personId: ocptHistoryPersonId,
        texts: {
          ...textsOf(name, columns),
          if (name == 'sync_conflicts') ...{
            'target_table_name': 'people',
            'row_id': ocptHistoryPersonId,
          },
          if (name == 'sync_conflict_decisions') 'conflict_id': 'sync_conflicts-ada',
        },
      );
    }
    await a.sync(server);
    await a.manager.publishSnapshot(
      storage: server.open(),
      projectFilePath: a.path,
      projectName: 'Movie',
      appVersion: '0.1.0',
      sequenceUpTo: const OcptSequenceNumber(1),
      deviceId: 'device-a',
    );
    expect(secrets.toSet().difference(server.found(secrets)), isEmpty);
    final published = server.copy!.snapshotId;

    await a.deletePerson();
    await a.sync(server);

    expect(server.found(secrets), {kept});
    expect(server.copy!.snapshotId, isNot(published));
    expect(server.mark, isNotNull);
  });
}
