// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_cost_amount.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_entry_tax_basis_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_person_sheet_date_field.dart';

/// `Date`, `Montant` and `Base` on one row.
class OcptBudgetEntryDateAmountBasisRow extends StatelessWidget {
  /// The date currently picked.
  final DateTime date;

  /// Called with the date just picked, or null when it was cleared.
  final ValueChanged<DateTime?> onDateChanged;

  /// The controller of the amount field.
  final TextEditingController amountController;

  /// Called on every keystroke in the amount field.
  final VoidCallback onAmountChanged;

  /// The currency symbol drawn after the amount.
  final String currencySymbol;

  /// Whether the amount currently picked includes tax.
  final bool isTaxInclusive;

  /// Called with the tax basis just picked.
  final ValueChanged<bool> onTaxBasisChanged;

  /// Class constructor
  const OcptBudgetEntryDateAmountBasisRow({
    super.key,
    required this.date,
    required this.onDateChanged,
    required this.amountController,
    required this.onAmountChanged,
    required this.currencySymbol,
    required this.isTaxInclusive,
    required this.onTaxBasisChanged,
  });

  /// Build the budget entry date amount basis row as a [Row]; on a phone, where the three do not
  /// fit side by side, one above the other.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final isPhone = ocptIsPhoneWidth(MediaQuery.sizeOf(context).width);
    final date = OcptPersonSheetDateField(
      label: tr.budgetEntryDialogDateFieldLabel,
      value: this.date,
      onChanged: onDateChanged,
    );
    // `Amount`'s own label sits above the field, dense, exactly as `Date` and `Base` carry
    // theirs — a `labelText` inside the decoration would float the label into the box and drop
    // the field lower than its `CrossAxisAlignment.start` siblings.
    final amount = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr.budgetEntryDialogAmountFieldLabel.toUpperCase(),
          style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        TextFormField(
          key: const Key("ocptBudgetEntryWizardAmountField"),
          controller: amountController,
          decoration: InputDecoration(isDense: true, suffixText: currencySymbol),
          validator: (value) =>
              ocptCostCentsOf(value ?? "") == null ? tr.budgetEntryDialogAmountInvalidError : null,
          onChanged: (_) => onAmountChanged(),
        ),
      ],
    );
    final basis = OcptBudgetEntryTaxBasisField(
      isTaxInclusive: isTaxInclusive,
      onChanged: onTaxBasisChanged,
    );
    if (isPhone) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [date, amount, basis],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: date),
        const SizedBox(width: 12),
        Expanded(child: amount),
        const SizedBox(width: 12),
        basis,
      ],
    );
  }
}
