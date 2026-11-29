// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/types/ocpt_conflict_choice.dart';
import 'package:uuid/uuid.dart';

/// The namespace of the ids of the records that reopen a conflict.
const _ocptConflictRecordNamespace = '5d0c7a4e-91b3-4f68-a2e7-6c1f0b83d945';

/// What one person decided about a conflict, the one synchronised column that says how a conflict
/// stands.
///
/// A resolution is written **whole** into that single column, so two replicas never end up with
/// the columns of two different decisions mixed. It carries its own [id] and the ids of everything
/// it replaces ([ancestorIds]), which is what tells a decision made knowing another from one made
/// without: [ocptMergeConflictRecords] reads nothing else, so it needs no knowledge of what each
/// replica has seen.
class OcptConflictResolutionRecord extends Equatable {
  /// The id of this decision: unique, or derived from the decisions a reopening stands for.
  final String id;

  /// The id of the decision this one replaces, or null for the first decision about a conflict.
  final String? replacesId;

  /// The ids of every decision this one replaces, directly or not, in id order.
  final List<String> ancestorIds;

  /// What was decided.
  final OcptConflictChoice choice;

  /// The digest of the passage as the decision leaves it: two decisions with the same digest agree,
  /// whatever way they got there. Empty for a reopening.
  final String outcomeDigest;

  /// The passage the decision leaves in the text, as the person wrote it for an edit, empty
  /// otherwise.
  final String resolvedText;

  /// The device that decided, or the empty string for a reopening.
  final String deviceId;

  /// When it was decided, in milliseconds since the epoch (UTC), or 0 for a reopening.
  final int resolvedAtMs;

  /// For a reopening, the decisions that disagreed, one for each distinct outcome; empty otherwise.
  final List<OcptConflictResolutionRecord> alternatives;

  /// Tell whether this record closes the conflict.
  bool get isResolved => choice != OcptConflictChoice.reopened;

  /// Get when the decision was made.
  DateTime get resolvedAt => DateTime.fromMillisecondsSinceEpoch(resolvedAtMs, isUtc: true);

  /// Get the decisions this record stands for: itself, or the ones a reopening was made of.
  List<OcptConflictResolutionRecord> get leaves => isResolved ? [this] : alternatives;

  /// Class constructor
  const OcptConflictResolutionRecord({
    required this.id,
    required this.replacesId,
    required this.ancestorIds,
    required this.choice,
    required this.outcomeDigest,
    required this.resolvedText,
    required this.deviceId,
    required this.resolvedAtMs,
    this.alternatives = const [],
  });

  /// Create the first decision, or the one that replaces [replaces], made by [deviceId] at
  /// [resolvedAt].
  factory OcptConflictResolutionRecord.decide({
    required OcptConflictResolutionRecord? replaces,
    required OcptConflictChoice choice,
    required String outcomeDigest,
    required String resolvedText,
    required String deviceId,
    required DateTime resolvedAt,
  }) => OcptConflictResolutionRecord(
    id: const Uuid().v4(),
    replacesId: replaces?.id,
    ancestorIds: replaces == null ? const [] : ([...replaces.ancestorIds, replaces.id]..sort()),
    choice: choice,
    outcomeDigest: outcomeDigest,
    resolvedText: resolvedText,
    deviceId: deviceId,
    resolvedAtMs: resolvedAt.toUtc().millisecondsSinceEpoch,
  );

  /// Write this record as the text the column stores.
  String encode() => jsonEncode(_toMap());

  /// Get this record with [ancestors] as its ancestors.
  OcptConflictResolutionRecord _withAncestors(Iterable<String> ancestors) =>
      OcptConflictResolutionRecord(
        id: id,
        replacesId: replacesId,
        ancestorIds: (ancestors.toSet()..remove(id)).toList()..sort(),
        choice: choice,
        outcomeDigest: outcomeDigest,
        resolvedText: resolvedText,
        deviceId: deviceId,
        resolvedAtMs: resolvedAtMs,
        alternatives: alternatives,
      );

  /// Get this record as a JSON map.
  Map<String, Object?> _toMap() => {
    'id': id,
    'replacesId': replacesId,
    'ancestorIds': ancestorIds,
    'choice': choice.name,
    'outcomeDigest': outcomeDigest,
    'resolvedText': resolvedText,
    'deviceId': deviceId,
    'resolvedAtMs': resolvedAtMs,
    if (alternatives.isNotEmpty) 'alternatives': [for (final a in alternatives) a._toMap()],
  };

  /// Read a record from [json], or null when it is not one.
  static OcptConflictResolutionRecord? tryParse(String? json) {
    if (json == null || json.isEmpty) {
      return null;
    }

    Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException {
      decoded = null;
    }

    return decoded is Map<String, Object?> ? _fromMap(decoded) : null;
  }

  /// Read a record from [map], or null when a field is missing or of another type.
  static OcptConflictResolutionRecord? _fromMap(Map<String, Object?> map) {
    final id = map['id'];
    final ancestors = map['ancestorIds'];
    final choice = OcptConflictChoice.values.asNameMap()[map['choice']];
    final digest = map['outcomeDigest'];
    final text = map['resolvedText'];
    final device = map['deviceId'];
    final at = map['resolvedAtMs'];
    final alternatives = map['alternatives'] ?? const <Object?>[];
    if (id is! String ||
        ancestors is! List<Object?> ||
        choice == null ||
        digest is! String ||
        text is! String ||
        device is! String ||
        at is! int ||
        alternatives is! List<Object?>) {
      return null;
    }

    return OcptConflictResolutionRecord(
      id: id,
      replacesId: map['replacesId'] is String ? map['replacesId']! as String : null,
      ancestorIds: ancestors.whereType<String>().toList(),
      choice: choice,
      outcomeDigest: digest,
      resolvedText: text,
      deviceId: device,
      resolvedAtMs: at,
      alternatives: [
        for (final alternative in alternatives.whereType<Map<String, Object?>>())
          ?_fromMap(alternative),
      ],
    );
  }

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    id,
    replacesId,
    ancestorIds,
    choice,
    outcomeDigest,
    resolvedText,
    deviceId,
    resolvedAtMs,
    alternatives,
  ];
}

/// Get the one record two replicas that hold [first] and [second] of the same conflict must both
/// settle on, whichever of them they received first; either may be null (still open).
///
/// A pure function of the two records, commutative, associative and idempotent, so the replicas
/// converge without writing anything for each other:
///
/// - the same decision, or one that replaces the other (its id is among the other's ancestors),
///   leaves the later decision: **an informed decision wins**;
/// - decisions neither of which knew the other are compared by their outcome. Those that agree
///   count as one, the lowest id standing for them; when the outcomes differ, the conflict is
///   **open again**, as a reopening whose id derives from the decisions it stands for (so every
///   replica writes the same one) and which lists them.
///
/// There is never a conflict about a conflict: a reopening is an ordinary record, which the next
/// decision replaces like any other.
OcptConflictResolutionRecord? ocptMergeConflictRecords(
  OcptConflictResolutionRecord? first,
  OcptConflictResolutionRecord? second,
) {
  if (first == null) {
    return second;
  }
  if (second == null) {
    return first;
  }
  if (first.id == second.id) {
    return first._withAncestors({...first.ancestorIds, ...second.ancestorIds});
  }
  if (first.ancestorIds.contains(second.id)) {
    return first;
  }
  if (second.ancestorIds.contains(first.id)) {
    return second;
  }

  // What each record replaced, apart from the decisions a reopening was made of.
  final replaced = <String>{
    for (final record in [first, second])
      ...record.ancestorIds.where((id) => !record.leaves.any((leaf) => leaf.id == id)),
  };
  final standing = <String, OcptConflictResolutionRecord>{
    for (final leaf in [...first.leaves, ...second.leaves])
      if (!replaced.contains(leaf.id)) leaf.id: leaf,
  };
  final everyId = <String>{
    ...first.ancestorIds,
    ...second.ancestorIds,
    // A reopening is derived, never a decision somebody replaced: its id would make the result
    // depend on the order the decisions were met in.
    if (first.isResolved) first.id,
    if (second.isResolved) second.id,
    for (final leaf in [...first.leaves, ...second.leaves]) ...[leaf.id, ...leaf.ancestorIds],
  };

  // One decision for each distinct outcome, the lowest id standing for the ones that agree.
  final byOutcome = <String, OcptConflictResolutionRecord>{};
  for (final leaf in standing.values) {
    final current = byOutcome[leaf.outcomeDigest];
    if (current == null || leaf.id.compareTo(current.id) < 0) {
      byOutcome[leaf.outcomeDigest] = leaf;
    }
  }

  if (byOutcome.length == 1) {
    final only = byOutcome.values.single;

    return only._withAncestors(everyId);
  }

  final alternatives = byOutcome.values.toList()..sort((a, b) => a.id.compareTo(b.id));
  final ids = alternatives.map((alternative) => alternative.id).join(',');
  final reopened = OcptConflictResolutionRecord(
    id: const Uuid().v5(_ocptConflictRecordNamespace, 'reopened/$ids'),
    replacesId: null,
    ancestorIds: const [],
    choice: OcptConflictChoice.reopened,
    outcomeDigest: '',
    resolvedText: '',
    deviceId: '',
    resolvedAtMs: 0,
    alternatives: [for (final alternative in alternatives) alternative._withAncestors(const [])],
  );

  return reopened._withAncestors(everyId);
}
