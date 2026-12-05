// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_schedule_edit_bases.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';

/// Guard that every column a save names as the one it started from is a real key of its row.
///
/// The bases of a save are spelt by hand, and a key no row has is compared with nothing: the save
/// then writes over a peer's value without telling it. This guard reads the source of the whole
/// app: the bases written as a literal under their table, the `_basesOf` helpers of the sheets and
/// the column maps the resources blocs hand to their helpers, each against the columns of its
/// table.
void main() {
  late OcptProjectDatabase database;
  late Map<String, Set<String>> columnsByTable;

  setUp(() {
    database = OcptProjectDatabase.memory();
    columnsByTable = {
      for (final table in database.allTables)
        table.actualTableName: {
          for (final column in table.$columns) ocptDartFieldName(column.name),
        },
    };
  });

  tearDown(() => database.close());

  /// Get the text between the brace at [open] of [source] and its closing one.
  String braced(String source, int open) {
    var depth = 0;
    for (var i = open; i < source.length; i++) {
      if (source[i] == '{') {
        depth++;
      } else if (source[i] == '}' && --depth == 0) {
        return source.substring(open + 1, i);
      }
    }

    return source.substring(open + 1);
  }

  /// Get the string keys of the map literal [body], at any depth.
  Set<String> keysOf(String body) => {
    for (final match in RegExp(r"'(\w+)'\s*:").allMatches(body)) match.group(1)!,
  };

  /// Get the source of every Dart file of `lib/`, by path.
  Map<String, String> sources() => {
    for (final file in Directory('lib').listSync(recursive: true))
      if (file is File && file.path.endsWith('.dart') && !file.path.contains('generated'))
        file.path: file.readAsStringSync(),
  };

  void expectColumns(String where, String table, Set<String> keys) {
    expect(columnsByTable.containsKey(table), isTrue, reason: '$where names no table $table');
    for (final key in keys) {
      expect(columnsByTable[table], contains(key), reason: '$where: $key is no column of $table');
    }
  }

  test('the bases written as a literal under their table name real columns', () {
    final pattern = RegExp(r"\(\s*'([a-z_]+)',\s*[^()]*\)\s*:\s*\{");
    var found = 0;
    for (final entry in sources().entries) {
      for (final match in pattern.allMatches(entry.value)) {
        found++;
        expectColumns(entry.key, match.group(1)!, keysOf(braced(entry.value, match.end - 1)));
      }
    }
    expect(found, greaterThan(10), reason: 'the scan must find the bases of the app');
  });

  test('the _basesOf helpers of the sheets name real columns of their table', () {
    const tables = {
      'ocpt_element_sheet_scenes_card.dart': 'scene_elements',
      'ocpt_location_sheet_availabilities_card.dart': 'location_availabilities',
      'ocpt_person_sheet_positions_card.dart': 'person_positions',
      'ocpt_person_sheet_unavailabilities_card.dart': 'person_unavailabilities',
    };
    final all = sources();
    for (final entry in tables.entries) {
      final source = all.entries.firstWhere((e) => e.key.endsWith(entry.key)).value;
      final start = source.indexOf(RegExp(r'_basesOf\([^)]*\)\s*=>\s*\{'));
      expect(start, isNot(-1), reason: '${entry.key} has no _basesOf helper');
      final open = source.indexOf('{', source.indexOf('=>', start));
      expectColumns(entry.key, entry.value, keysOf(braced(source, open)));
    }
  });

  test('the column maps handed to the resources bases helpers name real columns', () {
    const helpers = {
      'ocptLocationBases': 'locations',
      'ocptLocationAssetBases': 'assets',
      '_basesOfPerson': 'people',
      '_basesOfElement': 'elements',
    };
    var found = 0;
    for (final entry in sources().entries) {
      for (final helper in helpers.entries) {
        for (final match in RegExp('${helper.key}\\(([^{;]*?)\\{').allMatches(entry.value)) {
          if (entry.value.substring(0, match.start).trimRight().endsWith('OcptEditBases')) {
            continue; // The definition of the helper itself.
          }
          found++;
          expectColumns(entry.key, helper.value, keysOf(braced(entry.value, match.end - 1)));
        }
      }
    }
    expect(found, greaterThan(5));
  });

  test('every column of the schedule block bases is a column of a block', () {
    expectColumns('OcptScheduleBlockBaseColumn', 'shooting_day_blocks', {
      for (final column in OcptScheduleBlockBaseColumn.values) column.name,
    });
  });
}
