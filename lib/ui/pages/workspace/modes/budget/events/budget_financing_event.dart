// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:open_cine_prod_tools/models/ocpt_budget_allowance_form_fields.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_resource_form_fields.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_budget_provision_entry.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/events/budget_base_event.dart';

/// The events of the budget mode about the financing plan and the logistics: resources, defrayals
/// and provisioning.
sealed class OcptBudgetFinancingEvent extends OcptBudgetEvent {
  /// Class constructor
  const OcptBudgetFinancingEvent();
}

/// Create a new defrayal from [fields], dispatched by the mode once `OcptBudgetAllowanceDialog`
/// returned a result for a fresh one — mirrors `OcptBudgetResourceCreationConfirmedEvent`.
class OcptBudgetAllowanceCreationConfirmedEvent extends OcptBudgetFinancingEvent {
  /// Every field the dialog collected.
  final OcptBudgetAllowanceFormFields fields;

  /// Completed with whether the creation answered ok, once the handler is done: what lets a dialog
  /// stay open on what was typed when it did not. Null when nobody waits for the answer.
  final Completer<bool>? saved;

  /// Class constructor
  const OcptBudgetAllowanceCreationConfirmedEvent({required this.fields, this.saved});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, fields];
}

/// Write [fields] onto defrayal [allowanceId], dispatched by the mode once
/// `OcptBudgetAllowanceDialog` returned a result for an existing one it was opened to edit.
class OcptBudgetAllowanceUpdateConfirmedEvent extends OcptBudgetFinancingEvent {
  /// The id of the defrayal being edited.
  final String allowanceId;

  /// Every field the dialog collected.
  final OcptBudgetAllowanceFormFields fields;

  /// The columns the dialog started from, by Dart column name: what lets a save change only what
  /// its person changed.
  final Map<String, Object?> bases;

  /// Completed with whether the write answered ok, once the handler is done: what lets the dialog
  /// stay open on what was typed when it did not. Null when nobody waits for the answer.
  final Completer<bool>? saved;

  /// Class constructor
  const OcptBudgetAllowanceUpdateConfirmedEvent({
    required this.allowanceId,
    required this.fields,
    this.bases = const {},
    this.saved,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, bases, allowanceId, fields];
}

/// Delete defrayal [allowanceId] for good, dispatched by the mode once its own `OcptConfirmDialog`
/// has already been answered.
class OcptBudgetAllowanceDeletionConfirmedEvent extends OcptBudgetFinancingEvent {
  /// The id of the defrayal to delete.
  final String allowanceId;

  /// Class constructor
  const OcptBudgetAllowanceDeletionConfirmedEvent({required this.allowanceId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, allowanceId];
}

/// Carry out [entries] against account [accountId], dispatched by the mode once its own
/// `OcptConfirmDialog` has put the plan's own counts in front of the user and they agreed.
///
/// **The plan travels with the event rather than being recomputed here**, and deliberately: it is
/// what the user was shown and said yes to, and a plan recomputed after the fact could differ from
/// the one they agreed to. Its wordings are resolved by the mode, no bloc of this app ever seeing a
/// `Tr`.
class OcptBudgetProvisionConfirmedEvent extends OcptBudgetFinancingEvent {
  /// The account the lines are written onto.
  final String accountId;

  /// Everything the provisioning would do, exactly as the user was shown it.
  final List<OcptBudgetProvisionEntry> entries;

  /// Class constructor
  const OcptBudgetProvisionConfirmedEvent({required this.accountId, required this.entries});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, accountId, entries];
}

/// Create a new financing resource from [fields], dispatched by the mode once
/// `OcptBudgetResourceDialog` returned a result for a fresh resource — mirrors
/// `OcptBudgetCommitmentCreationConfirmedEvent`'s own "written the moment it is dispatched"
/// reading.
class OcptBudgetResourceCreationConfirmedEvent extends OcptBudgetFinancingEvent {
  /// Every field the dialog collected.
  final OcptBudgetResourceFormFields fields;

  /// Completed with whether the creation answered ok, once the handler is done: what lets a dialog
  /// stay open on what was typed when it did not. Null when nobody waits for the answer.
  final Completer<bool>? saved;

  /// Class constructor
  const OcptBudgetResourceCreationConfirmedEvent({required this.fields, this.saved});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, fields];
}

/// Write [fields] onto resource [resourceId], dispatched by the mode once
/// `OcptBudgetResourceDialog` returned a result for an existing resource it was opened to edit.
class OcptBudgetResourceUpdateConfirmedEvent extends OcptBudgetFinancingEvent {
  /// The id of the resource being edited.
  final String resourceId;

  /// Every field the dialog collected.
  final OcptBudgetResourceFormFields fields;

  /// The columns the dialog started from, by Dart column name: what lets a save change only what
  /// its person changed.
  final Map<String, Object?> bases;

  /// Completed with whether the write answered ok, once the handler is done: what lets the dialog
  /// stay open on what was typed when it did not. Null when nobody waits for the answer.
  final Completer<bool>? saved;

  /// Class constructor
  const OcptBudgetResourceUpdateConfirmedEvent({
    required this.resourceId,
    required this.fields,
    this.bases = const {},
    this.saved,
  });

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, bases, resourceId, fields];
}

/// Delete financing resource [resourceId] for good, dispatched by the mode once its own
/// `OcptConfirmDialog` has already been answered — mirrors
/// `OcptBudgetCommitmentDeletionConfirmedEvent`.
class OcptBudgetResourceDeletionConfirmedEvent extends OcptBudgetFinancingEvent {
  /// The id of the resource to delete.
  final String resourceId;

  /// Class constructor
  const OcptBudgetResourceDeletionConfirmedEvent({required this.resourceId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, resourceId];
}
