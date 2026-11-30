// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_decisions.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// What the people concerned may see of a conflict about a column, an edit that met a delete, or an
/// entry of the journal of what was overwritten automatically: the model of one row of
/// `sync_conflicts` that is not about a passage of a screenplay.
///
/// Values are the raw SQL cell values the column holds (an `int`, a `double`, a `String`, a
/// `Uint8List` or null), as the table stores them: a date is its text, an enum its name, a
/// reference the id it names. Nothing here is a user-visible word.
class OcptFieldConflict extends Equatable {
  /// The id of the conflict.
  final String id;

  /// What kind of disagreement it is: [OcptSyncConflictKind.fieldOverwritten],
  /// [OcptSyncConflictKind.editVersusDelete] or [OcptSyncConflictKind.fieldJournal].
  final OcptSyncConflictKind kind;

  /// The SQL name of the table of the row.
  final String tableName;

  /// The id of the row.
  final String rowId;

  /// The column, spelt as a stamp spells it, or the empty string for an edit meeting a delete.
  final String columnName;

  /// The mode the row is edited in, or null for a row nobody edits in a mode.
  final OcptWorkspaceMode? mode;

  /// The value that stayed, when the conflict was detected; null for an edit meeting a delete.
  final Object? winnerValue;

  /// The value that was set aside; null for an edit meeting a delete.
  final Object? loserValue;

  /// The columns the editor changed, by Dart column name, for an edit meeting a delete: what the
  /// deleted row holds of their edit. Empty otherwise.
  final Map<String, Object?> editedValues;

  /// The rows another person created or changed inside the deleted row, as `table/id` (sorted),
  /// for an edit meeting a delete that tells of work done inside it. Empty otherwise.
  final List<String> workRows;

  /// The value the column holds now: what is "in place", which a decision is compared with. Null
  /// for an edit meeting a delete.
  final Object? currentValue;

  /// Tell whether the row is deleted now.
  final bool isRowDeleted;

  /// The device that wrote the value in place, read from the column's own stamp, or the empty
  /// string when the column holds no stamp: a later write than the one the conflict is about has
  /// another author than [winnerDeviceId].
  final String currentDeviceId;

  /// The device whose write stayed (the one that deleted, for an edit meeting a delete).
  final String winnerDeviceId;

  /// The version the write that stayed was stamped with.
  final int winnerVersion;

  /// The device whose write was set aside (the one that edited, for an edit meeting a delete).
  final String loserDeviceId;

  /// The version the write set aside was stamped with.
  final int loserVersion;

  /// When the conflict was detected.
  final DateTime detectedAt;

  /// Every decision about the conflict, whichever way it ended.
  final List<OcptConflictDecision> decisions;

  /// Where the conflict stands, derived from [decisions].
  final OcptConflictVerdict verdict;

  /// Tell whether the conflict waits for a decision.
  bool get isOpen => verdict.isOpen;

  /// Tell whether this is an entry of the journal, which needs no decision to leave it.
  bool get isJournal => kind == OcptSyncConflictKind.fieldJournal;

  /// Tell whether this is an edit that met a delete.
  bool get isEditVersusDelete => kind == OcptSyncConflictKind.editVersusDelete;

  /// Class constructor
  const OcptFieldConflict({
    required this.id,
    required this.kind,
    required this.tableName,
    required this.rowId,
    required this.columnName,
    required this.mode,
    required this.winnerValue,
    required this.loserValue,
    required this.editedValues,
    this.workRows = const [],
    required this.currentValue,
    required this.isRowDeleted,
    this.currentDeviceId = '',
    required this.winnerDeviceId,
    required this.winnerVersion,
    required this.loserDeviceId,
    required this.loserVersion,
    required this.detectedAt,
    required this.decisions,
    required this.verdict,
  });

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    id,
    kind,
    tableName,
    rowId,
    columnName,
    mode,
    winnerValue,
    loserValue,
    editedValues,
    workRows,
    currentValue,
    isRowDeleted,
    currentDeviceId,
    winnerDeviceId,
    winnerVersion,
    loserDeviceId,
    loserVersion,
    detectedAt,
    decisions,
    verdict.phase,
  ];
}

/// The conflicts about columns and rows of a project, split as the screen shows them: the ones to
/// decide, and the journal of what was overwritten automatically.
class OcptFieldConflicts extends Equatable {
  /// The conflicts to decide (long texts, edits that met a delete), the open ones and those
  /// decided less than thirty days ago.
  final List<OcptFieldConflict> conflicts;

  /// The journal: the short values that were overwritten less than thirty days ago.
  final List<OcptFieldConflict> journal;

  /// Class constructor
  const OcptFieldConflicts({required this.conflicts, required this.journal});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [conflicts, journal];
}
