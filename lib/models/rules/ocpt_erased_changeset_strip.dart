// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:typed_data';

import 'package:open_cine_prod_tools/models/rules/ocpt_erased_conflict_values.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_person_links.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';

/// Get the table, the row and the owner of every row of the tables [ocptPersonOwnedColumns] names
/// that [stamps] (the `fieldStamps` of a changeset, as JSON) say a person owns.
Map<(String, String), String> _ownersInStamps(List<dynamic> stamps) {
  final owners = <(String, String), String>{};
  for (final stamp in stamps) {
    if (stamp is! Map<String, dynamic>) {
      continue;
    }
    final table = stamp['tableName'];
    final column = ocptPersonOwnedColumns[table];
    if (column != null && stamp['columnName'] == ocptDartFieldName(column)) {
      final value = stamp['value'];
      if (value is String && stamp['rowId'] is String) {
        owners[(table as String, stamp['rowId'] as String)] = value;
      }
    }
  }

  return owners;
}

/// The columns of a conflict whose text can say what a person's data was, by Dart name.
const _conflictTextColumns = {
  'baseText',
  'winnerText',
  'loserText',
  'contextBefore',
  'contextAfter',
};

/// The columns of a decision whose text can say what a person's data was, by Dart name.
const _decisionTextColumns = {'outcomeText', 'outcomeDigest', 'discardedText'};

/// The conflict a changeset or this replica holds: what it is about, and whether it is tombstoned.
typedef OcptStripConflictRef = ({String tableName, String rowId, bool isDeleted});

/// Get the changeset [json] (the decoded payload of a parked changeset) with what concerns the
/// people of [erasedPersonIds] **blanked, never dropped**: a stamp that is taken out of a parked
/// changeset may be the insert of a row, which then never applies (a column that cannot be null, a
/// row that others reference) and holds back every later changeset of its device for ever.
///
/// - The stamps of the person's row take the values of [erasedPersonValues] (the erasure's own
///   empty values, by Dart column name) and are tombstoned.
/// - The stamps of a row only they own (the owner is read from the changeset itself, or from
///   [localOwners], what this replica holds of those rows) have the columns of
///   [ocptPersonOwnedBlankedColumns] emptied and are tombstoned. The owner and the other references
///   stay: they say nothing of the person.
/// - The texts of a conflict about them (or about a row they own), and of the decisions about such
///   a conflict, are emptied and the row tombstoned; a conflict about another row loses its edited
///   value that is their id, and nothing else. A conflict or a decision of the changeset is read
///   from the changeset first, then from [localConflicts] and [localDecisionConflicts].
///
/// Everything else is left as it was, keys this build does not know included. [json] is not
/// modified; `changed` says whether anything was blanked. What this cannot reach is what cannot be
/// read: a payload that is not JSON.
({Map<String, dynamic> json, bool changed}) ocptStripErasedFromChangeset({
  required Map<String, dynamic> json,
  required Set<String> erasedPersonIds,
  Map<(String, String), String> localOwners = const {},
  Map<String, Object?> erasedPersonValues = const {},
  Map<String, OcptStripConflictRef> localConflicts = const {},
  Map<String, String> localDecisionConflicts = const {},
}) {
  final stamps = json['fieldStamps'];
  if (stamps is! List || erasedPersonIds.isEmpty) {
    return (json: json, changed: false);
  }

  final owners = {...localOwners, ..._ownersInStamps(stamps)};

  // What each conflict and each decision of the changeset is about.
  final targetTables = <String, String>{};
  final targetRows = <String, String>{};
  final conflictIds = <String>{};
  final decisionConflicts = <String, String>{};
  final conflictValues = <String, List<String>>{};
  for (final stamp in stamps.whereType<Map<String, dynamic>>()) {
    final rowId = stamp['rowId'];
    final column = stamp['columnName'];
    final value = stamp['value'];
    if (rowId is! String) {
      continue;
    }
    if (stamp['tableName'] == 'sync_conflicts') {
      conflictIds.add(rowId);
      if (value is String && column == 'targetTableName') {
        targetTables[rowId] = value;
      } else if (value is String && column == 'rowId') {
        targetRows[rowId] = value;
      } else if (value is String &&
          column != 'loserText' &&
          _conflictTextColumns.contains(column)) {
        conflictValues.putIfAbsent(rowId, () => []).add(value);
      }
    } else if (stamp['tableName'] == 'sync_conflict_decisions' &&
        column == 'conflictId' &&
        value is String) {
      decisionConflicts[rowId] = value;
    }
  }

  // The conflicts about a person or a row only they own, or whose kept value is their id.
  final concernedConflicts = <String>{};
  for (final id in conflictIds) {
    final local = localConflicts[id];
    final table = targetTables[id] ?? local?.tableName;
    final row = targetRows[id] ?? local?.rowId;
    if ((table != null && row != null && _isOwnedByErased(table, row, owners, erasedPersonIds)) ||
        (conflictValues[id] ?? const []).any((v) => ocptValueIsErasedPerson(v, erasedPersonIds))) {
      concernedConflicts.add(id);
    }
  }

  bool isDecisionConcerned(String decisionId) {
    final conflict = decisionConflicts[decisionId] ?? localDecisionConflicts[decisionId];

    return conflict != null &&
        (concernedConflicts.contains(conflict) || (localConflicts[conflict]?.isDeleted ?? false));
  }

  var changed = false;
  final result = <Object?>[];
  for (final stamp in stamps) {
    final blanked = stamp is! Map<String, dynamic>
        ? null
        : _blank(
            stamp: stamp,
            erasedPersonIds: erasedPersonIds,
            owners: owners,
            erasedPersonValues: erasedPersonValues,
            concernedConflicts: concernedConflicts,
            isDecisionConcerned: isDecisionConcerned,
          );
    changed = changed || blanked != null;
    result.add(blanked ?? stamp);
  }

  return changed
      ? (json: {...json, 'fieldStamps': result}, changed: true)
      : (json: json, changed: false);
}

/// Tell whether the row [rowId] of [table] is a person of [erased], or a row only one owns.
bool _isOwnedByErased(
  String table,
  String rowId,
  Map<(String, String), String> owners,
  Set<String> erased,
) =>
    (table == 'people' && erased.contains(rowId)) ||
    (ocptPersonOwnedColumns.containsKey(table) && erased.contains(owners[(table, rowId)]));

/// Get [stamp] with what concerns [erasedPersonIds] blanked, or null when nothing does.
Map<String, dynamic>? _blank({
  required Map<String, dynamic> stamp,
  required Set<String> erasedPersonIds,
  required Map<(String, String), String> owners,
  required Map<String, Object?> erasedPersonValues,
  required Set<String> concernedConflicts,
  required bool Function(String decisionId) isDecisionConcerned,
}) {
  final table = stamp['tableName'];
  final rowId = stamp['rowId'];
  final column = stamp['columnName'];
  final value = stamp['value'];
  if (table is! String || rowId is! String || column is! String) {
    return null;
  }

  Object? blank;
  var isBlanked = false;
  void set(Object? to) {
    isBlanked = !(value == to);
    blank = to;
  }

  if (_isOwnedByErased(table, rowId, owners, erasedPersonIds)) {
    if (column == 'isDeleted') {
      set(1);
    } else if (table == 'people' && erasedPersonValues.containsKey(column)) {
      set(erasedPersonValues[column]);
    } else if (ocptPersonOwnedBlankedColumns[table]?.keys.map(ocptDartFieldName).contains(column) ??
        false) {
      set('');
    }
  } else if (table == 'sync_conflicts') {
    if (concernedConflicts.contains(rowId)) {
      if (column == 'isDeleted') {
        set(1);
      } else if (_conflictTextColumns.contains(column)) {
        set('');
      }
    } else if (column == 'loserText' && value is String) {
      final kept = ocptWithoutErasedEntries(value, erasedPersonIds);
      if (kept != null) {
        set(kept);
      }
    }
  } else if (table == 'sync_conflict_decisions') {
    final ownOutcome =
        column == 'outcomeText' &&
        value is String &&
        ocptValueIsErasedPerson(value, erasedPersonIds);
    if (ownOutcome || isDecisionConcerned(rowId)) {
      if (column == 'isDeleted') {
        set(1);
      } else if (_decisionTextColumns.contains(column)) {
        set('');
      }
    }
  }

  return isBlanked ? {...stamp, 'value': blank} : null;
}

/// Get the changeset the bytes [payload] carry as a JSON object, or null when they are not one: a
/// payload that cannot be read is left as it is.
Map<String, dynamic>? ocptDecodeChangesetJson(Uint8List payload) {
  Map<String, dynamic>? json;
  try {
    final decoded = jsonDecode(utf8.decode(payload));
    json = decoded is Map<String, dynamic> ? decoded : null;
  } on FormatException {
    json = null;
  }

  return json;
}
