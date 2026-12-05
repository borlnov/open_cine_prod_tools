// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_allowance.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_entry.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/ocpt_role.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_budget_covered_total.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_budget_reimbursements.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_logistics.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_logistics_allowance_defrayal_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_logistics_allowance_header_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_logistics_allowance_no_person_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_logistics_allowance_person_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_logistics_allowance_reimbursement_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_logistics_allowance_total_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_logistics_allowance_tree_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_logistics_metrics.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_logistics_table_pane.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_scroll_target.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_horizontal_scroll_view.dart';

/// The right column: the heading band with its caption, then the defrayal tree — its own creation
/// gesture removed, every defrayal now typed through the capture wizard's own `defrayPerson`
/// gesture instead.
///
/// **A tree grouped by person, mirroring `OcptBudgetFinancing`'s own resources tree exactly**: a
/// person group row carries the logistics's own running account for them — `ADVANCED`,
/// `REIMBURSED`, `OWED` — mirroring the resources tree's `Promis`/`Rentré`/`Reste à venir`,
/// expanding onto their own defrayals then their own reimbursements. See the class doc comment
/// above for the money rules and [_rowsOf] for how the tree is flattened.
class OcptBudgetLogisticsAllowanceColumn extends StatelessWidget {
  /// See [OcptBudgetLogistics.allowances].
  final List<OcptBudgetAllowance> allowances;

  /// See [OcptBudgetLogistics.entries].
  final List<OcptBudgetEntry> entries;

  /// See [OcptBudgetLogistics.reimbursedByPersonId].
  final Map<String, OcptBudgetCoveredTotal> reimbursedByPersonId;

  /// See [OcptBudgetLogistics.defaultVatRateBasisPoints].
  final int? defaultVatRateBasisPoints;

  /// See [OcptBudgetLogistics.roles].
  final List<OcptRole> roles;

  /// See [OcptBudgetLogistics.people].
  final List<OcptPerson> people;

  /// See [OcptBudgetLogistics.currencyCode].
  final String currencyCode;

  /// See [OcptBudgetLogistics.isReadOnly].
  final bool isReadOnly;

  /// See [OcptBudgetLogistics.expandedNodeIds].
  final Set<String> expandedNodeIds;

  /// See [OcptBudgetLogistics.onNodeExpansionToggled].
  final ValueChanged<String> onNodeExpansionToggled;

  /// See [OcptBudgetLogistics.onPersonOpenRequested].
  final ValueChanged<String> onPersonOpenRequested;

  /// Called with a defrayal's id to edit it, or null while editing is withheld — see
  /// [OcptBudgetLogistics.onAllowanceEditRequested].
  final ValueChanged<String>? onEditRequested;

  /// Called with a defrayal's id to delete it, or null while deleting is withheld — see
  /// [OcptBudgetLogistics.onAllowanceDeletionRequested].
  final ValueChanged<String>? onDeletionRequested;

  /// Called with a person's id to reimburse them, or null while reimbursing is withheld — see
  /// [OcptBudgetLogistics.onPersonReimburseRequested].
  final ValueChanged<String>? onReimburseRequested;

  /// The height the table card is drawn at, or null while the panes sit side by side and the card
  /// takes whatever height the heading band leaves it — see
  /// [ocptBudgetLogisticsStackedMinRowCount].
  final double? tableHeight;

  /// Get [people], keyed by their own id.
  Map<String, OcptPerson> get _personById => {for (final person in people) person.id: person};

  /// Get [roles], keyed by the person each one is played by — a role naming no person carries no
  /// key.
  Map<String, OcptRole> get _roleByPersonId => {
    for (final role in roles)
      if (role.personId != null) role.personId!: role,
  };

  /// Class constructor
  const OcptBudgetLogisticsAllowanceColumn({
    super.key,
    required this.allowances,
    required this.entries,
    required this.reimbursedByPersonId,
    required this.defaultVatRateBasisPoints,
    required this.roles,
    required this.people,
    required this.currencyCode,
    required this.isReadOnly,
    required this.expandedNodeIds,
    required this.tableHeight,
    required this.onNodeExpansionToggled,
    required this.onPersonOpenRequested,
    required this.onEditRequested,
    required this.onDeletionRequested,
    required this.onReimburseRequested,
  });

  /// Build the budget logistics allowance column as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final rows = _rowsOf();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      // Stated by its own rows once it is stacked — see the catering column's own reading.
      mainAxisSize: tableHeight == null ? MainAxisSize.max : MainAxisSize.min,
      children: [
        Text(tr.budgetLogisticsAllowancesSectionTitle, style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Text(
          tr.budgetLogisticsAllowancesHint,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        OcptBudgetLogisticsTablePane(
          height: tableHeight,
          child: Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: allowances.isEmpty
                  ? Center(
                      child: Text(
                        tr.budgetLogisticsAllowancesEmptyHint,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) => OcptHorizontalScrollView(
                        child: SizedBox(
                          width: math.max(
                            constraints.maxWidth,
                            ocptBudgetLogisticsAllowanceMinTableWidth,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const OcptBudgetLogisticsAllowanceHeaderRow(),
                              const Divider(height: 1),
                              Expanded(
                                child: OcptRevealScrollTarget(
                                  indexOf: (tableName, rowId) {
                                    final index = rows.indexWhere(
                                      (row) => switch (row) {
                                        OcptBudgetLogisticsAllowanceNoPersonGroupRow() =>
                                          tableName == 'budget_allowances' &&
                                              row.allowance.id == rowId,
                                        OcptBudgetLogisticsAllowanceDefrayalSubRow() =>
                                          tableName == 'budget_allowances' &&
                                              row.allowance.id == rowId,
                                        OcptBudgetLogisticsAllowanceReimbursementSubRow() =>
                                          tableName == 'budget_entries' && row.entry.id == rowId,
                                        OcptBudgetLogisticsAllowancePersonGroupRow() => false,
                                      },
                                    );

                                    return index < 0 ? null : index;
                                  },
                                  builder: (context, controller) => ListView.builder(
                                    controller: controller,
                                    itemCount: rows.length,
                                    itemBuilder: (context, index) =>
                                        _OcptLogisticsAllowanceRowEntry(
                                          column: this,
                                          row: rows[index],
                                        ),
                                  ),
                                ),
                              ),
                              const Divider(height: 1),
                              OcptBudgetLogisticsAllowanceTotalRow(
                                allowances: allowances,
                                entries: entries,
                                defaultVatRateBasisPoints: defaultVatRateBasisPoints,
                                currencyCode: currencyCode,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  /// Get the whole tree, flattened top to bottom into one list — mirrors
  /// `OcptBudgetFinancing._rowsOf`'s own reading exactly: a person group row draws whenever a
  /// live defrayal or a live reimbursement names them, its own sub-rows draw only while their own
  /// id sits in [expandedNodeIds]. A defrayal naming nobody draws as its own group of one, in the
  /// list's own `sortKey` order, right where [allowances] would have put it — see
  /// `OcptBudgetLogisticsAllowanceNoPersonGroupRow`'s own doc comment.
  ///
  /// **A person is named twice over: by their own defrayals and by their own reimbursements**, and
  /// either alone is enough to draw their group — a person reimbursed against a défraiement since
  /// deleted still has a running account worth reading. Every person a live defrayal names is added
  /// first, in [allowances]' own order; a person reimbursed but never defrayed is appended after,
  /// in [entries]' own order, since nothing in [allowances] ever named them.
  List<OcptBudgetLogisticsAllowanceTreeRow> _rowsOf() {
    final rows = <OcptBudgetLogisticsAllowanceTreeRow>[];
    final seenPersonIds = <String>{};

    void addPersonGroup(String personId) {
      if (!seenPersonIds.add(personId)) {
        return;
      }

      final advancedCents = ocptBudgetPersonAdvancedCents(personId, allowances);
      final reimbursedCents = ocptBudgetPersonReimbursedCentsOf(
        personId,
        entries,
        projectVatRateBasisPoints: defaultVatRateBasisPoints,
      ).amountCents;
      final isExpanded = expandedNodeIds.contains(personId);

      rows.add(
        OcptBudgetLogisticsAllowancePersonGroupRow(
          personId: personId,
          person: _personById[personId],
          role: _roleByPersonId[personId],
          advancedCents: advancedCents,
          reimbursedCents: reimbursedCents,
          outstandingCents: ocptBudgetPersonOutstandingCents(
            advancedCents: advancedCents,
            reimbursedCents: reimbursedCents,
          ),
          isExpanded: isExpanded,
        ),
      );
      if (!isExpanded) {
        return;
      }

      for (final allowance in allowances) {
        if (allowance.personId == personId) {
          rows.add(OcptBudgetLogisticsAllowanceDefrayalSubRow(allowance: allowance));
        }
      }
      for (final entry in entries) {
        if (entry.personId == personId) {
          rows.add(OcptBudgetLogisticsAllowanceReimbursementSubRow(entry: entry));
        }
      }
    }

    for (final allowance in allowances) {
      final personId = allowance.personId;
      if (personId == null) {
        rows.add(OcptBudgetLogisticsAllowanceNoPersonGroupRow(allowance: allowance));
        continue;
      }

      addPersonGroup(personId);
    }
    for (final entry in entries) {
      final personId = entry.personId;
      if (personId != null) {
        addPersonGroup(personId);
      }
    }

    return rows;
  }
}

/// One flattened row of the allowance table, drawn as the widget its kind calls for.
class _OcptLogisticsAllowanceRowEntry extends StatelessWidget {
  /// The allowance column whose callbacks the row is wired to.
  final OcptBudgetLogisticsAllowanceColumn column;

  /// The row to draw.
  final OcptBudgetLogisticsAllowanceTreeRow row;

  /// Class constructor
  const _OcptLogisticsAllowanceRowEntry({required this.column, required this.row});

  /// Build the logistics allowance row entry as the row its kind calls for.
  @override
  Widget build(BuildContext context) {
    final row = this.row;

    return switch (row) {
      OcptBudgetLogisticsAllowancePersonGroupRow() => OcptBudgetLogisticsAllowancePersonRow(
        person: row.person,
        role: row.role,
        advancedCents: row.advancedCents,
        reimbursedCents: row.reimbursedCents,
        outstandingCents: row.outstandingCents,
        currencyCode: column.currencyCode,
        isExpanded: row.isExpanded,
        onTwistyTap: () => column.onNodeExpansionToggled(row.personId),
        // Navigation, not a write: never withheld under a read-only table — mirrors the very same
        // reading this menu entry already followed on the flat table.
        onPersonOpenRequested: () => column.onPersonOpenRequested(row.personId),
        onReimburseRequested: column.isReadOnly || column.onReimburseRequested == null
            ? null
            : () => column.onReimburseRequested?.call(row.personId),
      ),
      OcptBudgetLogisticsAllowanceNoPersonGroupRow() => OcptBudgetLogisticsAllowanceNoPersonRow(
        allowance: row.allowance,
        currencyCode: column.currencyCode,
        onTap: column.isReadOnly || column.onEditRequested == null
            ? null
            : () => column.onEditRequested?.call(row.allowance.id),
        onDeletionRequested: column.isReadOnly || column.onDeletionRequested == null
            ? null
            : () => column.onDeletionRequested?.call(row.allowance.id),
      ),
      OcptBudgetLogisticsAllowanceDefrayalSubRow() => OcptBudgetLogisticsAllowanceDefrayalRow(
        allowance: row.allowance,
        currencyCode: column.currencyCode,
        onTap: column.isReadOnly || column.onEditRequested == null
            ? null
            : () => column.onEditRequested?.call(row.allowance.id),
        onPersonOpenRequested: () => column.onPersonOpenRequested(row.allowance.personId!),
        onDeletionRequested: column.isReadOnly || column.onDeletionRequested == null
            ? null
            : () => column.onDeletionRequested?.call(row.allowance.id),
      ),
      OcptBudgetLogisticsAllowanceReimbursementSubRow() =>
        OcptBudgetLogisticsAllowanceReimbursementRow(
          entry: row.entry,
          defaultVatRateBasisPoints: column.defaultVatRateBasisPoints,
          currencyCode: column.currencyCode,
        ),
    };
  }
}
