// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:typed_data';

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

/// Get the changeset [json] (the decoded payload of a parked changeset) without what concerns the
/// people of [erasedPersonIds]: the stamps of their row, of the rows only they own (the owner is
/// read from the changeset itself, or from [localOwners], what this replica holds of those rows),
/// and the value of a conflict or of a decision that holds their id. Everything else is left as
/// it was, keys this build does not know included. [json] is not modified; `changed` says whether
/// anything was taken out.
///
/// What this cannot reach is what cannot be read: a payload that is not JSON, and the parts of a
/// conflict row that say nothing of the person on their own.
({Map<String, dynamic> json, bool changed}) ocptStripErasedFromChangeset({
  required Map<String, dynamic> json,
  required Set<String> erasedPersonIds,
  Map<(String, String), String> localOwners = const {},
}) {
  final stamps = json['fieldStamps'];
  if (stamps is! List || erasedPersonIds.isEmpty) {
    return (json: json, changed: false);
  }

  final owners = {...localOwners, ..._ownersInStamps(stamps)};
  bool concerns(Object? stamp) {
    if (stamp is! Map<String, dynamic>) {
      return false;
    }
    final table = stamp['tableName'];
    final rowId = stamp['rowId'];
    final value = stamp['value'];
    if (table == 'people') {
      return erasedPersonIds.contains(rowId);
    }
    if (ocptPersonOwnedColumns.containsKey(table)) {
      return erasedPersonIds.contains(owners[(table as String, rowId as String)]);
    }
    if ((table == 'sync_conflicts' || table == 'sync_conflict_decisions') && value is String) {
      return erasedPersonIds.any(value.contains);
    }

    return false;
  }

  final kept = [
    for (final stamp in stamps)
      if (!concerns(stamp)) stamp,
  ];
  if (kept.length == stamps.length) {
    return (json: json, changed: false);
  }

  return (json: {...json, 'fieldStamps': kept}, changed: true);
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
