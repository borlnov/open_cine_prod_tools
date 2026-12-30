// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_mode.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// A row of a synchronised table, named by the SQL name of the table and the id of the row.
typedef OcptRowKey = (String table, String id);

/// What an alert of consistency says is wrong.
enum OcptConsistencyRule {
  /// Two people of one name that two devices added, and that no e-mail address or phone number
  /// tells apart.
  duplicatePerson,

  /// Two locations of one name that two devices added, and that no town tells apart.
  duplicateLocation,

  /// Two sets of one location and one name that two devices added.
  duplicateSet,

  /// Two elements of one category and one name that two devices added.
  duplicateElement,

  /// Two roles added by hand under one name by two devices.
  duplicateRole,

  /// A cash entry that is both a debit and a credit.
  entryDebitAndCredit,

  /// A window (an unavailability, an availability, an allowance, a task) that ends before it
  /// starts.
  windowEndsBeforeStart,

  /// A commitment that names a budget line of another poste than its own.
  commitmentLineInOtherPoste;

  /// Tell whether the rule looks for rows that may be one object made twice.
  bool get isDuplicate => switch (this) {
    duplicatePerson ||
    duplicateLocation ||
    duplicateSet ||
    duplicateElement ||
    duplicateRole => true,
    _ => false,
  };
}

/// One thing the rules of consistency found in a project that a merge can leave: a state read off
/// the rows, **computed and never stored**, and never counted with the conflicts.
///
/// **It knows no words**: it carries a rule and row keys, and the screen that shows it resolves the
/// names and the sentences. An alert never changes a row: the one thing a person may do with it
/// is dismiss it, and, for two hand-made roles, merge them.
class OcptConsistencyAlert extends Equatable {
  /// What is wrong.
  final OcptConsistencyRule rule;

  /// The rows the alert is about, sorted by table then id.
  final List<OcptRowKey> rows;

  /// The key a dismissal is recorded under: a digest of the rule, the rows and the values the rule
  /// compared, so that nothing of the project's data sits in it and the alert comes back when one
  /// of its rows changes.
  final String key;

  /// Get the production modes the alert is shown in: where its rows are edited.
  Set<OcptWorkspaceMode> get modes =>
      {for (final (table, _) in rows) ?ocptConflictModeOfTable(table)}
        ..remove(OcptWorkspaceMode.screenplay);

  /// Class constructor
  const OcptConsistencyAlert({required this.rule, required this.rows, required this.key});

  /// Get what tells two alerts apart: their key.
  @override
  List<Object?> get props => [rule, rows, key];
}
