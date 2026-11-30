// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict_card.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// What kind of object the budget selects to bring an object a conflict is about into view.
enum OcptBudgetObjectKind {
  /// A poste of the quote (an account).
  account,

  /// A line of the quote.
  line,

  /// A commitment.
  commitment,

  /// A journal entry.
  entry,

  /// A financing resource.
  resource,

  /// A taking.
  revenue,

  /// A share of the revenue sharing.
  share,

  /// An allowance or a mileage rate, which the logistics page shows without selecting anything.
  logistics,
}

/// What the budget selects for an object a conflict is about.
class OcptBudgetObjectTarget extends Equatable {
  /// The kind of object to select.
  final OcptBudgetObjectKind kind;

  /// The id of the object to select.
  final String id;

  /// Class constructor
  const OcptBudgetObjectTarget({required this.kind, required this.id});

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [kind, id];
}

/// Get what the budget selects for the object [request] names: the nearest live object the budget
/// can select (a deleted line brings up its poste), or null when there is none.
OcptBudgetObjectTarget? ocptBudgetObjectTargetOf(OcptConflictGoToRequest request) {
  for (final step in request.liveStepsInnermostFirst) {
    final kind = switch (step.tableName) {
      'budget_postes' => OcptBudgetObjectKind.account,
      'budget_lines' => OcptBudgetObjectKind.line,
      'budget_commitments' => OcptBudgetObjectKind.commitment,
      'budget_entries' => OcptBudgetObjectKind.entry,
      'budget_resources' => OcptBudgetObjectKind.resource,
      'budget_revenues' => OcptBudgetObjectKind.revenue,
      'budget_shares' => OcptBudgetObjectKind.share,
      'budget_allowances' || 'budget_mileage_rates' => OcptBudgetObjectKind.logistics,
      _ => null,
    };
    if (kind != null) {
      return OcptBudgetObjectTarget(kind: kind, id: step.rowId);
    }
  }

  return null;
}

/// The view of the budget that shows the objects of each table, by SQL name.
const _ocptBudgetViewByTable = <String, OcptBudgetView>{
  'budget_postes': OcptBudgetView.expenses,
  'budget_lines': OcptBudgetView.expenses,
  'budget_commitments': OcptBudgetView.expenses,
  'budget_entries': OcptBudgetView.expenses,
  'budget_resources': OcptBudgetView.resources,
  'budget_revenues': OcptBudgetView.resources,
  'budget_shares': OcptBudgetView.tools,
  'budget_allowances': OcptBudgetView.tools,
  'budget_mileage_rates': OcptBudgetView.tools,
};

/// Get the views of the budget that hold an object with an open conflict among [cards]: what a dot
/// on a tab of the view switch says. A document shows in the view of the object it belongs to,
/// which [places] (where the objects stand) says.
Set<OcptBudgetView> ocptBudgetViewsInConflict(
  Iterable<OcptFieldConflictCard> cards, [
  Map<String, OcptObjectPlace> places = const {},
]) => {
  for (final card in cards)
    if (card.isOpen && card.mode == OcptWorkspaceMode.budget)
      ?_ocptBudgetViewByTable[_ocptBudgetOwnerTableOf(card, places)],
};

/// Get the table whose view shows [card]'s object: the table of the object, or the one of the
/// object a document belongs to.
String _ocptBudgetOwnerTableOf(OcptFieldConflictCard card, Map<String, OcptObjectPlace> places) {
  if (card.tableName != 'assets') {
    return card.tableName;
  }

  final steps = places[ocptPlaceKey(card.tableName, card.rowId)]?.steps ?? const <OcptPlaceStep>[];

  return steps.length > 1 ? steps[steps.length - 2].tableName : card.tableName;
}
