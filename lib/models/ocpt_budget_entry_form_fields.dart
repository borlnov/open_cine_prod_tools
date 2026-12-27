// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_resource_form_fields.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_revenue_form_fields.dart';
import 'package:open_cine_prod_tools/models/ocpt_budget_share_form_fields.dart';
import 'package:open_cine_prod_tools/models/ocpt_owned_document.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_entry_nature.dart';

/// What `OcptBudgetEntryDialog` collected, handed back to the mode that opened it — one shape for
/// both creating and editing a `budget_entries` movement (`docs/architecture/budget.md`).
///
/// [isDebit] is the one field with no direct column mirror: the dialog shows a single [amountCents]
/// and a single direction choice rather than the entry's own two separate
/// `debitCents`/`creditCents` columns, so the mode reading this back writes [amountCents] onto
/// whichever of the two [isDebit] names and zero onto the other.
class OcptBudgetEntryFormFields extends Equatable {
  /// The date this movement is recorded under.
  final DateTime date;

  /// This entry's free-text wording, trimmed — the dialog's own only required field.
  final String label;

  /// The account this entry is priced against, or null meaning "no poste" — a real state an entry
  /// may carry on purpose (`OcptBudgetEntry.accountId`'s own doc comment), not an unfinished pick.
  final String? accountId;

  /// The financing resource this entry settles, or null meaning "no resource" — the normal case,
  /// read exactly the way [accountId]'s own null is.
  final String? resourceId;

  /// The taking this entry is the actual cash for, or null meaning "no taking" — the normal case,
  /// read exactly the way [resourceId]'s own null is. Set by the sharing view's own `Record a
  /// receipt` gesture, which pre-fills this dialog with the revenue already named, exactly as
  /// `OcptBudgetFinancing`'s own receipt gesture pre-fills [resourceId].
  final String? revenueId;

  /// The participant this entry actually pays, or null meaning "no participant" — mirrors
  /// [revenueId], set instead by the sharing view's own `Record a payout` gesture.
  final String? shareId;

  /// The commitment this entry pays down, or null meaning "no commitment" — read exactly the way
  /// [shareId]'s own null is. `budget_entries.commitmentId` mirrors `resourceId`/`revenueId`/
  /// `shareId` (`docs/architecture/budget.md`'s own "A commitment settles by naming the entry that
  /// paid it"): several entries may name the same commitment, and it is settled the moment their
  /// sum reaches its own amount, so this field is what lets a caller pay one down in instalments
  /// through the very same shape every other entry is written in.
  final String? commitmentId;

  /// The person this debit actually reimburses, or null meaning "no person" — read exactly the way
  /// [commitmentId]'s own null is. Names a défraiement debt rather than a financing resource, the
  /// distinction [OcptBudgetEntryNature.personReimbursement] itself argues.
  final String? personId;

  /// A taking to **create and then attach** this entry to, or null — the ordinary case.
  ///
  /// The one field here that names something that does not exist yet. Recording a festival prize
  /// used to mean leaving the journal for the sharing view, creating the taking there and coming
  /// back, because a taking could be named here but never minted; the dialog's own
  /// `New taking…` entry closes that, opening the very same `OcptBudgetRevenueDialog` the sharing
  /// view opens so nothing about a taking is stated in two places or two ways.
  ///
  /// **Never meaningful at the same time as [revenueId]**: the pick is one or the other, and the
  /// bloc creates this taking first and writes its fresh id where [revenueId] would have gone.
  final OcptBudgetRevenueFormFields? newRevenue;

  /// A financing resource to **create and then attach** this entry to, or null — mirrors
  /// [newRevenue] exactly, the same precedent followed for the capture wizard's own step 2 inline
  /// creation: never meaningful at the same time as [resourceId].
  final OcptBudgetResourceFormFields? newResource;

  /// A revenue-sharing participant to **create and then attach** this entry to, or null — mirrors
  /// [newRevenue]: never meaningful at the same time as [shareId].
  final OcptBudgetShareFormFields? newShare;

  /// Whether [amountCents] left the account (`true`) or came into it (`false`).
  final bool isDebit;

  /// The amount typed, in cents, exactly as typed — never negative, the direction living in
  /// [isDebit] rather than in this figure's own sign.
  final int amountCents;

  /// Whether [amountCents] already includes tax.
  final bool isTaxInclusive;

  /// The VAT rate this entry's figures carry, in basis points, or null.
  ///
  /// **Null means "inherit the project's own rate", whether the field was left empty or typed
  /// something that didn't parse.** Unlike the account inspector's own per-line override — where an
  /// empty submission must not be read as "inherit", since it rides a keystroke-by-keystroke
  /// autosave a stray backspace could trigger by accident — this dialog submits a whole entry at
  /// once, on one explicit `Save` action nobody reaches without meaning to: there is no accidental
  /// keystroke this reading could be mistaken for, so the dedicated `Inherit` gesture the line card
  /// needs has no reason to exist a second time here.
  final int? vatRateBasisPoints;

  /// The accounting reference the user just typed, or null — creating a new entry offers no such
  /// field at all (`OcptBudgetJournalService.createEntry` mints one), so this is only ever set when
  /// `OcptBudgetEntryDialog` was opened to edit an existing entry.
  final String? voucherNumber;

  /// The voucher file just picked through the native selector and read, to copy into the project
  /// for this entry once it is written — null while nothing new was picked this dialog session,
  /// which is **not** the same fact as [isReceiptDetached].
  ///
  /// Picked and read by the dialog itself, but only ever *written* by the bloc's own
  /// entry-writing handlers (`OcptBudgetJournalFormWrites.writeEntryReceiptChange`), in the same
  /// handler that creates or updates the entry — the dialog never touches `assets` or the disk
  /// itself, exactly as it never touches `budget_entries`.
  final OcptOwnedDocument? pickedReceipt;

  /// Whether the dialog's own `Detach` action was used on the voucher the entry had — the
  /// entry's current receipt, if it carries one, is to be dropped. **Never both this and
  /// [pickedReceipt] meaningful at once**: attaching a fresh file already replaces whatever was
  /// there, so a caller reads [pickedReceipt] first and only falls back to this flag once it is
  /// null.
  final bool isReceiptDetached;

  /// Class constructor
  const OcptBudgetEntryFormFields({
    required this.date,
    required this.label,
    required this.accountId,
    required this.resourceId,
    required this.revenueId,
    required this.shareId,
    this.commitmentId,
    this.personId,
    this.newRevenue,
    this.newResource,
    this.newShare,
    required this.isDebit,
    required this.amountCents,
    required this.isTaxInclusive,
    required this.vatRateBasisPoints,
    required this.voucherNumber,
    required this.pickedReceipt,
    required this.isReceiptDetached,
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() =>
      "OcptBudgetEntryFormFields(date: $date, label: $label, accountId: $accountId, "
      "isDebit: $isDebit, amountCents: $amountCents)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    date,
    label,
    accountId,
    resourceId,
    revenueId,
    shareId,
    commitmentId,
    personId,
    newRevenue,
    newResource,
    newShare,
    isDebit,
    amountCents,
    isTaxInclusive,
    vatRateBasisPoints,
    voucherNumber,
    pickedReceipt,
    isReceiptDetached,
  ];
}
