// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alert.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_snapshot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_resources_search.dart';

/// Get every [OcptConsistencyAlert] that [snapshot] holds: the duplicates two devices made by
/// hand, then the contradictions only a merge can produce, each group in a stable order, so that
/// two replicas that hold the same rows answer the same list.
///
/// **Nothing is repaired and nothing is guessed.** A duplicate needs rows that **two different
/// devices** created (a duplicate made by one person is one they meant) and that no value tells
/// apart; there is no rule on codes, on day dates or on the placement of a slot. The values are
/// compared normalised: case, accents and runs of spaces are no difference.
///
/// The schedule's own rules stay in `ocptComputeScheduleAlerts`, which this never repeats.
List<OcptConsistencyAlert> ocptComputeConsistencyAlerts(OcptConsistencySnapshot snapshot) {
  final alerts = [
    ..._duplicates(
      rule: OcptConsistencyRule.duplicatePerson,
      rows: snapshot.people,
      key: (row) => [_normalised(row.fields['firstName']), _normalised(row.fields['lastName'])],
      isCompatible: (first, second) =>
          !_differs(first, second, 'email') && !_differs(first, second, 'phone'),
      compared: const ['firstName', 'lastName', 'email', 'phone'],
    ),
    ..._duplicates(
      rule: OcptConsistencyRule.duplicateLocation,
      rows: snapshot.locations,
      key: (row) => [_normalised(row.fields['name'])],
      isCompatible: (first, second) => !_differs(first, second, 'city'),
      compared: const ['name', 'city'],
    ),
    ..._duplicates(
      rule: OcptConsistencyRule.duplicateSet,
      rows: snapshot.sets,
      key: (row) => [row.fields['locationId'] ?? '', _normalised(row.fields['name'])],
      isCompatible: (first, second) => true,
      compared: const ['locationId', 'name'],
    ),
    ..._duplicates(
      rule: OcptConsistencyRule.duplicateElement,
      rows: snapshot.elements,
      key: (row) => [row.fields['category'] ?? '', _normalised(row.fields['name'])],
      isCompatible: (first, second) => true,
      compared: const ['category', 'name'],
    ),
    ..._duplicates(
      rule: OcptConsistencyRule.duplicateRole,
      rows: snapshot.roles,
      // The role of a character of the text and one added by hand never double each other: only
      // two of one origin do.
      key: (row) => [_normalised(row.fields['name']), row.fields['origin'] ?? '0'],
      isCompatible: (first, second) => true,
      compared: const ['name', 'origin'],
    ),
  ]..sort(_compareAlerts);

  final contradictions = <OcptConsistencyAlert>[
    for (final entry in snapshot.entries)
      if (_integer(entry.fields['debit']) != 0 && _integer(entry.fields['credit']) != 0)
        _alert(OcptConsistencyRule.entryDebitAndCredit, [entry], const ['debit', 'credit']),
    for (final window in snapshot.windows)
      if (window.fields['end'] != null &&
          window.fields['end']!.isNotEmpty &&
          _day(window.fields['end']).compareTo(_day(window.fields['start'])) < 0)
        _alert(OcptConsistencyRule.windowEndsBeforeStart, [window], const ['start', 'end']),
    for (final commitment in snapshot.commitments)
      if (commitment.fields['linePosteId'] != commitment.fields['posteId'])
        _alert(
          OcptConsistencyRule.commitmentLineInOtherPoste,
          [commitment],
          const ['posteId', 'linePosteId', 'lineId'],
        ),
  ]..sort(_compareAlerts);

  return [...alerts, ...contradictions];
}

/// Get the key a dismissal of an alert of [rule] about [rows] (with the compared [fields] of each,
/// in the order of [rows]) is recorded under: a digest of all of it, in which nothing is in clear.
String ocptAlertKey({
  required OcptConsistencyRule rule,
  required List<OcptRowKey> rows,
  required List<Map<String, String>> fields,
}) {
  final text = StringBuffer(rule.name);
  for (var index = 0; index < rows.length; index++) {
    text
      ..write('\n${rows[index].$1}/${rows[index].$2}')
      ..write('\n${jsonEncode(Map.fromEntries(fields[index].entries.toList()..sort(_byKey)))}');
  }

  return sha256.convert(utf8.encode(text.toString())).toString();
}

/// Get the tag of the person [personId] a dismissal records: a digest of the person's row key, in
/// which nobody is named, and which cannot be guessed back to a person without their id.
String ocptPersonTag(String personId) =>
    sha256.convert(utf8.encode('person-tag/$personId')).toString();

/// Compare two entries of a map by key.
int _byKey(MapEntry<String, String> first, MapEntry<String, String> second) =>
    first.key.compareTo(second.key);

/// Build the alert of [rule] about [rows], keyed by what it compared of each.
OcptConsistencyAlert _alert(
  OcptConsistencyRule rule,
  List<OcptAlertRow> rows,
  List<String> compared,
) {
  final sorted = [...rows]..sort((first, second) => _compareRows(first.row, second.row));

  return OcptConsistencyAlert(
    rule: rule,
    rows: [for (final row in sorted) row.row],
    key: ocptAlertKey(
      rule: rule,
      rows: [for (final row in sorted) row.row],
      fields: [
        for (final row in sorted)
          {for (final name in compared) name: _normalised(row.fields[name])},
      ],
    ),
  );
}

/// Compare two row keys, by table then by id.
int _compareRows(OcptRowKey first, OcptRowKey second) {
  final byTable = first.$1.compareTo(second.$1);

  return byTable != 0 ? byTable : first.$2.compareTo(second.$2);
}

/// Compare two alerts, by rule then by rows.
int _compareAlerts(OcptConsistencyAlert first, OcptConsistencyAlert second) {
  final byRule = first.rule.index.compareTo(second.rule.index);
  if (byRule != 0) {
    return byRule;
  }

  return first.key.compareTo(second.key);
}

/// Get the text [value] compared as a name is: trimmed, lower-cased, without accents, its runs of
/// spaces one space.
String _normalised(String? value) =>
    ocptResourcesSearchNormalized(value ?? '').replaceAll(RegExp(r'\s+'), ' ');

/// Get [value] as a whole number, 0 for a text that is none.
int _integer(String? value) => int.tryParse(value ?? '') ?? 0;

/// Get the calendar day of the stored date [value], its `yyyy-MM-dd` start.
String _day(String? value) {
  final text = value ?? '';

  return text.length > 10 ? text.substring(0, 10) : text;
}

/// Tell whether the rows [first] and [second] both carry a value for [field] and the two differ.
bool _differs(OcptAlertRow first, OcptAlertRow second, String field) {
  final one = _normalised(first.fields[field]);
  final other = _normalised(second.fields[field]);

  return one.isNotEmpty && other.isNotEmpty && one != other;
}

/// Get the duplicate alerts of [rows] under [rule]: rows of one [key] that may be one object
/// ([isCompatible]) and that two different devices created, grouped so that an alert is a set of
/// rows linked together. A row with a blank key part, or whose creator is unknown, is never one.
List<OcptConsistencyAlert> _duplicates({
  required OcptConsistencyRule rule,
  required List<OcptAlertRow> rows,
  required List<String> Function(OcptAlertRow row) key,
  required bool Function(OcptAlertRow first, OcptAlertRow second) isCompatible,
  required List<String> compared,
}) {
  final groups = <String, List<OcptAlertRow>>{};
  for (final row in rows) {
    final parts = key(row);
    if (parts.every((part) => part.isNotEmpty)) {
      groups.putIfAbsent(parts.join('|'), () => []).add(row);
    }
  }

  final alerts = <OcptConsistencyAlert>[];
  for (final group in groups.values) {
    group.sort((first, second) => _compareRows(first.row, second.row));
    final parent = List.generate(group.length, (index) => index);
    int find(int index) => parent[index] == index ? index : parent[index] = find(parent[index]);
    final isLinked = <int>{};
    for (var i = 0; i < group.length; i++) {
      for (var j = i + 1; j < group.length; j++) {
        if (group[i].creatorDeviceId.isNotEmpty &&
            group[j].creatorDeviceId.isNotEmpty &&
            group[i].creatorDeviceId != group[j].creatorDeviceId &&
            isCompatible(group[i], group[j])) {
          parent[find(i)] = find(j);
          isLinked
            ..add(i)
            ..add(j);
        }
      }
    }

    final components = <int, List<OcptAlertRow>>{};
    for (final index in isLinked) {
      components.putIfAbsent(find(index), () => []).add(group[index]);
    }
    for (final component in components.values) {
      alerts.add(_alert(rule, component, compared));
    }
  }

  return alerts;
}
