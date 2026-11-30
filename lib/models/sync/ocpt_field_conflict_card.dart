// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_decisions.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// One version of a value a card offers: who wrote it, when, and what it is.
class OcptFieldVersion extends Equatable {
  /// The id of the conflict row the version comes from.
  final String conflictId;

  /// The id of the decision whose outcome the version is, when the conflict was reopened; null for
  /// the value a write set aside.
  final String? decisionId;

  /// The raw SQL cell value of the version.
  final Object? value;

  /// The device that wrote the version.
  final String deviceId;

  /// When it was written (or decided, for the outcome of a decision).
  final DateTime at;

  /// Class constructor
  const OcptFieldVersion({
    required this.conflictId,
    required this.value,
    required this.deviceId,
    required this.at,
    this.decisionId,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [conflictId, decisionId, value, deviceId, at];
}

/// What a person decides on, or reads of a decision, for one value of one object: the card of a
/// long text two replicas wrote apart, or of an edit that met a delete.
///
/// A chain of merges can leave several `sync_conflicts` rows for the same column of the same row
/// (the value that lost at each step); they are one card, whose [others] list the values still
/// open, newest first, and whose actions write a decision for every row that is open.
class OcptFieldConflictCard extends Equatable {
  /// Every conflict row of the card, the newest first.
  final List<OcptFieldConflict> conflicts;

  /// The values that could replace the one in place, the newest first: the value that lost at
  /// each open row, or, once decisions disagreed, the outcomes of those decisions that are not in
  /// place.
  final List<OcptFieldVersion> others;

  /// Get the newest conflict row, which names the card.
  OcptFieldConflict get head => conflicts.first;

  /// Get the id of the card: the id of its newest row.
  String get id => head.id;

  /// Tell whether [other] is the same card as this one read again: about the same column of the
  /// same object, whatever rows joined it since (its [id] then changed).
  bool isSameCardAs(OcptFieldConflictCard other) =>
      tableName == other.tableName &&
      rowId == other.rowId &&
      columnName == other.columnName &&
      head.kind == other.head.kind;

  /// Get the SQL name of the table of the object.
  String get tableName => head.tableName;

  /// Get the id of the object.
  String get rowId => head.rowId;

  /// Get the column, spelt as a stamp spells it, or the empty string for an edit meeting a delete.
  String get columnName => head.columnName;

  /// Get the mode the object is edited in, or null when it has none.
  OcptWorkspaceMode? get mode => head.mode;

  /// Get what kind of disagreement the card is about.
  OcptSyncConflictKind get kind => head.kind;

  /// Tell whether the card is an edit that met a delete.
  bool get isEditVersusDelete => head.isEditVersusDelete;

  /// Get the rows that wait for a decision, the newest first.
  List<OcptFieldConflict> get openRows => [
    for (final row in conflicts)
      if (row.isOpen) row,
  ];

  /// Tell whether the card waits for a decision.
  bool get isOpen => conflicts.any((row) => row.isOpen);

  /// Tell whether decisions made apart disagree about the card, which is open again.
  bool get isReopened => openRows.any((row) => row.verdict.phase == OcptConflictPhase.reopened);

  /// Tell whether the card says which version is in place: false once decisions disagreed and
  /// none of what they chose is in place, where nothing is "kept".
  bool get isPresentKnown =>
      !isReopened ||
      openRows.any(
        (row) => row.verdict.phase == OcptConflictPhase.reopened && row.verdict.located != null,
      );

  /// Get the value in place now.
  Object? get currentValue => head.currentValue;

  /// Get the version that stays: the value in place.
  OcptFieldVersion get kept => OcptFieldVersion(
    conflictId: head.id,
    value: head.currentValue,
    deviceId: head.currentDeviceId.isEmpty ? head.winnerDeviceId : head.currentDeviceId,
    at: head.detectedAt,
  );

  /// Get the decision that settled the card last, or null while nobody decided.
  OcptConflictDecision? get lastDecision {
    OcptConflictDecision? last;
    for (final row in conflicts) {
      final pool = row.verdict.standing.isNotEmpty ? row.verdict.standing : row.decisions;
      for (final decision in pool) {
        if (last == null || decision.decidedAtMs > last.decidedAtMs) {
          last = decision;
        }
      }
    }

    return last;
  }

  /// Class constructor
  const OcptFieldConflictCard({required this.conflicts, required this.others});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [conflicts, others];
}
