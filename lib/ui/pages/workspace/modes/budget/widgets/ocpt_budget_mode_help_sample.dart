// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_account.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_line.dart';
import 'package:open_cine_prod_tools/models/ocpt_money.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_budget_covered_total.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_budget_resources_coverage.dart';

/// The currency of the amounts drawn in the budget help.
const String ocptBudgetModeHelpCurrency = 'EUR';

/// The amount, in cents, the sample poste is quoted.
const int ocptBudgetModeHelpQuotedCents = 800000;

/// The amount, in cents, the sample poste has paid.
const int ocptBudgetModeHelpPaidCents = 250000;

/// The amount, in cents, the sample poste has committed and not yet paid.
const int ocptBudgetModeHelpCommittedCents = 300000;

/// Build the sample poste of the budget help: one quote line, named in the language of [tr].
OcptBudgetAccount ocptBudgetModeHelpAccount(Tr tr) => OcptBudgetAccount(
  id: 'help-account',
  code: '6',
  label: tr.budgetModeHelpSampleAccount,
  simpleLabel: null,
  sortKey: 'a',
  estimateToCompleteCents: null,
  lines: const [
    OcptBudgetLine(
      id: 'help-line',
      accountId: 'help-account',
      label: '',
      quantityMilli: 1000,
      unit: '',
      unitPrice: OcptMoney(
        amountCents: ocptBudgetModeHelpQuotedCents,
        isTaxInclusive: true,
        vatRateBasisPoints: null,
      ),
      elementId: null,
      inKindResourceId: null,
      provisionKey: null,
      provisionDigest: null,
      notes: '',
      sortKey: 'a',
    ),
  ],
);

/// The coverage the gauge of the resources draws: a quote partly received and partly
/// promised, with something still missing.
const OcptBudgetResourcesCoverage ocptBudgetModeHelpCoverage = OcptBudgetResourcesCoverage(
  needs: OcptBudgetCoveredTotal(amountCents: 1000000, coveredLineCount: 1, lineCount: 1),
  received: OcptBudgetCoveredTotal(amountCents: 300000, coveredLineCount: 1, lineCount: 1),
  promisedCents: 450000,
  missingCents: 250000,
);
