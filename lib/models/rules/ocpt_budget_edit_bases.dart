// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_budget_allowance.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_commitment.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_entry.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_resource.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_revenue.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_share.dart';

// The columns a budget dialog started from, by Dart column name, in the form the project's rows
// give them (`toJson`): what `OcptRowStampService.writeAndStamp` compares a save with.
//
// A dialog is opened on a snapshot of a row and writes every field it holds when it is
// confirmed; with these as its bases, only the columns its person changed are written, and a
// value another replica wrote meanwhile in a column left alone stays.

/// Get the columns the financing resource dialog started from, when opened on [resource].
Map<String, Object?> ocptBudgetResourceBases(OcptBudgetResource resource) => {
  'groupKind': resource.groupKind,
  'personId': resource.personId,
  'label': resource.label,
  'amountCents': resource.amountCents,
  'status': resource.status,
  'isReimbursable': resource.isReimbursable,
  'notes': resource.notes,
};

/// Get the columns the defrayal dialog started from, when opened on [allowance].
Map<String, Object?> ocptBudgetAllowanceBases(OcptBudgetAllowance allowance) => {
  'personId': allowance.personId,
  'kind': allowance.kind,
  'label': allowance.label,
  'date': allowance.date?.millisecondsSinceEpoch,
  'endDate': allowance.endDate?.millisecondsSinceEpoch,
  'quantityMilli': allowance.quantityMilli,
  'unitAmountMilliCents': allowance.unitAmountMilliCents,
  'notes': allowance.notes,
};

/// Get the columns the revenue dialog started from, when opened on [revenue].
Map<String, Object?> ocptBudgetRevenueBases(OcptBudgetRevenue revenue) => {
  'date': revenue.date.millisecondsSinceEpoch,
  'label': revenue.label,
  'amountCents': revenue.amountCents,
  'status': revenue.status,
  'notes': revenue.notes,
};

/// Get the columns the share dialog started from, when opened on [share].
Map<String, Object?> ocptBudgetShareBases(OcptBudgetShare share) => {
  'personId': share.personId,
  'label': share.label,
  'sharePermille': share.sharePermille,
  'reinvestPermille': share.reinvestPermille,
  'notes': share.notes,
};

/// Get the columns the cash journal entry dialog started from, when opened on [entry].
Map<String, Object?> ocptBudgetEntryBases(OcptBudgetEntry entry) => {
  'date': entry.date.millisecondsSinceEpoch,
  'label': entry.label,
  'accountId': entry.accountId,
  'debitCents': entry.debitCents,
  'creditCents': entry.creditCents,
  'isTaxInclusive': entry.isTaxInclusive,
  'vatRateBasisPoints': entry.vatRateBasisPoints,
  'voucherNumber': entry.voucherNumber,
  'resourceId': entry.resourceId,
  'revenueId': entry.revenueId,
  'shareId': entry.shareId,
  'commitmentId': entry.commitmentId,
  'personId': entry.personId,
};

/// Get the columns the commitment dialog started from, when opened on [commitment].
Map<String, Object?> ocptBudgetCommitmentBases(OcptBudgetCommitment commitment) => {
  'dueDate': commitment.dueDate?.millisecondsSinceEpoch,
  'label': commitment.label,
  'accountId': commitment.accountId,
  'amountCents': commitment.amount.amountCents,
  'isTaxInclusive': commitment.amount.isTaxInclusive,
  'vatRateBasisPoints': commitment.amount.vatRateBasisPoints,
  'status': commitment.status,
  'lineId': commitment.lineId,
};
