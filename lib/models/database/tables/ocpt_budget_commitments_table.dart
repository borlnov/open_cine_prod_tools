// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_budget_commitment_status_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_day_converter.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_budget_accounts_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_budget_lines_table.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_commitment_status.dart';

/// Money committed to an account but not yet paid: a quote accepted, a contract signed, an invoice
/// received or a spend declared — [OcptBudgetCommitmentStatus] — that has not yet become a
/// `budget_entries` row.
///
/// Carries the same money triple `OcptBudgetLinesTable` and `OcptBudgetEntriesTable` both do
/// ([amountCents], [isTaxInclusive], [vatRateBasisPoints]), read exactly the same way: the figure
/// exactly as typed, whether it already includes tax, and a null rate meaning "inherit the
/// project's own", never "nobody has said".
///
/// [accountId] is **non-nullable, unlike `OcptBudgetEntriesTable.accountId`**: a commitment is
/// always a cost incurred against the quote — there is no "committed spending that prices nothing"
/// the way a subsidy instalment coming in prices no account.
///
/// **This table carries no `settledEntryId` of its own any more.** A commitment used to become paid
/// by naming, itself, the one `budget_entries` row that settled it — so it could only ever be paid
/// in a single instalment, and a deposit followed by a balance needed a second commitment standing
/// in for the second payment. Settlement is read the other way round now, off
/// `OcptBudgetEntriesTable.commitmentId`: an entry names the commitment it pays, several entries
/// may name the very same one, and `lib/models/rules/ocpt_budget_projection.dart`'s own
/// `ocptBudgetCommitmentIsSettledOf` says whether the sum of them has reached this row's own
/// `amountCents` — exactly the reading `OcptBudgetResourcesTable`'s own doc comment already argues
/// for a financing resource's "received" figure: summed off the ledger, on every read, never a
/// stored counter kept in step by hand.
@DataClassName('OcptBudgetCommitmentRow')
class OcptBudgetCommitmentsTable extends Table {
  /// {@macro open_cine_prod_tools.OcptBudgetCommitmentsTable}
  @override
  String get tableName => 'budget_commitments';

  /// Get the stable, unique id of this commitment (a UUID).
  TextColumn get id => text()();

  /// {@macro open_cine_prod_tools.sortKey}
  TextColumn get sortKey => text().withDefault(const Constant(''))();

  /// {@macro open_cine_prod_tools.isDeleted}
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// Get the date this commitment falls due, or null.
  ///
  /// **Null means "nobody has recorded a due date"**, the same reading every other nullable figure
  /// in this schema carries (`OcptProjectInfoTable.minimumRestMinutes`) — **never** "due
  /// immediately". A commitment freshly typed in, before its invoice even names a date, is exactly
  /// this: real, committed, and simply not yet dated.
  TextColumn get dueDate => text().nullable().map(const OcptDayConverter())();

  /// Get this commitment's free-text wording, e.g. "Assurance tournage — acompte".
  TextColumn get label => text()();

  /// Get the account this commitment is priced against. → [OcptBudgetAccountsTable]
  ///
  /// Non-nullable — see this table's own doc comment.
  ///
  /// The SQL column and the JSON key keep the names they have always had (`poste_id` and
  /// `posteId`): existing project files, version payloads and sync stamps carry them.
  @JsonKey('posteId')
  TextColumn get accountId => text().named('poste_id').references(OcptBudgetAccountsTable, #id)();

  /// Get the amount committed, exactly as typed, in cents — see this table's own doc comment.
  IntColumn get amountCents => integer().withDefault(const Constant(0))();

  /// Tell whether [amountCents] already includes tax — see this table's own doc comment.
  ///
  /// **Non-nullable, `true` by default**, for the same reason `OcptBudgetLinesTable.isTaxInclusive`
  /// is.
  BoolColumn get isTaxInclusive => boolean().withDefault(const Constant(true))();

  /// Get the VAT rate [amountCents] carries, in basis points (550 for 5.5 %), or null — see this
  /// table's own doc comment for the two facts a null and an explicit `0` state differently, read
  /// exactly as `OcptBudgetLinesTable.vatRateBasisPoints` reads them.
  IntColumn get vatRateBasisPoints => integer().nullable()();

  /// Tell how far this commitment has progressed towards being paid.
  TextColumn get status => text()
      .map(const OcptBudgetCommitmentStatusConverter())
      .withDefault(const Constant('quoteAccepted'))();

  /// Get the quote line this commitment was promoted from, or null when it was typed from scratch —
  /// which is the ordinary case, and the only one that existed before the promotion did.
  ///
  /// **A provenance, never a link that recomputes anything.** Nothing about this commitment is
  /// read back off the line: its own amount, wording and due date are its own from the moment it
  /// is created, and correcting the estimate afterwards leaves the debt alone. What the column
  /// buys is the two things the promotion needs to behave: a line already promoted says so
  /// instead of silently making a second debt every time the gesture is used, and the promotion
  /// can be undone from the line it came from.
  ///
  /// Nullable and **deliberately not cascading**: a line deleted after the fact leaves the
  /// commitment standing, since money owed to a named supplier does not stop being owed because
  /// the estimate behind it was tidied away.
  TextColumn get lineId => text().nullable().references(OcptBudgetLinesTable, #id)();

  /// {@macro drift.Table.primaryKey}
  @override
  Set<Column> get primaryKey => {id};
}
