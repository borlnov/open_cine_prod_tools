// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/services/ocpt_object_place_ops.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_policy.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_object_place_spec.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_synchronised_tables.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';

import 'ocpt_field_conflict_test_doubles.dart';
import 'ocpt_sync_replica_test_doubles.dart';

/// Run the tests of where the objects of conflicts are found.
void main() {
  setUpAll(() => OcptGlobalManager.instance);

  late OcptSyncReplica replica;

  setUp(() async {
    replica = await OcptSyncReplica.first('device-a');
  });

  tearDown(() => replica.close());

  /// Get the place of the object [rowId] of [table].
  Future<OcptObjectPlace> placeOf(String table, String rowId) async {
    final places = await OcptObjectPlaceOps.load(
      database: replica.database,
      keys: [(table, rowId)],
    );

    return places[ocptPlaceKey(table, rowId)]!;
  }

  test('every table of the policy is placed, through columns that exist', () {
    final database = replica.database;
    final tables = {
      for (final table in ocptSynchronisedTables(database)) table.actualTableName: table,
    };
    for (final name in ocptConflictPolicyTableNames) {
      final spec = ocptPlaceSpecOf(name);
      expect(spec, isNotNull, reason: name);
      final columns = {for (final column in tables[name]!.$columns) column.name};
      for (final column in spec!.textColumns) {
        expect(columns, contains(column), reason: '$name.$column');
      }
      for (final (column, parent) in spec.parents) {
        expect(columns, contains(column), reason: '$name.$column');
        expect(tables, contains(parent), reason: '$name.$column');
      }
      final nameFrom = spec.nameFrom;
      if (nameFrom != null) {
        expect(columns, contains(nameFrom.$1), reason: '$name.${nameFrom.$1}');
        expect(tables, contains(nameFrom.$2), reason: '$name.${nameFrom.$1}');
      }
    }
  });

  test('a row nobody holds is a single missing step, for every table of the policy', () async {
    for (final name in ocptConflictPolicyTableNames) {
      final place = await placeOf(name, 'nobody');

      expect(place.steps, hasLength(1), reason: name);
      expect(place.object.isMissing, isTrue, reason: name);
      expect(place.object.tableName, name);
    }
  });

  test('a shot is found in its scene, under its code', () async {
    await replica.database.customStatement(
      "INSERT INTO scenes (id, screenplay_id, position, heading, scene_number, char_start, char_end, "
      "is_deleted) VALUES ('scene-1', '$ocptSyncReplicaScreenplayId', 11, 'INT. HOUSE', '12', 0, 0, 0)",
    );
    for (final (id, key) in [('shot-1', 'a'), ('shot-2', 'b')]) {
      await replica.insertShot(id);
      await replica.setColumns('shots', id, {'scene_id': 'scene-1', 'sort_key': key});
    }
    final place = await placeOf('shots', 'shot-2');

    expect([for (final step in place.steps) step.tableName], ['scenes', 'shots']);
    expect(place.steps.first.text, '12');
    expect(place.object.text, '12/2');
    expect(place.mode?.name, 'shotList');
  });

  test('a scene without a number goes by its position, and the episode is left out', () async {
    await replica.database.customStatement(
      "INSERT INTO scenes (id, screenplay_id, position, heading, char_start, char_end, is_deleted) "
      "VALUES ('scene-1', '$ocptSyncReplicaScreenplayId', 3, 'INT. HOUSE', 0, 0, 0)",
    );
    final place = await placeOf('scenes', 'scene-1');

    expect(place.steps, hasLength(1));
    expect(place.object.text, '4');
  });

  test('a person is named by their names, and a deleted or missing parent is flagged', () async {
    await replica.insertPerson('person-1');
    await replica.setColumns('people', 'person-1', {'first_name': 'Antoine', 'last_name': 'Morel'});
    await replica.database.customStatement(
      "INSERT INTO person_skills (id, person_id, label, sort_key, is_deleted) "
      "VALUES ('skill-1', 'person-1', 'Driving', 'a', 0)",
    );
    await replica.deleteRow('people', 'person-1');
    final place = await placeOf('person_skills', 'skill-1');

    expect([for (final step in place.steps) step.text], ['Antoine Morel', 'Driving']);
    expect(place.steps.first.isDeleted, isTrue);
    expect(place.object.isDeleted, isFalse);
  });

  test('the objects of a day, a slot and a crew member read as a chain', () async {
    await replica.insertPerson('person-1');
    await replica.setColumns('people', 'person-1', {'first_name': 'Léa'});
    await replica.insertDay('day-b');
    await replica.setColumns('shooting_days', 'day-b', {'date': '2026-06-01T00:00:00.000Z'});
    await replica.insertDay('day-a');
    await replica.setColumns('shooting_days', 'day-a', {'date': '2026-05-01T00:00:00.000Z'});
    await replica.insertSlot('slot-1', 'day-b');
    await replica.database.customStatement(
      "INSERT INTO shooting_slot_crew (id, slot_id, person_id, sort_key, is_deleted) "
      "VALUES ('crew-1', 'slot-1', 'person-1', 'a', 0)",
    );
    final place = await placeOf('shooting_slot_crew', 'crew-1');

    expect(
      [for (final step in place.steps) step.tableName],
      ['shooting_days', 'shooting_slots', 'shooting_slot_crew'],
    );
    expect(place.steps.first.number, 1);
    expect(place.object.text, 'Léa');
  });
}
