<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# Architecture — the budget mode

The production's money, read honestly in whichever tax basis it was typed in: the quote against
the CNC nomenclature, the cash book it is measured against — every entry the account has
actually seen, and every commitment still owed but not yet paid — the financing plan that says what
pays for all of it, the catering a shooting day actually costs — read off the schedule rather than
typed a second time — beside the defrayals a production types row by row and provisions into the
quote, and the revenue sharing that says, once the film has earned something, who gets what of it.
The mode is complete: its four chips — one of them a drawer over three tools — and its four exports
are all here, and this file is the whole record of them.

## The French trade terms, and the names the code gives them

The code, the l10n keys and this file are written in English; the CNC nomenclature and the
production offices that use it speak French. A French reader of a CNC quote finds each word below
under the English name on its right, in identifiers, file names and documentation alike. The
displayed texts, the SQL names and the JSON keys are unchanged by this vocabulary: a project file
written before the rename still holds `budget_postes`, `poste_id` and `posteId`, which the drift
tables and the version codec pin on purpose.

| French term | Name in the code | Where it shows |
| --- | --- | --- |
| poste (a chapter of the CNC nomenclature) | account | `OcptBudgetAccount`, `accountId`, `OcptBudgetAccountsTable` (SQL table `budget_postes`) |
| fiche (the right dock's panel for a selected row) | detail | `OcptBudgetDetail` and its variants |
| régie (catering, travel and allowances of the shooting days) | logistics | `OcptBudgetLogistics`, `OcptBudgetToolsView.logistics` |
| lettrage (matching an entry with what it settles) | matching | `OcptBudgetNewMatchingStrip`, `offersMatching` |
| devis (the quote) | quote | `OcptBudgetQuoteService`; the `Devis` column label is displayed text |
| décor (the set a shooting day plays at) | set, or `shootingSet` when the name stands alone | `shootingSet`, `logisticsSetNameByDayId` |

## Who it serves, and what the mode now shows

- `lib/ui/pages/workspace/modes/budget/` has to serve two readers who want different documents
  from the same figures: the **commission**, which expects the CNC nomenclature, a financing plan
  with its in-kind contributions valued separately and a final report against the quote; and the
  **production that shot the film with five people**, whose real account book is a debit/credit
  journal with free categories, a meals sheet and a sharing sheet. Nothing about the mode favours
  one reader over the other — it builds the one document both eventually need, the quote, and then
  the ledger both eventually keep, the cash book that measures what has actually moved against
  it and what is still owed, and the financing plan that measures against the quote in turn, and
  finally the revenue sharing that splits what the finished film earns.
- **Four chips, one a drawer over three tools.** `OcptBudgetView` (`lib/types/`) carries four
  values, in the header's own chip order — `dashboard`, `expenses`, `resources`, `tools` —
  replacing the seven sibling chips (`dashboard`, `costTracking`, `financing`, `cashJournal`,
  `committed`, `logistics`, `sharing`) an earlier rework built to give each sub-page of a
  since-reverted three-document shape a chip of its own. `tools` is not a page but a drawer:
  `OcptBudgetToolsView` (`lib/types/`) names which of its own three helpers — `cashFlow`,
  `logistics`, `sharing` — is on screen, picked by the header's own second segmented switch, drawn
  only while `tools` is the active chip. The drawer's own entry rule keeps it from growing a fourth
  quietly: a tool never stores money of its own — it either computes something that lands elsewhere
  or re-reads what is already written (`OcptBudgetToolsView`'s own doc comment) — and a candidate
  that fails that test is a document, which earns a chip of its own instead. `dashboard` is the
  mode's own default view, and it landed first rather than last — a freedom a value held only in
  memory always has, since inserting it anywhere strands nothing (`OcptBudgetView`'s own doc
  comment, and `OcptBudgetToolsView`'s own for `toolsView`).
- **The chronological journal lives in the drawer, not at the header's own top level.** It is
  `OcptBudgetToolsView.cashFlow` — `Flux de trésorerie` in French, `Cash flow` in English — the
  drawer's own default page, and it is still the only view listing every entry the project holds,
  credits included, in one chronological table. `OcptBudgetCashJournal`, the widget that draws it,
  moved home but kept its shape — only what used to open above the table changed (see "The journal
  scrolls rather than losing a column" below).
- **Selection grew a type.** `OcptBudgetSelection` (`lib/models/`), a sealed class with one `final`
  variant per kind of row the detail panel can show — account, quote line, commitment, entry,
  resource, revenue, receipt — replaces what used to be several independent id fields
  (`selectedAccountId`/`selectedResourceId`/…): a detail panel able to show any one object can only
  ever be looking at one of them at a time, and one field now says which.
  `OcptBudgetState.selectedAccountId` and `.selectedResourceId` survive as plain getters folding
  onto `selection`, so nothing that read them before had to change; `.selectedShareId` stays its own
  field, a share opening no detail panel in any document this reaches yet.
- **`view`, `toolsView`, `isSimplified`, `taxBasis`, `selection`, `filterAccountId` and
  `expandedNodeIds` are not persisted.** The schedule mode's own agenda mode is the precedent: only
  `budgetRightDockFraction` and `budgetLastRightDockTab` (`OcptPropertiesManager`) survive a
  relaunch, exactly as before this rework. A reader who left the mode on the resources tree,
  mid-way through a filter, or with the drawer open on `Logistics`, opens back on the mode's own
  default — `dashboard`, nothing selected, nothing filtered, the drawer closed — every time, the
  same way the schedule mode's own agenda already forgets its own last state.

## The money rule

- **An amount is stored exactly as it was typed, and never reconstructed.** Somebody who enters
  the 12.50 € printed on a till receipt has to read 12.50 € back everywhere, without a round trip
  through the other tax basis ever handing them 12.49 €. `OcptBudgetLinesTable` therefore carries
  the amount as **three columns** rather than one, mirrored in the domain by `OcptMoney`
  (`lib/models/`, pure): `unitAmountCents`, the figure exactly as typed; `isTaxInclusive`,
  non-nullable and **`true` by default** since the common case somebody types by hand off a receipt
  or an invoice total already includes tax; and `vatRateBasisPoints`, nullable — and this is the
  line's own **override**, so its null means "inherit the project's rate," not "nobody has said."
  `OcptProjectInfoTable.defaultVatRateBasisPoints` is nullable too, and **its** null means the other
  thing, the common one: nobody has recorded a rate at all, which is what a new project is born
  with. **The two nulls are different facts read by the same code**: a silent line follows the
  project and moves with it when the project's rate changes, while a project with no rate leaves
  every silent line's excluding-tax and VAT figures simply empty — nothing disappears from the
  screen, there is just nothing yet to show.
  **An explicit 0 % is a value, not an absence.** Wages and a copyright assignment carry no VAT,
  so their excluding-tax figure equals their tax-inclusive one — a fact a line or the project states
  on purpose — and that is a different fact from a rate nobody has filled in, which contributes to
  neither total. `lib/models/rules/ocpt_budget_vat.dart` is the **only** place in the repository
  allowed to convert between the two bases, and every function in it answers **null, never zero**,
  when the rate an amount would need is unknown: `ocptExcludingTaxAmountCentsOf` and its mirror
  `ocptIncludingTaxAmountCentsOf`. `ocptEffectiveVatRateOf` is the one place that resolves which
  rate a line actually reads under, pairing the basis-points figure with whether it came from the
  line's own override or the project's default — the cost-tracking table paints the first in the
  accent colour and the second in grey, switching on that pairing rather than re-deriving the
  comparison. Quantities are integers **in thousandths** (`quantityMilli`), for the same reason
  cents are cents: 1,484 km, 5 days and 1.5 day all have to be said exactly, and a total computed
  from it (`lib/models/rules/ocpt_budget_totals.dart`) is exact rather than accumulating a rounding
  a floating-point quantity would.

## Totals are computed row by row, then summed

- `ocptBudgetLineTotalCents` is a line's own total in whatever basis it was typed in —
  `quantityMilli × unitAmountCents ÷ 1000`, rounded to the nearest cent, never converted. An
  account's quoted total (`ocptBudgetAccountQuotedTotalCents`) and the project's own
  (`ocptBudgetProjectQuotedTotalCents`) are the sum of those, row by row, account by account — the
  reading `OcptBudgetAccountsTable`'s own doc comment demands, since computing it any other order
  would let a rounding at the account level disagree, by a cent, with the sum a reader gets by
  adding the lines up themselves. The header's excluding/including-tax toggle asks the table to read
  every row in the **other** basis, and that conversion is done **individually, line by line, and
  only then summed** (`ocptBudgetExcludingTaxTotalOf`, its mirror inside `ocptBudgetTotalOf`) —
  never a summed tax-inclusive total converted by one rate, which would silently assume every line
  shared it, and would give the wrong figure the moment a table mixes bases or rates, which a real
  quote always does.
  A total therefore does not just answer an amount: `OcptBudgetCoveredTotal`
  (`lib/models/rules/ocpt_budget_totals.dart`, pure) pairs it with **how many of the lines it was
  asked to sum actually carried a known rate** — the whole-table reading of `ocpt_budget_vat.dart`'s
  "null, never zero" rule. A line whose rate nobody has recorded contributes to neither the amount
  nor the count, so `OcptBudgetCoveredTotal.isComplete` is false for as long as any line is missing
  one, and the cost-tracking table's own total row prints `tr.budgetCostTrackingCoverageReadOut`
  (`<amount> · over <coveredCount> of the <accountCount> accounts`) in that row's place, falling
  back to the plain amount the moment every account's own lines have all declared a rate, **0 %
  included**: a line stating 0 % on purpose counts as covered, a silent one never does.
  `OcptBudgetStatusBar`, by contrast, reads the plain, **unconverted** sum
  of every line's typed amount, deliberately never the header's own selected basis: a status band
  read at a glance is not the place to explain which of the two bases a figure is read in, and the
  untouched sum needs no rate at all to be complete, unlike either converted reading.

## Money that has moved is read tax-inclusive, always

- The quote's own header offers a basis to pick because a quote is a plan, read either way
  depending on who is looking at it; a payment is not a plan, it is the very cash a bank account
  actually saw leave or enter, and there is no second way to look at that. `budget_entries` and
  `budget_commitments` are therefore never read through the header's toggle at all:
  `ocptBudgetEntryDebitCentsOf`/`ocptBudgetEntryCreditCentsOf` (`lib/models/rules/ocpt_budget_journal.dart`)
  and `ocptBudgetCommitmentCashCentsOf` (`lib/models/rules/ocpt_budget_projection.dart`) each go
  straight to `ocptIncludingTaxAmountCentsOf`, the one basis a real balance is ever expressed in. An
  amount typed excluding tax with no rate anywhere to gross it back up with — neither the row's own
  override nor the project's default — is exactly the case `ocpt_budget_vat.dart`'s "null, never
  zero" rule already governs, so it answers null here too, carried out through the very same
  `OcptBudgetCoveredTotal` the quote's own totals use: a journal, an account's paid total or a
  projection missing a rate says *how many* of its rows it covers, never a wrong figure standing in
  for the rows it does not.
  The running balance the cash book prints inherits that honesty at the row level rather than
  losing it: `ocptBudgetJournalRowsOf` never reorders the entries it is handed — a balance only means
  anything read in the order money actually moved — and an entry it cannot read leaves that row's own
  `balanceAfterCents` **null**, not a repeat of the balance before it and not a guess at what it might
  become. The balance the reader already had is not in doubt; the balance *after* a movement of
  unknown size genuinely is, and printing the old figure again would claim, falsely, that this
  movement changed nothing. The row below the hole is not poisoned by it either: it keeps counting
  from exactly where the journal stood before the gap, so one unreadable entry costs the reader one
  blank cell, never the rest of the ledger.

## The journal's balance is the whole journal's

- `OcptBudgetCashTotals.balanceCents` is always read over **every** live entry, never the subset an
  account filter happens to be showing: a bank balance does not change because the screen is
  scrolled to one category, and a filtered view that quietly totalled only what it displayed would
  print a number that looks like the account's balance while actually being something else.
  **`tools › cashFlow` draws every row the same way, unconditionally** — it is the one view left
  that honours no account filter at all (`ocptBudgetViewHonoursAccountFilter` answers true for
  `expenses` alone), a bank statement reading across the whole account rather than one category
  narrowed out of it (`OcptBudgetCashJournal`'s own doc comment). `expenses` is the only view an
  account filter still narrows — see "Selecting an account and filtering by one are two different
  facts" below — and it narrows only its own table's rows, never the journal's.

## Off-quote spending is named, never hidden

- `budget_entries.accountId` is nullable because an account-less entry is a real fact, and the entry
  dialog's own `Aucun poste` choice says so on a **debit** exactly as it does on a credit — the
  small-production reading this whole mode is built for lets somebody record a till receipt for
  something the CNC nomenclature never anticipated. `ocptBudgetPaidCentsByAccountId` only ever keys
  an entry that names an account, so a cost recorded this way used to be counted **nowhere**: not in
  the `Paid` KPI, not in the cost-tracking table, only ever inside
  `OcptBudgetCashTotals.balanceCents`, read over every live entry regardless of what it names.
  `Paid` could read less than the account had actually seen leave, with nothing on screen saying so
  — precisely the silence this mode refuses everywhere else, since every other total states how many
  of the rows it was asked to sum it actually covers.
- `ocptBudgetOffQuotePaidTotalOf` (`lib/models/rules/ocpt_budget_journal.dart`) is the reading that
  closes the gap: the tax-inclusive sum of every **debit** naming no account at all, read through
  `ocptBudgetEntryDebitCentsOf` like every other movement in the file, answering an
  `OcptBudgetCoveredTotal` so a debit missing the rate it would need to be grossed up leaves the
  figure covered-but-incomplete rather than wrong. **A credit naming no account is deliberately not
  counted here** — it is money coming *in*, a subsidy instalment or a contribution, already read by
  the financing and revenue-sharing views (`ocptBudgetReceivedByResourceId`,
  `ocptBudgetReceivedByRevenueId`); folding it into a reading about spending would count the same
  euro twice, once as a resource received and once as a cost.
- `OcptBudgetCostTracking` draws this total as **one extra row, `Off quote`**, between the last
  account and the `Total` row, and **only while there is something to show**
  (`OcptBudgetCoveredTotal.lineCount` above zero) — a row with nothing in it would claim a category
  the project does not have, exactly the argument the resources tree already makes for declining
  to draw a family holding no resource. Only its own `Payé` cell carries a figure; every other cell
  prints `ocptBudgetEmptyValue`, since there is no quote behind this row to measure any of them
  against. It carries **no `N°`, no `⋮` menu and no selection**: it is not an account and nothing
  about it may look like one, since it is a reading over the journal's own account-less debits, not
  a record anybody can rename, reorder or delete.
  **It does carry a twisty, and opens** — `OcptBudgetCostTrackingOffQuoteIdentityRow`, keyed by the
  reserved `ocptBudgetCostTrackingOffQuoteNodeId` rather than by an account or a line id, since the
  row sums a reading over the journal and names no record of its own to key one by. A reader landing
  on the total could not otherwise reach what made it up, and that is the whole of the distinction
  this row turns on: it is still a *reading*, which is why it mints no id anybody can rename,
  reorder or delete, but a reading is allowed to open. Every child it reveals is an ordinary entry
  sub-row, with the menu and the selection every other entry sub-row has — the debit itself is a
  real `budget_entries` row, only the total above it is not a record of anything.
- The table's own `Total` row folds `paidByAccountId` and the off-quote total together
  (`ocptBudgetCoveredTotalsFoldOf`, `lib/models/rules/ocpt_budget_totals.dart`) into its own `Paid`
  cell, so that column adds up to what actually left the account — the only reading a reader adding
  the column up themselves would accept — printing the fold's own coverage read-out
  (`tr.budgetCostTrackingPaidCoverageReadOut`) whenever either side is incomplete. The financial
  report's own totals row folds the very same two totals for the very same reason, so the paper
  agrees with the screen instead of quietly disagreeing with it.
- **`ocptBudgetAccountStrainOf` and `ocptComputeBudgetAlerts` never read the off-quote total.** Both
  are readings about an account exceeding its own quote; off-quote spending prices no account at
  all, so it cannot make one strained, and folding it into either would answer a question neither
  was asked.
- The exported financial report reads the very same `snapshot.offQuotePaidTotal`
  (`OcptBudgetFinancialReportPdfService`, "The four documents" below): the paper gives the same
  reading the screen does, not less of one.

## An account's quoted amount is not stored

- `OcptBudgetAccountsTable` carries **no `quotedAmount` column**, and `OcptBudgetAccount` carries no
  such field either: an account's total is the sum of its own `OcptBudgetLine` rows, computed on
  every read rather than stored beside them. A stored figure would be a second copy of one truth,
  kept in step with the lines by hand or by a write nobody could guarantee never to forget — and the
  "frozen quote v4" the reference paperwork names is already what a project version *is*: sealing
  one freezes every account and every line exactly as they stood, so a separate frozen-total column
  would freeze nothing a version doesn't already.

## The estimate to complete, and two variances that answer different questions

- A real cost report has a fifth column beside `Devis` (quote), `Engagé` (committed) and `Payé`
  (paid): the **estimate to complete** — what a human still expects to spend, which need not equal
  what the quote said and need not equal zero once an account has gone over. `budget_postes`
  therefore gained one nullable column, `estimateToCompleteCents`. **Null means "derive it"**:
  `ocptBudgetEstimateToCompleteCents` (`lib/models/rules/ocpt_budget_totals.dart`) answers
  `max(0, quote − paid − committed)` while the column is null, and the account's own typed figure
  the moment it is not. **It is typed on the detail panel's own account panel and nowhere else** —
  the cost report carries no column for it, only the `Coût final` it feeds. The field stands empty
  while the column is null, its own placeholder printing the derived figure, so the reader sees what
  the app would answer before deciding to overrule it — the same pairing `ocptEffectiveVatRateOf`
  already draws for an inherited VAT rate — and a `Derive again` button beside it hands a typed
  figure back to null.
  **It is held per account, not per quote line, on purpose**: a line-level estimate would be a
  second plan running beside the quote, more machinery than a film of this size needs, and the
  derived reading already makes the column a restatement of the quote until an account actually goes
  over — a real cost report has a human adjust *that* figure, once, where it is read.
  `ocptBudgetFinalCostCents` reads `paid + committed + estimateToComplete`, drawn as `Coût final`.
  **Read the second variance's name carefully — it is not `ocptBudgetVarianceCents`.** That one
  is the original variance, reads `paid + committed − quote`, and is what the header's
  alerts band, the cost-tracking table's own `Écart` column and the financial report PDF print; it
  stays exactly as it is and keeps every one of its callers, because a variance read against what
  has actually moved is not the same fact as a variance read against what a human now expects the
  final bill to be. `ocptBudgetFinalCostVarianceCents` reads `finalCost − quote` instead, and is
  drawn nowhere but the detail panel's own account panel, beside `Coût final`, under the very same
  `Écart` label the cost-tracking table already uses for the other one — two readings sharing one
  word in two different places, each honest about what it answers where it is printed.
  With `Estimate to complete` and `Consumed` retired as columns of their own (their reading survives
  inside `Coût final`), `Payé`, `Engagé`, `Reste`, `Coût final` and `Écart` all print a real amount
  at account level, `0` where nothing has moved — the honest reading the journal's own existence
  already earns, argued once for the whole mode above. Nothing in expenses is silent any more for
  want of a figure that cannot exist; the em dashes still standing are the off-quote row's own (it
  prices no account) and the resources document's own for an unentered in-kind contribution (below).

## A commitment settles when the ledger says it is paid

- `OcptBudgetCommitmentStatus` carries four steps — quote accepted, contract signed, invoice
  received, declared — and **deliberately no fifth, `settled`**. A commitment is settled the moment
  the debits that name it add up to what it committed, and that reading lives in the ledger, never
  on the commitment: `budget_entries.commitmentId` names the commitment a debit pays,
  `ocptBudgetCommitmentPaidCentsOf` (`lib/models/rules/ocpt_budget_projection.dart`) sums the debits
  naming one, `ocptBudgetCommitmentOutstandingCentsOf` takes that sum from the commitment's own cash
  amount, and `ocptBudgetCommitmentIsSettledOf` is simply that outstanding figure reaching zero or
  under. This is exactly the reading a financing resource's own "received" already is, and exactly
  the argument the account's own missing `quotedAmount` column already makes: a `settled` flag
  beside a figure that says the same thing would be a second copy of one truth, kept in step by hand
  or by a write nobody could guarantee never to forget. Reading settlement off the sum also lets a
  commitment be `declared` and paid at once, or paid without ever having been marked `declared` — a
  production that pays before its paperwork catches up is not a state this enum has to pretend
  cannot happen.
- **A commitment can be paid in instalments**, which is the whole reason `settledEntryId` — the one
  stored link that used to *be* settlement — is gone (see "The schema" below). An order paid
  by a deposit and a balance is two debits naming the one commitment, never two commitments standing
  in for one line; a quote line still carries **at most one commitment**, so its
  `Estimated → Committed → Paid` chain keeps meaning what it means. A settled commitment is excluded
  **outright** from `ocptBudgetCommittedCentsByAccountId`'s own map and from
  `ocptBudgetProjectionOf`'s own steps — not counted at zero, simply not there — because the money
  it stood for has already left the account and is already counted once, as *paid*, by the very
  debits that name it: counting it a second time, as still owed, would double the very same
  movement. It keeps its own sub-row under its line in the expenses tree regardless, marked settled
  rather than removed, its own payments drawn beneath it, since a production still wants to see what
  it once owed and to whom.
- The `Pay` gesture is not a status flip: it opens the capture wizard on its own money step,
  pre-filled from the commitment (today's date, its own label, account, tax basis and rate, as a
  debit), so a payment is recorded exactly as any other debit — a new entry naming the commitment,
  never a mutation of the commitment itself. **The amount offered is what is still outstanding, not
  the full commitment** — the whole typed amount while nothing has been paid, what is left once
  instalments have been — and it is expressed in the commitment's own tax basis and rate (the
  outstanding cash scaled by the fraction it is of the commitment's own cash), so the payment entry
  carries the very VAT reading the commitment does. This holds whichever detail panel opens it, a
  quote line's or a commitment shown on its own under the cash-flow page's `À venir` section. `Undo
  settlement` clears `commitmentId` back to null on **every** entry naming the commitment — never
  only the first, which would leave it reading unsettled while some instalments still counted as
  paid — and touches none of those entries otherwise: each is a movement that happened, and the
  journal is where one is deleted if it should be. This event forgets the link, not the payment.

## A quote line is paid directly, the commitment made for it

- Most productions quote a cost and then pay it, never thinking of the commitment in between, so an
  **un-promoted quote line's own primary action is `Pay {quoted total}`**, not `Commit this line…`
  (which stays on as a secondary, beside `Delete`, for a cost acted before it is paid). The gesture
  is `onLinePayDirectlyRequested`, and it opens the capture wizard on `recordExpense` pre-filled from
  the line — its full quoted total, in the line's own tax basis and rate, as today's debit — exactly
  as `ocptBudgetSettleCommitment` pre-fills from a commitment.
- On confirm it dispatches `OcptBudgetLinePaidDirectlyEvent`, and the bloc makes **one call**,
  `OcptBudgetJournalService.payLineDirectly`, which does in **one transaction** what the
  promote-then-pay path does apart: it creates the commitment from the line first
  (`createCommitment`, seeded from the line, naming it through `lineId`, at the line's full quoted
  total), then records the debit naming that fresh commitment (`createEntry`, `commitmentId` set),
  then the receipt when the dialog picked one. A failure on any of the three rolls the other two
  back, so no commitment is left standing on a line whose payment was refused, and the retry finds
  none; the bloc reads the snapshot again either way, so the screen shows what is stored.
  The **engagement is real in the data** — it is what carries the outstanding and the matching, and
  it draws its own settled sub-row under the line like any other — but **transparent to the reader**,
  who only ever quoted and paid. A **partial** payment leaves the commitment standing at its full
  amount with its own outstanding, read back off the link exactly as one made by hand.
- The **matching strip is withheld** on both explicit-payment doors — this direct pay and
  `ocptBudgetSettleCommitment` — because the payment belongs to a line or a commitment the
  reader has already named, so every candidate the strip could rank is a *different* object, and
  offering to reroute onto one only invites a rapprochement they never meant (`offersMatching:
  false`, `OcptBudgetNewDialog`'s own field). The strip stays on in the generic `+` capture alone,
  where the movement is free-typed and it is what stops the same euro being committed and paid.

## A commitment's account is editable, a quote line's is not

- `OcptBudgetQuoteService.updateLine` refuses to move a line to another account, because
  `OcptBudgetLinesTable.sortKey` is fractional **within its own `accountId`**
  (`OcptBudgetAccountsTable` orders flat; `budget_lines` orders "like a shot within a scene"):
  moving a line to a different account would need its position recomputed against a different group
  entirely, a real second operation wearing the name of a field write.
  `OcptBudgetCommitmentsTable.sortKey` is flat, exactly as `budget_entries`' own is, so no such
  recomputation is hiding behind an account change here — and a commitment's account is exactly the
  field a person types once against a ten-account nomenclature and sometimes gets wrong. Refusing
  the edit would leave a mistyped commitment correctable only by deleting it, and a delete here is a
  tombstone kept forever (ADR 0010) — too heavy a price for a slip of the mouse.
  `OcptBudgetCommitmentDialog` therefore offers the same `Poste` picker on an edit that it offers on
  creation, and `updateCommitment` writes it like any other field.

## The nomenclature is seeded, not frozen

- `lib/constants/ocpt_budget_cnc_accounts.dart` declares the ten accounts of the CNC nomenclature
  every French commission expects, each an `OcptBudgetCncAccount` carrying a **constant, hard-coded
  UUID** rather than one minted at seeding time — the very device schema version 18 already uses to
  derive `role_episodes.id` from the role it links: a deterministic id is what lets two replicas
  seeding the same project independently agree on ten rows rather than each minting their own ten
  for a merge to reconcile into twenty. `OcptBudgetQuoteService.loadAccounts` seeds them
  (`_seedIfEmpty`) on the **first read of a `budget_postes` table holding no row at all, tombstones
  included** — not at project creation, so a project that predates the budget mode entirely gets
  them on its very next open, and not when the table holds even one tombstoned row, because a user
  who has deleted every account has not asked for them back. Once seeded, an account is an ordinary
  row from that moment on: renamed, reordered or deleted like any other, and never re-inserted by a
  later read. Every entry carries only a `labelKey`/`simpleLabelKey` pair naming an ARB key, never a
  resolved word — `lib/constants/` and every service under `lib/managers/` must stay free of `Tr`
  (`AGENTS.md`). `ocptBudgetCncAccountSeeds` (`lib/ui/widgets/helpers/ocpt_budget_labels.dart`) is
  the one place that turns the ten constants into `OcptBudgetAccountSeed` (`lib/models/`, already
  localized), and `OcptBudgetMode` calls it **once**, against the outer, listening-safe
  `BuildContext`, and hands the result to `OcptBudgetBloc` as a constructor argument (it keeps it in
  its `OcptBudgetSnapshotLoader`) rather than something the bloc watches: a provider's own
  `create` callback may never perform a listening `Tr.of` read, and nothing about a seed's own
  words changes between a preview and a restore, which swap the database, not the app's locale.

## The schema

- The pre-stable migration ladder was squashed (ADR 0029, `docs/RELEASING.md`): every table and
  column this mode ever added now sits in the single, frozen **schema v1** that `onCreate` builds in
  one pass, and `OcptProjectVersionCodec` captures every one of them, in all three of its required
  places — the payload, `contentDigest` and `applyPayload` — at the single **payload format 1**.
  There is no per-table upgrade step left to narrate and no "restoring a version sealed before this
  table existed" case to reason about: every version a project file holds is at v1 and carries every
  table below, so what follows is what the schema *is*, not how it got there.
  Two synchronised tables (`isDeleted`, `sortKey`, tombstones filtered back out on every read, ADR
  0010) hold the quote: `budget_postes` (`code`, `label`, a nullable `simpleLabel` reading exactly
        as
  `vatRateBasisPoints` does — null falls back to `label` rather than meaning "no name at all") and
  `budget_lines` (`accountId`, `label`, `quantityMilli`, `unit`, the money triple on the unit price,
  a nullable `elementId` naming the breakdown element this line prices, and free-form `notes`).
  `budget_postes` orders flat by its own `sortKey`, like `OcptElementsService`'s catalogue;
  `budget_lines` orders by `sortKey` **within its own `accountId`**, like a shot within a scene — a
  line only ever competes for a position against the other lines of the very account it prices.
  `project_info` carries three nullable columns read the same way `minimumRestMinutes` already is —
  null means "nobody has recorded a figure," never a claim about the figure's absence:
  `defaultVatRateBasisPoints`, `mealPriceCents` and `snackPriceCents`, the last two read by no view
  before the catering pass.
  Two more synchronised tables hold the ledger: `budget_entries` (`date`, `label`, a nullable
  `accountId` — money coming in prices no account, so this is a real fact rather than an omission —
  the money triple, `voucherNumber`, and the nullable `resourceId`, `commitmentId`, `personId`,
  `revenueId` and `shareId` foreign keys described below, none of which a given movement need name)
  and `budget_commitments` (`dueDate?`, `label`, a **non-nullable** `accountId` — a commitment is
  always a cost against the quote — the money triple, `status`, and the nullable `lineId` a quote
  line is promoted through — see "A quote line can be promoted into a commitment" below). A
  commitment carries **no `settledEntryId` of its own** — settlement is read off `budget_entries`,
  each debit naming, through its own `commitmentId`, the commitment it pays, so several instalments
  can settle one commitment — see "A commitment settles when the ledger says it is paid" above.
  `assets` carries one column, `budgetEntryId`, and one kind, `OcptAssetKind.receipt`, for a voucher
  file — see "The voucher" below.
  Two synchronised tables hold the financing plan: `budget_resources` (`groupKind` — a subsidy, a
  cash contribution or a contribution in kind — `label`, `amountCents`, `status`, `isReimbursable`,
  `notes`, and a nullable `personId`, the person a resource comes from, so several separate
  contributions from one lender can be added up; a subsidy names nobody, which is why it stays
  nullable, the same reading `budget_shares.personId` carries) and `budget_mileage_rates` (`label`
  and `ratePerKmMilliCents`). Neither carries the money triple, and `budget_resources` carries **no
  `receivedCents` counter**: see "A resource is received by being named, and a rate is nobody's to
  seed" below for both arguments. **`budget_resources.personId` is a link to a person, not a fact
  about them** — the honest comparison is `roles.personId`, not `people.commuteKmMilli`: none of the
  three erasure paths a person's row travels (`ocpt_erased_person_scrub.dart`, `OcptPeopleService`'s
  own live erasure, `OcptProjectVersionsService`'s own on a restored payload) touches it, exactly as
  none of them touches `roles.personId` or `budget_shares.personId` either. Erasing a person blanks
  and tombstones their own `people` row; the resource that named them keeps naming that now-blanked
  row, the link itself staying valid, which is what lets a reader still see that *someone* lent this
  money even once that someone's own data is gone. `people` carries `commuteKmMilli` — a **one-way**
  commute, in thousandths of a kilometre, for the reason `budget_lines.quantityMilli` is in
  thousandths — and `mileageRateId`, the rate that applies to that person. Both are **personal
  data**: a one-way commute says roughly where somebody lives, so both are nulled by every one of
  the three erasure paths a person's row travels, beside `maxDailyPresenceMinutes`.
  Two synchronised tables hold the sharing: `budget_revenues` (`date`, `label`, `amountCents`,
  `status`, `notes`) and `budget_shares` (a nullable `personId`, `label`, `sharePermille`,
  `reinvestPermille`, `notes`), both ordered flat by their own `sortKey` like `budget_resources`.
  Neither stores what has moved — see "A taking is received by being named, a participant is paid
  the same way" below — and `budget_shares` carries **no constraint that its shares sum to
  `1000`**: a sharing plan still being negotiated legitimately does not add up yet, and refusing the
  write over it would make the app unusable while the plan is being built.
  `project_info` carries `isBudgetSimplified`, the header's simplified/detailed toggle. Null means
  "nobody has ever chosen", and the mode opens **detailed** for it.
  `budget_resources.status` names a *step*, never a *word*: the three values a resource can hold
  (`pending`, `agreed`, `confirmed`) are shared across all three groups, and the word a reader sees
  is resolved from the group the row sits in — a subsidy that is `agreed` reads "notified", a
  contribution that is `agreed` reads "agreed", a lent asset that is `agreed` reads "valued" — see
  "The word a status is called is the group's" below.
  `budget_allowances` — see "A defrayal is typed, never deduced" below — and `budget_lines` carries
  `provisionKey`/`provisionDigest` — see "The régie provisions into the quote" below.
  `budget_postes` carries one more nullable column, `estimateToCompleteCents`, null meaning "derive
  it" — see "The estimate to complete, and two variances that answer different questions" above.

## The mode's own shape

- **One budget for the whole production, not one per episode** (ADR 0019): `budget_postes` and
  `budget_lines` name no episode at all, so `OcptBudgetMode` keeps the shell's own
  `onEpisodeSelected` null, exactly as the schedule mode already does and for the schedule's own
  reason — a selector would filter a read that was never split by episode to begin with.
- **Four chips in the header, in the design's own order** — `dashboard`, `expenses`, `resources`,
  `tools` — each switching `OcptBudgetState.view`, and, only while `tools` is picked, a second
  segmented switch beside them switching `OcptBudgetState.toolsView` between the drawer's own three
  pages, `cashFlow`, `logistics`, `sharing`. **No title, no subtitle, no breadcrumb** — the band
  used to open on the current view's own name and one-line description, repeating what the active
  chip already says, and carries nothing today but the controls themselves (`OcptBudgetHeader`'s own
  class doc comment). The right dock offers these tabs (`OcptBudgetRightDockTab`):
  `Inspector`, the polymorphic detail panel described below; `Alerts`, offered only while the
  project is shared, with the contradictions a merge left in the cash journal and the commitments
  and the duplicates of the budget's own tables (`OcptConsistencyPanel`, see
  [`sync.md`](sync.md)); the shared `Versions` and `Conflicts` tabs every mode carries; and `Help`.

## The blocs

- **The mode is one mode bloc and five view blocs** (ADR 0034; `foundations.md` states the idiom).
  `OcptBudgetMode` builds `OcptBudgetBloc` first, then the export, expenses, financing, sharing
  and cash journal blocs with `lazy: false`, so each has registered its flusher before a widget
  reads it. The files sit in `lib/ui/pages/workspace/modes/budget/`; the events are one sealed
  hierarchy per domain in `events/` (`workspace`, `selection`, `expenses`, `cash_journal`,
  `financing`, `sharing`, `export`), all extending the abstract `OcptBudgetEvent`, and
  `budget_event.dart` only exports them.
  - **The mode bloc** holds the snapshot (the quote, the journal, the financing plan, the sharing
    and the catering pass, joined by `OcptBudgetSnapshotLoader`, which only reads) with the raw
    roles, people, elements and mileage rates, the page setup, the title, the central view, the
    tools page, the two header switches, the docks, and the shared selection: the sealed
    `OcptBudgetSelection`, the filtered account, the highlighted share, the account the logistics
    provisions into and the expanded nodes. `OcptBudgetReloadScope` has one value, `snapshot`: the
    budget is read as a whole, and the page setup is read by a whole load alone.
  - **Every read of the snapshot reconciles the selection**, in the very state that carries it: a
    selected row, a filtered account or a highlighted share the fresh snapshot no longer holds is
    dropped, and `selectionEpoch` moves with `OcptBudgetSelectionCause.reconciled`. The project
    settings page re-reads the same way, so it refreshes the currency and the default VAT rate but
    not the page setup, which only a whole load reads again.
  - **What moves the selection says why** (`OcptBudgetSelectionCause`): `selected` (an account, a
    line, a commitment, an entry, a receipt, a resource or a taking, opening the right dock on its
    `Inspector` tab), `shareSelected` (a plain highlight), `created`, `filtered`,
    `provisionSelected`, `viewChanged` (the chips asking to drop the selection), `reconciled`,
    `cleared` (ahead of a version preview, a restore, a saved version or a package export) and
    `load`. A view creates a record, reads the snapshot again and asks the mode to select it
    (`OcptBudgetSelectionCreatedEvent`, `OcptBudgetShareCreatedEvent`, both awaited): an account and
    a line open the right dock, a resource, a taking and a share do not. Selecting an id the
    snapshot does not hold moves nothing. No view bloc reacts to a selection: nothing a view holds
    is scoped to the selected row.
  - **What flushes the typed edits is the old handlers' own list.** A dock tab change, a view, a
    tools page, either switch, the selection of an account, a line, a commitment or an entry, the
    account filter, an export, a version preview, a restore, a saved version and a package export
    write what the views hold first. The selection of a receipt, a resource, a taking or a share,
    the dock toggle, the provisioning account, a tree node, going back, creating a record and the
    project settings do not.
  - **A write that fails stops the handler.** The service answers the failure, logs it by type and
    the handler leaves where it is: the edit stays pending and on screen, nothing is read again, the
    database is unchanged, and the debounce is gone until the next keystroke, which writes
    everything again. The flush reports it, so the action behind it does not happen: the mode's
    flush hooks answer false, and the selection, the view change, the export, the preview, the
    restore, the saved version and the package export stop with the edit still pending. Leaving the
    mode while a write fails is logged by the service and goes no further. A read that fails after
    a write that landed is logged and answers false, which stops the view that asked from
    selecting a row the state may not hold.
  - **`OcptBudgetExpensesBloc`** writes the accounts and the quote lines (creating, reordering,
    deleting, the estimate derived again, the tax basis, the inherited VAT rate), the `Pay` action
    of a line, and owns the one pending-edit map of the mode (`OcptBudgetField`) with its debounce
    and its flusher. A write is the service, then `await modeBloc.reload({snapshot})`, then the
    edits it wrote are forgotten (only those whose value is still the one written). A mode that
    reads everything again (entry, a version preview, a restore) drops them unwritten; an ordinary
    re-read leaves them alone, including those typed into a row deleted meanwhile, as before the
    split.
  - **`OcptBudgetCashJournalBloc`** writes the entries and the commitments: creating, editing and
    deleting each, settling a commitment, undoing a settlement on every entry that names it,
    promoting an entry or a commitment into the quote, moving an entry off the quote. An entry
    dialog can name a resource, a taking or a share still to be made; the bloc creates it through
    the same writes the owning view uses (`OcptBudgetFinancingService.createResourceWithFields` and
    `OcptBudgetSharingService.createRevenueWithFields`/`createShareWithFields`, each one
    transaction, and `budget_journal_form_writes.dart`, an extension on the journal service), so
    the row is the same whichever door it came through.
  - **`OcptBudgetFinancingBloc`** writes the resources, the defrayals and the provisioning of an
    account, and, through the financing service, keeps an in-kind contribution's counterpart quote
    line in step. Deleting a contribution takes its counterpart line with it.
  - **`OcptBudgetSharingBloc`** writes the takings and the shares.
  - **The three blocs that type nothing hold no state of their own.** Their state classes are
    empty: the data is the mode's, the selection is the mode's, and none of their fields is typed
    into a debounce. They exist for the writes, and register a flusher that has nothing to write.
  - **`OcptBudgetExportBloc`** runs the four exports and owns the transient notice. Each one first
    has the mode write what is pending (`flushAllPendingWrites`, and stops if a write failed),
    then reads the snapshot the mode holds.
  - **The widgets.** `budget_mode.dart` builds the shell, the dock layout, the notices and the
    confirmations, and nothing of a view's content: the centre (`OcptBudgetCentre`, the header band
    above whichever route the state names), the six routes (`OcptBudgetDashboardView`,
    `OcptBudgetCostTrackingView`, `OcptBudgetFinancingView`, `OcptBudgetCashJournalView`,
    `OcptBudgetLogisticsView`, `OcptBudgetSharingView`), the right dock (`OcptBudgetRightDockView`,
    with `OcptBudgetDetailView` for the `Inspector` tab and a private versions tab) and the
    read-only banner are widgets of their own under `widgets/`. A view widget reads the mode state
    it is handed and the view bloc that writes, and **only asks** for the confirmations the mode
    opens (`OcptConfirmDialog`: deleting an account, a line, a commitment, an entry, a resource, a
    taking, a defrayal or a share, undoing a receipt or a promotion, provisioning): the mode passes
    them as callbacks, and the view withholds a callback under a version preview. The dialogs that
    are not confirmations (editing a row, the capture wizard and its contextual shortcuts, the
    exports) are opened by the function files the views share: `budget_view_actions.dart`,
    `budget_wizard_flows.dart` and `budget_export_requests.dart`. The detail panel reads the pending
    edits from the expenses bloc through a `BlocBuilder` inside `OcptBudgetDetailView`, so a
    keystroke redraws the detail panel and not the whole mode, and the export notice is shown by
    `OcptBudgetViewEffects`. The detail panel's one scroll view sits in `OcptBudgetDetail`, above
    the variant widget (`OcptBudgetDetailAccount`, `…Line`, `…Commitment`, `…Entry`, `…Receipt`,
    `…Resource`, `…Revenue`), so moving from one selection to another keeps the scroll position.
    Each large table is cut into a file per row or cell widget plus a metrics file for its widths and
    heights; the sealed row families a table switches over (`OcptBudgetCostTrackingTreeRow`,
    `OcptBudgetFinancingTreeRow`, `OcptBudgetLogisticsAllowanceTreeRow`) are the one exception to a
    public type per file, since a sealed class and its subtypes must share a library.

## The dashboard

- `OcptBudgetDashboard` (`ocpt_budget_dashboard.dart`) is the mode's own default view, opened the
  moment the mode is: **four tiles**, the needs/resources balance band, the standing alerts, and
  nothing else — the mockup's own words.
- **It types nothing of its own — every figure on it is read from the other views' own tables**,
  exactly as `OcptBreakdownRecapTable` is a computed reading over the breakdown rather than a table
  with rows of its own. Its four tiles — the quoted total, the financing total (its in-kind share as
  a caption), what has been spent and the cash balance — and its needs/resources balance bar
  (`ocptBudgetNeedsResourcesBalanceOf`) read the whole project and **never the header's own account
  filter**: a whole-project standing reading that quietly narrowed to one account would leave its
  own tiles silently disagreeing with the ones the reader saw a second ago on `expenses`, which is
  exactly why `ocptBudgetViewHonoursAccountFilter` answers false for `dashboard` alongside
  `resources` and `tools`.
- **`Dépensé` folds off-quote spending in, so it agrees with the expenses table's own total.** The
  tile reads `paidByAccountId` and `offQuotePaidTotal` folded together
  (`ocptBudgetCoveredTotalsFoldOf`) — the very fold `OcptBudgetCostTracking`'s own `Total` row
  already uses — rather than only what priced an account: "Off-quote spending is named, never
  hidden" (above) already argues that reading less than the account had actually seen leave would be
  exactly the silence this mode refuses everywhere else.
- **What used to live here and no longer does.** The account-by-account list is gone, and the "what
  feeds this budget" card with it: neither summarises, the mockup draws neither, and the four tiles
  plus the balance band already carry the whole-project reading the account list used to add up to
  one row at a time. `OcptBudgetFeedCard` itself is unaffected — `OcptBudgetLogistics` draws it at
  its own top, and `OcptBudgetCostTracking` draws it under its **empty state**, which is the one
  place where "what feeds this budget" is the only thing left to say.
- **The standing alerts live here, and are reachable from everywhere.** `ocptComputeBudgetAlerts`
  is computed once, carried by the state, and the dashboard is the only view that draws the alert
  cards themselves; every other view reaches them through the `Tableau de bord` chip's own count
  badge (see "The alerts compute themselves" below).
- **The alert row is the page's own only link out — nothing else on this page goes anywhere.** An
  account over its quote selects that account and switches to `expenses` in the same gesture
  (`OcptBudgetDashboardView._handleAccountOpened`), which is where the detail panel then opens: a
  click that only selected would leave the reader on a read-only summary with nothing on it to do
  about what they had just picked, so the gesture goes where the account is actually worked on.
  Narrowing is still nobody's side effect — the filter is untouched by it. The cash projection going
  negative switches to `tools › cashFlow`
  (`OcptBudgetDashboardView._handleCashAlertActionRequested`), the very statement that answers it.
  `ocptBudgetViewHasInspector` answers false for `dashboard` for the same reason: a dashboard row is
  a link to where the thing is worked on, not a selection this page itself displays.
- **The empty state answers "this project holds nothing at all", never "it holds no poste".** A
  production records its financing before it writes a quote as often as the other way round, so the
  page gives way to `OcptWorkspaceEmptyMode` only once it holds no account, no financing resource
  *and* no journal entry — gating it on the quote alone would hide every figure already typed
  behind an invitation to start a different document, and would leave the balance band's own "no
  quote to measure the financing plan against yet" branch almost unreachable.

## The expenses tree nests what used to sit apart

- `OcptBudgetCostTracking` (`ocpt_budget_cost_tracking.dart`) draws `OcptBudgetView.expenses` as
  one nesting table — **the retired `committed` chip's own commitments are read here now, nested
  under their lines, rather than on a sub-page of their own**: an account opens on its own quote
  lines, a quote line opens on its own commitment and the entry that settled it — or, while it is
  still owed, a muted `tr.budgetCostTrackingNoEntryHint` row saying so in words rather than drawing
  nothing — and an account's own **off-line** commitments and entries, the ones naming no `lineId`,
  draw at the account's own indentation once it is open, since they have no line to nest under. A
  commitment or an entry sub-row carries its own small badge: a commitment's own coloured by
  `ocptBudgetCommitmentStatusAccentColor`, worded with its settlement status; an entry's own in the
  accent colour, worded with its `voucherNumber`.
  **Expansion state is `OcptBudgetState.expandedNodeIds`**, a `Set<String>` keyed by **account and
  line ids, plus the id of any paid off-line commitment** — a line-nested commitment or an entry
  sub-row draws no twisty of its own, so its own child shows or hides wholesale with whichever line
  or account it sits directly under, and it survives a rebuild, since it lives in the state rather
  than in the widget. A quote line with nothing under it draws no twisty at all: an empty expansion
  is worse than none. **An account's own off-line commitment is the one commitment that is itself an
  expandable node**: with no quote line to nest under, a paid one draws collapsed as a single row and
  reveals its payments a level deeper only when opened — so a settled off-line commitment reads as
  one row rather than as itself beside a same-named payment.
  **A row's own `Rename` menu entry selects it and opens the detail panel rather than editing its
  name in place.** This app has no precedent for renaming a record inline inside a plain list — the
  two inline-answer exceptions the confirm-dialog rule already carries (the `Versions` dock panel,
  the project dictionary dialog) exist because a list of rows there has no other way of saying
  *which* row is being talked about, which is not this table's problem: every row already opens its
  own detail panel on selection.
- **At a compact width (`ocptIsCompactWidth`), the two-pane table gives way to one card per live
  account**, scrolling vertically above the very same `+ Poste` creation footer — the tree itself
  (quote lines, commitments, entries, the off-quote reading) is reduced away entirely at this width,
  a card opening straight onto the detail panel's own `Inspector` tab where that detail already
  lives. A card draws the account's name, a proportion bar splitting its quote across paid /
  committed / remaining (reusing the detail panel's own account-variant colour vocabulary for the
  same figures) and its own `Engagé`/`Payé`/`Reste`/`Écart` figures, read through a small pure
  holder (`OcptBudgetCostTrackingAccountFigures.of`) making the very same `ocptBudgetTotalOf`/
  `ocptBudgetRemainingCents`/`ocptBudgetVarianceCents` calls the desktop row does, so a card can
  never disagree with the table over the same account. Tapping a card fires the same
  `onAccountSelected` callback tapping a row does. Above the breakpoint the two-pane table is
  unchanged.
- **On a phone, every view leaves room for the floating `+`** (`ocptBudgetAddButtonClearanceOf`),
  which otherwise covers the amounts at the bottom right. The room is always room to scroll into,
  never height taken from a view. The dashboard and the sharing scroll as a whole and add it to the
  end of their scroll. The other views keep a foot in place (a total, a creation row, a note):
  `OcptBudgetViewScroller` lets the whole view scroll on by that room, and keeps it at least tall
  enough for its fixed parts on a short screen. Flutter leaves a drag to the innermost list, so the
  scroller passes on what that list cannot take, drag or fling, and one gesture reaches both ends;
  a revealed row is brought into view in the list and in the view around it. The two tables of the
  sharing page scroll sideways on a phone where their columns leave no room for a name. A preview
  draws no button and gets no room.

## The resources tree folds the takings in

- `OcptBudgetFinancing` (`ocpt_budget_financing.dart`) draws `OcptBudgetView.resources` as a
  nesting tree too: three family rows — subsidies, contributions, takings
  (`OcptBudgetResourceFamily`) — each opening onto its own resources or takings, each of those
  opening onto the receipts (journal credits) that name it. `OcptBudgetResourceGroupKind` still
  answers *how* a `budget_resources` row was created — a subsidy, a cash contribution, an in-kind
  one, exactly as it always has — while `OcptBudgetResourceFamily` answers *which card a row draws
  in*, merging cash and in-kind contributions together under one `Contributions` family, the way the
  validated mockup's own `Apports` card does. **Creating a resource is still three explicit
  gestures, one per `OcptBudgetResourceGroupKind`, not one**: a `MenuAnchor`-anchored button naming
  the three kinds opens `OcptBudgetResourceDialog` with the kind already set and named in the
  dialog's own title, its `Group` picker withheld while creating for exactly the reason it always
  was, offered again on an edit since a production is free to reclassify a resource it already
  created.
  The takings (`budget_revenues`) left the sharing document's own left column for this tree's own
  `Takings` family — every gesture on a taking (create, edit, receipt, reorder, delete, select) now
  lives here, where a resource's own already does, rather than being duplicated in two places.
  **The `Dossier` column is held apart from the money**, a small status badge naming the row's own
  paperwork progress (*conventionnée*, *annoncée*, *facturée* and their siblings — "The word a
  status is called is the group's" below), because "conventionnée" has never meant "versée": the
  three money columns are `Promis`, `Rentré` and `Reste à venir`, and `Dossier` carries no figure at
  all.
  **An in-kind contribution counts as promised and never as received, until an entry says
  otherwise.** `Rentré` and `Reste à venir` both print `ocptBudgetEmptyValue` for an `inKind`
  resource **while no journal entry has ever named it** — no cash will ever move for a valuation, so
  "how much of it has arrived" is not a question with an answer — and the real figures the moment an
  entry does name it: the app never hides a movement that actually happened. A resource row, like a
  taking's, is selected and opens the detail panel; expansion follows the same `expandedNodeIds`
  idiom as the expenses tree, keyed by a family's own `name` (a family mints no id of its own), a
  resource id or a revenue id.

## The resources view says what covers the film, twice

- Two different questions share the word "coverage", and this mode answers each in its own place
  rather than letting one stand in for the other.
  **`OcptBudgetResourcesCoverage`/`ocptBudgetResourcesCoverageOf`** (`lib/models/rules/ocpt_budget_financing.dart`)
  is drawn live at the foot of the resources tree, as a two-tone bar: a lighter tone for everything
  **promised** (received plus what is only expected), a solid tone on top for what has **really**
  arrived. It reads the needs side tax-inclusive **always**, whatever the header's own basis toggle
  shows elsewhere — money coming in is always read tax-inclusive, and comparing an excluding-tax
  quote against a tax-inclusive resource would compare two different figures while looking like it
  compared one. The band is **withheld whole** rather than drawn empty while the quote holds no line
  at all: a plain `resources ≥ needs` reading would otherwise declare the financing plan sufficient
  against a quote nobody has begun, exactly the claim `Consumed` used to refuse for an account with
  no quote.
  **`OcptBudgetNeedsResourcesBalance`/`ocptBudgetNeedsResourcesBalanceOf`** is the older reading, and
  it stays exactly as it is: a **three-way** verdict — no quote yet, covered, or short by an amount
  — rather than the two-tone bar's own lighter/solid split. It is drawn live on the dashboard's
  own balance band (see "The dashboard" above), and it is also what the
  financing-plan and financial-report PDF exports read for the very same comparison, worded there for
  a document rather than a screen. The two bars answer different questions off the very same two
  figures, needs and resources, and neither is a second way of computing the other's.

## The detail panel is one panel for seven kinds of row

- `OcptBudgetDetail` (`ocpt_budget_detail.dart`) is the right dock's own `Inspector` tab, once and
  for all: a single panel, polymorphic on `OcptBudgetState.selection`, switching over every
  `OcptBudgetSelection` variant — account, quote line, commitment, entry, resource, revenue,
  receipt. Every variant draws the same grammar, top to bottom: a breadcrumb up to the chip the row
  lives under, the object's own name and amount, a small stepper of its states, the figures that
  make it up, the outstanding amount in large type, one primary action and at most two secondary
  ones. The table says where things stand; the detail panel says where they come from and what to do
  next. **A breadcrumb resolves through the header's own segment labels, never a name of its own.**
  An account's own breadcrumb is the `Expenses` chip's own segment label; a resource's and a
  taking's both open on `Resources`'s, a resource's own second segment naming its group, a taking's
  the `Takings` family — every gesture on a taking (create, edit, receipt, reorder, delete, select)
  lives in the resources tree's own `Takings` family (see "The resources tree folds the takings in"
  above), so a taking's breadcrumb follows the gestures rather than a name of its own. A quote
  line's, a commitment's and an entry's climb through their own account instead, exactly as before.
  - A **account** draws no stepper at all but a **proportion bar** in its place: paid then committed
    over a fixed-width track, the overrun eating the end of the track in red, a tick marking where
    the quote fell — fixed width so two accounts stay comparable. It replaced the
    `Estimated · Committed · Paid` chain an account used to draw, whose three steps all lit at once
    said a lifecycle a single account never passes through. Its primary action is `Add`, opening a
    fresh quote line; a secondary offers `From breakdown`.
  - A **quote line**'s stepper is the same three words, its reached count following whether the
    line has been promoted and settled. While it has **not** been promoted, its primary action is
    **`Pay {quoted total}`** (`onLinePayDirectlyRequested`) — the common gesture, a cost quoted and
    then paid — with `Commit this line…` and `Delete` as its secondaries; the pay creates the
    commitment transparently behind the payment (see "A quote line is paid directly, the commitment
    made for it" below). Once promoted it reads `Pay {outstanding}` while still owed, and none once
    settled — mirroring "A quote line can be promoted into a commitment" below.
  - A **commitment**'s primary action is `Pay {amount}` (`onCommitmentSettleRequested`), opening the
    capture wizard on its own money step pre-filled from it — the amount still outstanding, in the
    commitment's own tax basis (see "A commitment settles when the ledger says it is paid" above) —
    and null once settled. **A commitment naming no quote line (`ocptBudgetCommitmentIsOffLine`) draws
    the same reconciliation banner an off-line debit entry does** (`OcptBudgetOffLineBanner`, shared
    between them), above the primary action, stating the fact and the account's own overrun the same
    way — but with a **single** action, `Add to the quote` (`onCommitmentPromoteToQuoteRequested`):
    it mints a quote line from the commitment and **re-points the commitment at it**
    (`OcptBudgetJournalService.updateCommitment`, `lineId` alone), the entry that settles it left
    untouched. There is no `Move off-quote` counterpart, because a commitment always names an
    account (`budget_commitments.accountId` is non-nullable) and so can never be off-quote — the one
    asymmetry with the entry banner. Under a previewed version the text stays but the action is
    withheld.
  - An **entry**'s stepper is always fully reached; its primary action is `Edit`, its secondary
    `Delete`. **A debit naming an account but no commitment draws a banner above the primary
    action** — `entry.debitCents > 0 && entry.accountId != null && entry.commitmentId == null`, an
    off-quote spend against an account's own quote that pushes it over with no guided way back. The
    banner states the fact plainly, and, while the account is currently over its quote, by how much
    (`ocptBudgetAccountStrainOf`/`ocptBudgetVarianceCents`, the same reading the account variant's
    own proportion bar uses), and offers two ways to reconcile it, both of which clear the banner in
    one click: `Add to the quote` (`onEntryPromoteToQuoteRequested`) is "A quote line is paid
    directly, the commitment made for it" run the other way round — a quote line and a settled
    commitment are minted from the entry, and the entry itself is **re-pointed** at the fresh
    commitment (`OcptBudgetJournalService.updateEntry`, `commitmentId` alone) rather than a second
    entry being created, since the debit that settles the commitment is the one already on the
    ledger; skipping that relink would leave the commitment unsettled, adding to the account's
    committed total on top of what is already paid, exactly the double-count this whole mode
    refuses everywhere else. `Move off-quote` (`onEntryMoveOffQuoteRequested`) clears the entry's
    own account instead, admitting the spend was never quoted at all ("Off-quote spending is named,
    never hidden" above). Under a previewed version the text stays but both actions are withheld.
  - A **resource**'s stepper reads `Promised · Received`, its badge the `Dossier` fact held apart
    from the money; its primary action is `Receive {outstanding}` (`onResourceReceiptRequested`),
    withheld for an in-kind resource or once it is fully received.
  - A **revenue** (a taking) mirrors a resource, with no `Dossier` grouping and no in-kind reading:
    `Receive {outstanding}` (`onRevenueReceiptRequested`).
  - A **receipt** — a journal entry read as the sub-row it settles — shares the entry's own detail
    panel, with its stepper and breadcrumb overridden to read through the resource or the revenue it
    settles.
  **Every primary action that writes opens the capture wizard, pre-filled with the amount** — which
  is what ends the double typing the mode used to ask for: an amount typed once, into a quote line
  or a resource, is offered back rather than retyped the moment it becomes a commitment, a receipt
  or a payout.

## The right dock belongs to the view, not to the mode

- `OcptBudgetRightDock` used to draw every value of `OcptBudgetRightDockTab` whatever was on
  screen, so an account chosen in the quote went on filling the `Inspector` over the logistics and
  the revenue sharing — pages that have nothing to do with an account and never put one there.
- The tab is now offered only where there is something for the detail panel to show:
  `ocptBudgetViewHasInspector(view, toolsView)` (`lib/types/ocpt_budget_view.dart`) answers **false
  for `dashboard` and `tools › logistics` alone**. `expenses` and `resources` each select something
  of their own — an account, a line, a commitment or an entry on the first, a resource or a taking
  on the second — and so does the tools drawer's own `cashFlow` (an entry) and `sharing` (a revenue
  or a share), so the predicate reads true for every one of them. **`dashboard` answers false
  because a dashboard row is a link to where the thing is worked on, not a selection of its own** —
  see "The dashboard" above for the whole of that argument. **`tools › logistics` answers false
  because it selects nothing at all**: it is not a stage of anything, and reads no row the detail
  panel could ever open on.
- **Withheld, not disabled**, the standing rule for an affordance without a subject. `Versions` and
  `Help` are offered everywhere, so the dock never has an empty tab bar.
- A stored `Inspector` preference **is not overwritten** where it cannot be honoured: the dock
  draws `Help` instead and leaves `OcptBudgetState.rightDockTab` alone, so a reader who left a view
  on the inspector comes back to the inspector rather than to whatever the other view showed them.
- **The header's own chip drops the detail panel's own selection as it switches view**
  (`OcptBudgetViewSelectedEvent.clearSelection`, true only there; the second segmented switch does
  the same for the tools drawer). The object a reader had open belonged to the view they are
  leaving, so the Inspector greets the new view empty (`OcptBudgetDetailEmptyState`) rather
  than still showing, say, an account on the takings page. **Every gesture that switches the view
  *and* selects in one move keeps `clearSelection` false** —
  `OcptBudgetDashboardView._handleAccountOpened`, `_handleLineShowCommitmentRequested` — since
  clearing would otherwise wipe the very selection they just made, whichever order the two events
  happen to run in. The filter (`filterAccountId`) and the
  expansion (`expandedNodeIds`) are the mode's, not the detail panel's, and are untouched by the
  switch.

## Selecting an account and filtering by one are two different facts

- They used to be one field. `OcptBudgetState.selectedAccountId` drove both the right dock's
  inspector *and* the cash book's filter, so **clicking a row in the quote silently narrowed a
  view the reader was not looking at** — they found out on arriving at the journal, where the only
  notice was a caption inside its own top band and the only way out an unlabelled `Remove filter`
  button sitting in a row of figures.
- **`selectedAccountId` is now a plain getter, folding onto `OcptBudgetSelection`** — it answers an
  account id only while `state.selection` is an `OcptBudgetAccountSelection`, and drives the detail
  panel and the row's own highlight, and narrows no view. `OcptBudgetState.filterAccountId` is the
  mode's own filter, written by **two controls**, each doing one half of the job — the `⋮` menu of a
  row in the `expenses` table sets it (`OcptBudgetCostTracking.onAccountFilterRequested`), the
  header's own tag clears it — and honoured by **`expenses` alone**
  (`ocptBudgetViewHonoursAccountFilter`, `lib/types/ocpt_budget_view.dart`), the one view left that
  still draws an account-keyed row. The left dock this used to also live in
  (`OcptBudgetAccountDock`, `budgetLeftDockFraction` with it) is gone — see "The mode's own shape"
  above and `OcptBudgetMode`'s own class doc comment: this mode carries no left dock at all.
- **The header's own tag is the filter's indicator, not its picker.** It draws **nothing at all**
  while `filterAccountId` is null — a control announcing `Every poste` all day is exactly what the
  retired breadcrumb was faulted for — and becomes a small removable tag naming the account the
  moment one is set, its own `✕` its only gesture (`_OcptBudgetAccountFilterTag`). Sitting in the
  header, it is on screen whatever chip is active, which is the whole point: one place to see a
  filter, one place to remove it, even from a chip the filter does nothing on. The same predicate
  (`ocptBudgetViewHonoursAccountFilter`) also governs the simplified/detailed switch, which reads an
  account-keyed row's own name exactly as the filter narrows account-keyed rows, and is offered
  alongside it, on `expenses` alone.
- **The other three chips cannot honour it, and the tag says so by staying put rather than
  disappearing.** `resources` and `tools` read tables that carry no account at all — the financing
  plan `budget_resources`, the logistics the schedule and the defrayals, the sharing
  `budget_revenues`/`budget_shares` — and even the drawer's own `cashFlow` page, which reads an
  account same as `expenses` does, refuses the filter on principle: a bank statement reads across
  the whole account, not one category of it (`OcptBudgetCashJournal`'s own doc comment). `dashboard`
  cannot either, for a reason of its own rather than theirs: it is the whole project's standing
  reading, and narrowing it to one account would leave nothing on it but that account's own row, its
  tiles silently disagreeing with the ones the reader saw a second ago on `expenses`
  (`ocptBudgetViewHonoursAccountFilter`'s own doc comment). The header's own tag keeps naming the
  account on every one of them regardless — the filter is still set, and returning to `expenses`
  brings it straight back.
- **The narrowing happens in the mode, not in the view.** `OcptBudgetMode` hands
  `OcptBudgetCostTracking` the already-filtered list, so `expenses`'s own `Total` row is the total
  of what is on screen — the only honest thing it can say. `tools › cashFlow` draws no exception any
  more: it never receives a filtered list at all, since it honours no filter — see "The journal's
  balance is the whole journal's" above.
- The filter is reconciled against every fresh snapshot exactly as the selection is: deleting the
  filtered account clears it, rather than leaving the mode showing nothing under a chip naming an
  account the project no longer has.

## The capture wizard is the daily gesture

- `OcptBudgetNewDialog` (`ocpt_budget_new_dialog.dart`) replaces the capture band that used to sit
  atop three views and takes **creation** over from `OcptBudgetEntryDialog`, which stays on as the
  reduced dialog that only ever **edits** an entry already on the books — its own former step 1 and
  its matching gone, since only creation ever drew them. Every working surface's own header now
  carries
  **one trailing button, `+ New`** (`OcptBudgetHeader.captureLabel`), the same word in the same
  place on all five routes — `dashboard` and `tools › cashFlow` included, which carried none before.
  The button opens step 1 with the current route's own document promoted to the top and its first
  answer pre-selected, so the frequent gesture is one click and everything else one scroll away; the
  dashboard, working on no single document, promotes nothing and pre-selects nothing. The only
  creation control that stays out of the wizard is `+ Poste`, an account being a container that
  carries no money of its own. Under a previewed version the button is withheld whole, never
  disabled.
- **Step 1 is filtered by the route it opened from, by the direction money moves — transverse to
  the families** (`_wizardGesturesForView`, `ocptBudgetGestureFlowsOf`). `Expenses` offers every
  gesture that makes money go out whatever family it sits in — the quote's own three, the four
  debits, and the free-direction `Autre mouvement`; `Resources` offers every gesture that brings
  money in — the three planned incomes, the two receipts, and `Autre mouvement` again; the drawer's
  `cashFlow` offers the whole `cashMovement` family, `logistics` its defrayal, and `sharing` its
  participant **plus `Le film a rapporté de l'argent`** (`recordTakingReceipt`) — the split is of
  what the film earns, so recording a taking belongs where that money is divided up. The
  **dashboard filters nothing**. A family with no offered gesture draws no heading,
  and a **removable tag** at the top names the filter (`Filtré : <route>`) with a `Tout afficher`
  action beside it — the mode's own account-filter tag idiom — that **lifts the filter whole**,
  after which every family is shown in the plain natural order, the quote first, exactly the
  dashboard's own unfiltered step 1. `Autre mouvement` shows under `Expenses`, `Resources` and
  `cashFlow` alike, since its direction is the reader's to pick. The promotion above still orders
  the filtered list: the route's own family leads it, its first gesture pre-selected.
- **Three steps, or two** (`ocptBudgetGestureStepCountOf`). Step 1 offers the **fifteen answers** of
  `OcptBudgetGesture`, grouped under the **five document headings** of `OcptBudgetGestureFamily` —
  `Le devis`, `L'argent qui a bougé`, `Le plan de financement`, `Les défraiements`, `Le partage des
  recettes` — the very headings the mode's own chips already read, never accounting terms, and each
  answer carries its own hint line, the sentence a first-time reader actually reads. Step 2 asks what
  the movement attaches to, for every gesture that attaches to anything (`OcptBudgetGestureAttachment`),
  showing the figures needed to choose — a resource states promised, received and outstanding — and
  offering to create the missing object in place. A gesture attaching to nothing has no step 2, and
  **the step counter says so**: `Étape 1 sur 2` where that is the truth. Step 3 is the money, or the
  form.
- **The breakdown selector files each element under its own account, on step 3.** `From breakdown`
  (`addQuoteLinesFromBreakdown`) attaches to nothing on step 2 — it is a **two-step** gesture —
  because a single account answered up front would be the very question its own selector replaces:
  every checked element carries its own account picker beside its quantity, so two elements of one
  selection can land in two different accounts. A `File all under` control at the selector's own
  head fills every row at once — the common case, and what the old single-account step used to do —
  and clears any per-row override as it does, since "file all under X" is a promise about every row;
  a row not given one of its own inherits that bulk default
  (`OcptBudgetNewBreakdownSelection.accountFor`). The `Create N lines` button is withheld until
  **every** checked element resolves an account, its own or the default: a line with no account is a
  row the quote has nowhere to file. `OcptBudgetNewLinesFromBreakdownOutcome` carries the account
  per line rather than one for the batch, and `ocptBudgetApplyNewOutcome`
  (`budget_wizard_flows.dart`) dispatches one `OcptBudgetLineCreatedFromElementEvent` per line
  naming it — the event always took its own `accountId`, so nothing downstream had to change.
- **Step 3 speaks one label idiom throughout** — the label above, the field dense, the way the
  sheets already do — the fix for a row that used to mix an external label over a dense
  `InputDecorator`, a floating internal label and a bare external one, which is the whole reason
  nothing lined up. `OcptPersonSheetDateField` is untouched: the resources mode uses it too, and the
  fix stays inside the wizard.
- **`OcptBudgetEntryNature` stays the nature of a *movement* only** — its seven values (`expense`,
  `financing`, `revenue`, `payout`, `repayment`, `other` and `personReimbursement`), wrapped by the
  seven `cashMovement` gestures. `other` is the one that still asks its own direction, the other six
  fixing theirs outright (`ocptBudgetEntryNatureDirectionOf`): agios go out, a regularisation can
  come in, and a credit naming neither a resource nor a taking would otherwise have no nature to be
  typed under — exactly the movement `tools › cashFlow` exists to hold. `repayment` writes money
  leaving the account against a financing resource, the same link `financing` names the other way,
  which is why `ocptBudgetEntryNatureOfLinks` reads the direction as well as the link when it infers
  a nature back from an existing entry.
- **When step 1 is shown, and when it is skipped.** The `+ New` button opens step 1 with the
  promoted answer selected, `Continuer` one click away; the dashboard opens it with nothing picked.
  A **contextual shortcut** — a row's `⋮`, a detail panel's action — opens the wizard already
  knowing both its gesture and its link, and so skips straight to step 3: settling a commitment,
  recording a receipt against a named resource or taking, paying a named participant, reimbursing a
  named person all carry `entryPrefill`; committing a quote line carries `commitmentPrefill`.
  **Editing** an existing entry does not open the wizard at all — it opens `OcptBudgetEntryDialog`,
  the reduced edit dialog, which reads the entry's own nature there off whichever of its link fields
  is set. The trail above steps 2 and 3 recalls what has been answered, ending in a `changer` link
  back to step 1, and **every answer already given survives going back and forward again** —
  switching the gesture keeps whatever the later steps had collected.
- **The reconciliation strip is the *matching* now, on step 3, and only while creating.** The moment
  the amount and wording are typed, `ocptBudgetMatchSuggestionsOf` (`lib/models/rules/ocpt_budget_match.dart`,
  pure) ranks what the draft could settle — the commitments still owed and every live defrayal on a
  debit, the resources and takings still short on a credit — in the same order it always has: **exact
  amount first**, then **date proximity** (a 7-day window; a candidate with no date sorts after every
  dated one), then **wording overlap** (a folded, diacritic-insensitive word-set intersection). A
  candidate agreeing on none of the three is dropped. Its title says what accepting will **do** —
  `This entry will settle:` — each offer carries the reasons it was ranked (`same amount`, `same
  day`, a shared word), and **the other candidates are all reachable, `None of these` included**:
  proposing without allowing a different answer is being wrong in silence.
- **Reconciliation is opt-in: nothing is pre-selected** (`_selectedSuggestionIndex` is null until the
  reader picks). Pre-selecting the top candidate would reroute the movement into settling it the
  moment the reader saved without looking — a repayment pre-filled against a contribution would settle
  a same-amount défraiement instead, its debit then naming no resource so the sharing view's own
  `repaid` never moves; a fresh taking would be absorbed into an existing row rather than minting its
  own, invisible everywhere it should have appeared. The strip proposes; until the reader chooses, the
  movement is written exactly as its own gesture says.
- **Accepting an offer attaches it to the draft, it does not write.** The wizard returns the plain
  draft and the accepted suggestion together (`OcptBudgetNewOutcome`) rather than turning either into
  a write itself — see "Money is added in one way, reached through several doors" below for where the
  write happens and why. **Editing draws no matching at all**: there is no event that both updates
  an existing entry and settles a commitment as one write, mirroring the band the wizard replaced,
  which only ever created.

## Money is added in one way, reached through several doors

- **Exactly two events ever write a `budget_entries` row**: `OcptBudgetEntryCreationConfirmedEvent`
  and `OcptBudgetCommitmentSettlementConfirmedEvent`, the second naming the commitment it settles
  alongside the very same fields the first collects. Every door the mode offers converges on one of
  these two, never inventing a third. The wizard's own step-3 save returns an `OcptBudgetNewOutcome`
  that `ocptBudgetApplyNewOutcome` turns into a write, whether it was opened from the `+ New`
  button or pre-filled by a contextual shortcut — a resource's `Record a receipt`, a taking's
  `Receive`, a commitment's `Pay`, a share's `Record a payout`, a person's `Reimburse`, reached from
  a row's own `⋮` menu or a detail panel's own primary action. When that outcome carries an accepted
  **matching** offer, `_handleEntryWizardSuggestionAccepted` dispatches straight to whichever of the
  two events the matched candidate needs. A reader never sees three different write paths — they see
  one shape of movement, reached however is fastest for the gesture at hand.
- **Recording a taking mints its own, from one amount and a label.** `Le film a rapporté de
  l'argent` (`recordTakingReceipt`) — a sale, a prize, a screening just paid — used to attach to a
  taking on step 2, making the reader pick one and then retype its amount. It now carries **no
  attachment step at all** (a two-step gesture): step 1 goes straight to the money form, and the
  single amount and label typed there mint the taking behind the credit, **fully received**, on
  `OcptBudgetEntryFormFields.newRevenue` — the bloc creates it through the same two service calls
  `OcptBudgetRevenueCreationConfirmedEvent` uses (`_createNewRevenueOf`), so a taking born this way
  is byte for byte one born in the resources tree; the door differs, the row never does. A contextual
  **`Receive`** on an existing taking still pre-fills the wizard with its `revenueId` and mints
  nothing — that shortcut receives against the taking already there — and if the typed amount matches
  a planned taking the **matching** offers it, so the one-shot never quietly duplicates a taking the
  reader had already planned.
- **A financing resource and a sharing participant still create in place on their own step 2**
  (`New resource…`, `New participant…`, opening the very dialog the plan trees open), the object
  travelling back on `OcptBudgetEntryFormFields.newResource`/`.newShare` the same way the taking's own
  used to — held as a **sentinel value**, not an id, since no row exists until the movement is saved,
  and never leaving the wizard. These stay the door for the objects a single money form cannot fully
  state (a resource carries a group and a status a receipt does not); a taking, needing only an
  amount and a label, no longer does.
- The rule the help panel states in one line, and the reason there is no further way: **a taking or
  a financing resource is an expectation; a journal entry is a movement.** The first says what is
  owed to the film, the second says what the account has actually seen.

## A travel defrayal is priced by a scale, and remembers only the number

- `OcptBudgetAllowanceDialog` draws a **mileage-scale dropdown in place of the unit price** while
  the nature is `travel` and the project names at least one scale
  (`budget_mileage_rates`). Picking a scale writes its own rate into the amount the form submits;
  `Free amount…` hands the plain field back **under the dropdown, never in place of it**, so a
  reader who picked a free amount by mistake can pick a scale again. A project naming no scale at
  all gets no dropdown — an offer whose only entry is `Free amount…` explains nothing — and a hint
  under the field says where scales come from instead.
- **What is stored is the amount, never the scale.** `budget_allowances` has no `mileageRateId`
  column and will not grow one: a scale corrected next year must not silently reprice a defrayal
  already paid. The dialog re-derives which scale is showing by matching the stored rate against
  the project's own scales when it opens, which is a display concern and dies with the dialog.
- The `Use this person's own rate` button, which fills the commute distance *and* the rate from the
  person's own record, now also lands the dropdown on the very scale it copied, so the two controls
  never disagree about what is pricing the trip. It needs an explicit `ValueKey` to do it:
  `FormFieldState.didUpdateWidget` does not re-read `initialValue`, so a value changed in code
  would otherwise leave the field showing the old scale over a new amount.

## The alerts compute themselves, and ask for no threshold

- `ocptComputeBudgetAlerts` (`lib/models/rules/ocpt_budget_alerts.dart`, pure) raises exactly two
  kinds of alert, and both are read straight off arithmetic the mode already has rather than a
  figure typed in on purpose for the alert's own sake: an account whose paid plus committed already
  exceeds its own quote (`ocptBudgetAccountStrainOf` answering `over`, paired with
  `ocptBudgetVarianceCents`'s own figure), and the cash projection (`ocptBudgetProjectionOf`, opened
  at the journal's own balance over the unsettled commitments) going negative, at the date and by
  the amount its own first negative step already says. The mockup's own 1,500 € cash floor is
  deliberately not a third alert: it was calibrated by nobody, and it is not the app's place to
  advance a figure nobody here validated — the same argument `minimumRestMinutes` already settled
  for a single column, applied here to a whole mode.
- **Both alerts now draw as cards on the dashboard, and nowhere else** — the header's own alerts
  band (`_OcptBudgetHeaderAlertBand`) is deleted outright, not merely moved. The `Tableau de bord`
  chip carries a **count badge**, a number rather than a dot: two overspent accounts and one
  strained cash balance are not the same news as one, and a dot would only ever say that *something*
  was wrong, never how much of it there is. The badge is **withheld outright**, never drawn as an
  empty pill, while `alerts` is empty, and is announced through `Semantics` with a plural-aware
  label (`tr.budgetHeaderAlertCountSemanticsLabel`) rather than left to a screen reader to guess at
  a bare number sitting beside a chip's own label.
- Each alert card offers exactly one action back into the data it is about, never a dismiss, since
  the alert is not a notification to clear, it is a standing fact about the project that stays true
  until the underlying figures change. An account over its quote reuses the very gesture a dashboard
  account row already makes (`OcptBudgetDashboardView._handleAccountOpened`): it selects that
  account and switches to `expenses` in the same gesture, exactly as "The dashboard" above already
  argues for an account row in general — the alert itself sits on a read-only summary, never where
  an account is actually worked on. The cash projection going negative switches straight to
  `tools › cashFlow` (`OcptBudgetDashboardView._handleCashAlertActionRequested`), the very statement
  its own projection now scrolls under, as `À venir` — see "The journal scrolls rather than losing a
  column" below for where that projection draws today.

## The voucher

- `OcptBudgetJournalService._nextVoucherNumber` mints an entry's own accounting reference the
  instant `createEntry` runs — `J-001`, `J-002`, …, growing past three digits rather than wrapping —
  scanning every voucher number ever minted, tombstones included, so a number is never reused even
  once the entry that carried it has since been deleted and some paper trail elsewhere still names
  it. It is **deliberately not localized**: a voucher number is stapled, physically or figuratively,
  to a receipt or an invoice, and has to read the same whatever language the UI happens to be shown
  in that day — the same reason every service under `lib/managers/` stays free of `Tr`. Editing an
  entry can retype it, since a user may need it to match a paper trail the minted reference doesn't;
  creating one cannot, the number belonging to the service that mints it.
  The voucher **file** is a different thing entirely from the voucher **number**: a till receipt, an
  invoice PDF, a bank slip, referenced by path rather than embedded (ADR 0013), through
  `assets.budgetEntryId` and the new `OcptAssetKind.receipt` — there is no `receiptAssetId` column
  on `budget_entries` itself to keep in step, for the very reason an account keeps no `quotedAmount`
  column: a second copy of the same fact is a second place for it to drift from the first.
  `OcptBudgetJournalService.setEntryReceipt` tombstones whichever voucher an entry already
  referenced before recording the new one, since an entry has at most one and a row nothing points
  at any more is an orphan, not history worth keeping — and the file itself is never touched by
  either a replace or a `clearEntryReceipt`, ADR 0013's own reading of a missing path as a normal
  state applying to a voucher exactly as it does to a permit or a photo.

  The voucher is a document of the project like a release or a permit: elsewhere until somebody
  downloads it, from the entry dialog's own line (`resources.md`, "The files of documents"), and the
  journal's marker tells whether it is here, elsewhere or missing.

## The one deliberate divergence: picking a receipt

- The capture wizard and the reduced edit dialog (`OcptBudgetEntryDialog`) each resolve
  `globalGetIt().get<FileSelectorManager>()` directly, in their own `_pickReceipt`, rather than
  dispatching a bloc event the way every other file pick in the app does
  (the resources mode's own photo and document pickers write the instant a file is chosen, because
  that gesture has no `Save` step of its own to defer to). Both are built the other way round:
  every other field they collect — the label, the amount, the tax basis, the VAT override — is
  gathered locally and written once, on confirm, and a receipt pick is no different in kind, only in
  the fact
  that it happens to involve a file. Calling the manager here is a plain read of a path the OS
  dialog already reports, with nothing to decode and no `assets` row to mint on the spot: the
  actual write — minting or tombstoning that row — happens in the very same bloc handler that
  creates or updates the entry, once `Save` is pressed, exactly where every other field's write
  already lands. Routing the pick itself through an event first would buy nothing but an extra
  round trip before the dialog even knows whether the user will keep the entry at all.

## A resource is received by being named, and a rate is nobody's to seed

- `budget_resources` carries **no `receivedCents` column**, and that is the third time this mode has
  refused the same shape for the same reason: an account keeps no `quotedAmount` and a commitment
  keeps no `settled` flag, because a stored second copy of one truth has to be kept in step by a
  write nobody can guarantee never to forget. What has come in against a resource is the sum of the
  `budget_entries` **credits** naming it through `budget_entries.resourceId`
  (`ocptBudgetReceivedByResourceId`, `lib/models/rules/ocpt_budget_financing.dart`), read through
  `ocptBudgetEntryCreditCentsOf` like every other movement rather than off `creditCents` raw, so a
  resource whose entries are missing the rate they would need is *covered-but-incomplete* rather
  than wrong. That link is also what makes `resourceId` earn its place: the resources tree's own row
  menu offers **`Record a receipt`** (`tr.budgetFinancingRecordReceiptAction`), and the detail
  panel's own primary action on a resource, `Receive {outstanding}` (`onResourceReceiptRequested`),
  do the same thing two ways — mirroring the commitment's `Pay` exactly, opening the capture wizard
  on its own money step pre-filled as a **credit**, dated today, for whatever is still outstanding,
  with the resource already named, so a receipt can never exist as a figure with no movement behind
  it. **`Record a receipt` is withheld — never disabled — once a resource is fully received
  (received `>=` amount) and on any in-kind resource at all, entered or not.** A contribution in
  kind is valued rather than collected (see "The resources tree folds the takings in" above), so no
  cash will ever move for it and the gesture has nothing to offer; a resource whose received total
  already meets its own amount likewise has nothing left to receive, though a **partially** received
  one keeps offering it — several instalments landing against the one resource is the ordinary case,
  not an edge one. **`Undo the last receipt`** is the way back: a row's own `⋮` menu entry, offered
  once a resource has received anything at all, it resolves the most recently recorded live credit
  naming that resource
  (`ocptBudgetLatestReceiptEntryIdOf`, `lib/models/rules/ocpt_budget_financing.dart`, reading
  [entries] in the very same chronological order the journal itself is loaded in) and, once `OcptConfirmDialog`
  confirms it, dispatches the very same `OcptBudgetEntryDeletionConfirmedEvent` the cash book's
  own `Delete` already uses — tombstoning the entry (ADR 0010) rather than a second delete path of
  its own, and never un-receiving the resource through any figure of its own, since
  `budget_resources` stores none.
  **A debit naming a resource is deliberately not subtracted.** Repaying a reimbursable contribution
  does not un-receive it — the money did come in — and what a production has paid back is the
  revenue-sharing document's own subject, not a correction to this figure. This is also why `Undo the
  last receipt` only ever considers a **credit**: undoing a repayment debit is not what the gesture
  is for.
  `budget_resources` carries **no money triple** either: a financing resource is money coming in,
  which "Money that has moved is read tax-inclusive, always" (above) already settles once for the
  whole mode.
  `budget_mileage_rates` exists for the symmetrical reason: **this app states no regulatory figure
  of its own.** A mileage scale depends on the vehicle and on the country, and the app ships in more
  than one — the very argument `project_info.minimumRestMinutes` already settled for a single column,
  applied here to a whole table. So no scale is seeded, not even a greyed example, and the project
  settings page's own rates card says as much rather than pre-filling anything. The rate is stored as
  `ratePerKmMilliCents`, in **thousandths of a cent** per kilometre (`0.529 €/km` is `52900`), read
  and written by `ocptMileageRateMilliCentsOf`/`ocptMileageRateTextOf`
  (`lib/models/rules/ocpt_mileage_rate_amount.dart`) rather than by `ocptCostCentsOf`: a real scale
  is quoted to three decimals, and whole cents cannot state the figure the user has in front of them
  — which is the money rule at the top of this file, applied to a rate.

## A defrayal is typed, never deduced

- The logistics view used to compute what a traveller costs as **one return trip per day of
  presence**, from their own home-to-set distance and their own mileage rate. A real shoot does not
  work that way, and the product owner said so plainly: somebody travels in on the first day, is
  housed near the set for a fortnight and travels home on the last; somebody else is defrayed for
  two journeys out of fifteen days; technicians claim expenses too, not only the cast. None of that
  is derivable from a presence.
- `budget_allowances` is therefore a **synchronised table of typed rows** — a person (nullable, the
  way `budget_shares.personId` is), a nature (`OcptBudgetAllowanceKind`: travel, accommodation,
  meal, other), a wording, a date and an optional end date for a stay, a `quantityMilli` and a
  `unitAmountMilliCents`. `OcptProjectVersionCodec` captures it in all three of its required
  places, at payload format 1, like every other synchronised table.
- **The mileage scale did not become useless, it became a pre-fill.** Opening the dialog on a
  person whose `commuteKmMilli` and `mileageRateId` are known offers that distance and that rate
  already filled in; changing either is an ordinary edit, and neither is read again afterwards. The
  rate suggests, it never decides — the same register "A resource is received by being named, and a
  rate is nobody's to seed" already argues for the scale itself.
- `unitAmountMilliCents` is in **thousandths of a cent** for `budget_mileage_rates`' own reason: a
  published scale reads 0,529 €/km, which whole cents cannot state. `ocptBudgetAllowanceAmountCents`
  multiplies then rounds **half up once, at the very end** — 168 km at that scale is 88,87 €, which
  rounding the rate first would have turned into 88,90 € or 88,04 €. Totals round **each row before
  summing**, never the sum: each row is a figure somebody is actually owed, and rounding the total
  instead would leave the printed rows disagreeing with the printed total by a cent nobody could
  account for.
- **No money triple**, for the third time this mode makes that argument: a defrayal row is what the
  provisioning reads to write a quote line, and it is that line which carries the tax basis and the
  VAT rate. Asking for the VAT twice would be asking the same question in two places.

## The journal scrolls rather than losing a column

- The cash book's table gives every column but `Label` a fixed width, and `Label` takes what is
  left. Below the sum of the fixed ones the flexible column was driven to **nothing** and the row
  overflowed its frame: with the right dock open on a laptop screen the wording of every entry
  disappeared outright and the balance column ran off the edge, clipped rather than striped, since
  a release build draws no overflow banner.
- The table is therefore laid out at `_ocptCashJournalMinTableWidth` (984 = 728 of fixed columns +
  24 for the row's own inset + 232 for the wording) whenever the slot is narrower, and **scrolls
  sideways inside its own frame**.
  The header and the rows sit in the same scroll view, since they share those fixed widths and
  scrolling either alone would slide the figures out from under their own headings. No column is
  dropped and none shrinks: what does not fit is scrolled to, which is the treatment the rest of the
  app already gives a table too wide for its slot.
- **Every one of these wide tables scrolls under an always-visible horizontal scrollbar**
  (`OcptHorizontalScrollView`, `lib/ui/widgets/`): the cost tracking's amount pane, the cash book,
  the financing plan and the two logistics matrices each wrap their horizontal scroll in it, so a
  table wider than its slot says so with a bar the reader can see rather than a scroll to be found
  by accident. It owns its own `ScrollController` — a `Scrollbar` with `thumbVisibility` needs one
  to attach to — and takes its colour and radius from the theme's own `ScrollbarThemeData` like
  every other surface, overriding only its **thickness**, drawn thinner than an interactive
  scrollbar because a bar on screen the whole time has to sit quieter than one shown only while
  scrolling. The cost tracking's own pane keeps its pinned identity column, so its bar
  sits under the amount pane it scrolls, at the foot of the rows rather than pinned to the frame —
  the pane nests its horizontal scroll inside the one vertical scroll the fixed-row-height design
  keeps both panes aligned with (this file's own reading above), and pinning it to the frame would
  need the shared scroll controller that design deliberately does without.
- **The statement closes on its own row rather than opening under a band.** The journal used to
  carry a top band stating the whole ledger's debit, credit and balance, pinned above whatever the
  reader had scrolled to; only the balance survives the move, in
  `OcptBudgetCashStatementFooterRow`, at the foot of the last drawn entry — the honest place to
  state a running figure, since a balance read off a band pinned above a scrolled table invites
  comparing it against rows no longer on screen. It closes on the last drawn entry's own date,
  never today's: a statement closes on its last movement, not on the day somebody happened to open
  the page.
- **Under the statement, `À venir` reads the account's future rather than its past** — one row per
  unsettled commitment, in `ocptBudgetProjectionOf`'s own due-date-first order
  (`lib/models/rules/ocpt_budget_projection.dart`), then a footer naming the total falling due and the
  balance the account would hold once it has, printing in the error colour once that balance goes
  negative. It draws only while at least one unsettled commitment exists, and carries no empty state
  of its own — a project owing nothing simply has no second card. A row is selectable, never a
  write: it opens the right dock's detail panel on the commitment, which is where it is edited or
  settled, and it carries no `⋮` menu of its own — `Modifier`/`Supprimer`/`Payer` live in the detail
  panel and only there.
- **Both sections scroll together**, as slivers of one `CustomScrollView`, under the one fixed
  header row above them: two independent scroll areas would let a reader scroll the statement while
  `À venir` stayed put, which is not a statement any more.

## A stacked pane states its height, it does not take a share of one

- The logistics draws **two panes**, side by side while the centre is wide and stacked once it is
  not. Stacked, each pane used to take an `Expanded` share of the height — three fifths and two.
  That works while the view is tall and fails silently once it is not: a share smaller than the
  pane's own heading band plus its card's chrome (padding, header row, dividers, total row) leaves
  the `ListView` **nothing at all**, so the table prints its header and its total with no row
  between them, and past that the pane spills over whatever sits under it. A release build paints no
  overflow banner, so what a user sees is a table that has quietly lost its content and a heading
  printed over another one.
- Stacked, a pane therefore **states its own height**: its heading band takes the height it needs,
  and its card is sized by its rows — between two and eight of them, so a two-line table is not
  given a page and a thirty-day shoot does not make one — and **the view scrolls** when the two
  panes together are taller than it. This is the same answer the tables already give sideways, one
  axis over.
- Side by side, both panes still take the whole height, floored at 320 px: under that the pair
  scrolls rather than being crushed, which is the same rule stated for a window nobody normally
  opens that short.

## An add button shows one plus, not two

- Every creation control of this mode that carries an `Icons.add` icon has a label with **no `+` of
  its own**: `Poste`, `Add`, `From breakdown`, `Entry`, `Commitment`, `Resource`. The icon already
  says what the gesture is, and a label repeating it drew the sign twice side by side.
- **The `+ ` prefix is not wrong everywhere** — it is the house convention for a *text-only*
  affordance, which is why the resources mode's own `+ Add a person` keeps it, and why the sharing
  view's own `+ Participant` footer does too: a plain `InkWell` with no icon, so the sign in the
  text is the only thing marking it as adding anything. The rule is one plus per button, wherever it
  lives.

## The word a status is called is the group's

- A financing resource's status used to be one flat list of four words shared by all three groups,
  and the product owner's objection to it is the same one that had already split `Resource` into
  three gestures: with three different ways of creating a resource, one should not be able to
  create it at a status that has nothing to do with what is being created. Asking a production to
  mark a lent camera `applied` was asking it to file a dossier at a commission that does not exist.
- The answer is **not a per-group subset of one word list**, which would have left `applied` meaning
  a filed dossier in one card and something vaguer in the next. `OcptBudgetResourceStatus` stores a
  **step** — `pending`, `agreed`, `confirmed`, deliberately anonymous — and
  `ocptBudgetResourceStatusLabel(tr, kind, status)` resolves the word from the row's own
  `OcptBudgetResourceGroupKind` **and** its step, exactly as when the group's own card was
  replaced by a family's: `OcptBudgetResourceFamily` decides which card a row draws
  in, `OcptBudgetResourceGroupKind` still decides which nine words it can be called. Nine words,
  three steps, one stored column: a subsidy is `Applied`, `Notified`, `Secured`; a cash contribution
  `Requested`, `Agreed`, `Contracted`; a contribution in kind `Promised`, `Valued`, `Signed`. In
  French, where the gender follows the group's own noun: `Déposée`/`Notifiée`/`Acquise`,
  `Sollicité`/`Accordé`/`Contractualisé`, `Convenu`/`Valorisé`/`Signé`.
- **What the three steps have in common is what makes them one enum**: a resource is first merely in
  play, then answered — a figure is on it — then held on paper. That progression is the same
  whichever group a row sits in, and it is what lets a production reclassify a resource without its
  status becoming meaningless: the step survives the change of kind and the picker simply re-words
  itself under the user's hand, which the resource dialog's own test pins.
- **Nothing is hidden or disabled by kind, and nothing needs to be.** The mode's standing rule that
  the UI carries no conditional branch on the state of the data survives this change rather than
  being spent on it: the picker always offers the same three chips, and only their words change.
  The *colour* is the step's alone, never the group's — `ocptBudgetResourceStatusAccentColor` takes
  no kind — so a contribution in kind that is signed and a subsidy that is secured read as equally
  far along, which is what they are.
- The exported financing plan reads the same words as the screen, and the same way: the labels
  object it is handed carries a map **per group** (`OcptBudgetFinancingPlanLabels.statusLabels`,
  `statusLabelOf(kind, status)`), built from the very same resolver the view uses, so a printed plan
  can never disagree with the screen about what a step is called.

## The catering is computed, the defrayals are typed, and both reach the quote

- `OcptBudgetLogistics` reads in **two opposite directions, side by side**. The left column is
  *computed*: what each shooting day costs in meals and at the buffet, off the schedule and the
  project's own two unit prices, nothing typed here at all. The right column is a **running account
  grouped by person**: a row per person carrying what they have advanced, what has come back to them
  and what is still owed, expanding onto their own defrayals and their reimbursements, over a
  total — the grammar the expenses and resources trees already speak. Each defrayal is a typed
  `budget_allowances` row, because what a production pays somebody back is not derivable from their
  presence (see "A defrayal is typed, never deduced" above); what has come back is the tax-inclusive
  sum of the debits that name the person (`budget_entries.personId`), never a stored counter, and
  what is still owed is the one taken from the other. A defrayal naming nobody is a legitimate row
  and stays a group of one, counting against the quote and against no running account. Under
  [_ocptLogisticsWrapWidth] the two stack rather than crush each other, each table has a floor below
  which it scrolls sideways exactly as the journal's own does, and stacked each states its own
  height rather than taking a share of one — see "A stacked pane states its height" above.
  `OcptBudgetFeedCard`, the "what feeds this budget" card, sits at the very top of the page, above
  both columns: each of its three rows — the breakdown, the
  schedule, the catering itself — is a title, a one-line reading and a click that only ever reports
  upward, and the logistics withholds its own catering row, since that row would only send the
  reader back to the page they are already on.
- **The view writes, and therefore carries `isReadOnly`** — it did not before, being read-only start
  to finish. Under a previewed version a person's `Reimburse` action, a defrayal's own row menu
  (edit and delete), the account picker and the provisioning button are **withheld, never
  disabled**, expressed as null callbacks by the mode and again by the view itself. A defrayal is
  created through the header's own `+ New` wizard now (`Les défraiements › defrayPerson`), not a
  button of this view's own.
- Every figure the *catering* reads is typed somewhere else, so each source gets a way back to it,
  reported upward rather than navigated here: the head counts point at the schedule, the two unit
  prices at the project settings, and a defrayed person at their own sheet in the resources mode.
  `OcptBudgetMode` turns each into a real dispatch.
- Empty state: a project holding **neither** a shooting day **nor** a defrayal shows
  `OcptWorkspaceEmptyMode` over the whole view. One holding defrayals but no schedule keeps the
  layout — there is a `+` action of this view's own to keep a heading band drawn for now.

## The logistics provisions into the quote, and never overwrites a hand

- The view used to compute figures and write them nowhere, which the product owner named exactly:
  *"il fait des calculs mais ces calculs, où sont-ils enregistrés ou provisionnés ?"* — they were
  nowhere. A band under both columns now reads `Computed here`, `Quoted on this poste` and the
  **gap** between them, and offers the gesture that closes it.
- **One quote line per nature**, never one lump: `OcptBudgetProvisionKind`'s own six values —
  catering meals, craft services, and the four defrayal natures — so the quote stays readable and
  the gap can be read nature by nature. A catering meal and a defrayed meal are two of those values
  on purpose: the first is what the production fed the unit on a shooting day, the second what one
  person is paid back for a meal it did not provide, and a quote holding both must not read the same
  word twice.
- **The target account is picked, with the CNC `Transports, défraiements, régie` as the default** —
  by its stable seeded id, and only while the project still has it. The nomenclature is seeded, not
  frozen: a production is free to have renamed, split or deleted that account, so this is a
  preference among the accounts that exist, never an assumption that one of them does. A quote
  holding no account at all says so instead of offering an inert picker.
- **Reprovisioning updates what it wrote, and reports what it did not.** `budget_lines.provisionKey`
  names the nature a line was provisioned for — a key rather than a foreign key, since the figure
  sums across every shooting day and every defrayal and no single row exists to point at — and
  `budget_lines.provisionDigest` holds `[label, quantityMilli, unitAmountCents]` exactly as the
  provisioning last wrote them. `ocptBudgetProvisionPlanOf` then reads three cases: a nature with no
  line is **created**; a line still holding what the app wrote is the app's own to **update** (or is
  left `unchanged`); and a line whose figures have moved has been **retouched by somebody** and is
  reported rather than overwritten. A figure a user typed is never silently corrected — the money
  rule of this whole mode. A line carrying no key at all is never touched: a van hire quoted on the
  same account is nobody's business but the person who typed it.
- **A provisioned line whose nature no longer has any figure is updated to nothing**, not deleted
  and not left standing: it is a line the app wrote and still owns, so leaving yesterday's travel
  total in the quote after every defrayal has gone would be the one dishonest option, and deleting
  it would take a decision that belongs to the user, who can see the zero and remove the line.
- **The plan is computed whole before a row is written**, and the counts go in front of the user in
  an `OcptConfirmDialog` opened by the mode — *n created, n updated, n left exactly as they are*.
  It is opened **not destructive**, unlike every other confirmation of this mode: provisioning
  creates and updates lines the app itself owns and never overwrites one somebody edited, so a red
  button would say something about the gesture that is not true. The plan then travels with the
  event rather than being recomputed: it is what the user said yes to.
- **The counts are worded so no number ever disagrees with its noun**: `To create: 0 · To update:
  2 · Left as they are, edited by hand: 0`, rather than a sentence that would have to read "0
  lignes seraient créées" in French. Three ICU plurals in one string would have said the same thing
  at four times the cost.
- **A provisioned line's wording follows the app's language, and reprovisioning offers to update
  it.** A line written while the app spoke English says `Catering — craft services`; switch to
  French and the next provisioning reports it as an update, because the label is part of what the
  digest compares. That is the honest behaviour rather than a wrinkle to engineer around — the line
  is the app's own, and offering to rename it into the language actually on screen is what a reader
  would expect. Nothing is rewritten without the confirmation, and a line somebody edited is still
  never touched.
- **A provisioning that would do nothing is withheld, and the band says why in its place.** The
  same plan is computed for the band as for the gesture, so the reason — the quote already holds
  everything, or every line it would touch has been edited by hand — sits beside the figures rather
  than behind a click that answers "no".

## A quote line can be promoted into a commitment, and the line stays

- A quote line and a commitment hold the same shape of fact — an account, a wording, an amount, a
  tax reading — and differ in the two things that make a debt a debt: **who is owed, and when**. So
  the quote line's own detail panel offers `Commit this line…`, which opens the capture wizard
  straight on its own commitment form (`commitmentPrefill`, the wizard's own step 3), pre-filled
  from the line with only those two left to say.
- **A promotion, never a move.** The line stays in the quote: comparing the 1,200 € estimated with
  the 1,450 € actually owed is the whole use of having both, and losing the estimate at the moment
  it becomes useful would be the wrong trade. Nothing is double-counted either — an account's
  `Quote` column reads its lines and its `Committed` column reads commitments; the two were never
  summed.
- `budget_commitments.lineId` records the provenance. **Nothing is
  ever read back off the line through it**: the commitment's amount, wording and due date are its
  own from creation, and correcting the estimate afterwards leaves the debt alone. The column buys
  exactly two behaviours — a line already promoted says so instead of silently making a second debt
  every time the gesture is used, and the promotion can be undone from the line it came from.
- The line's own detail panel therefore draws **one of two mutually exclusive states**: `Commit this
  line…`, or `Pay {amount}` as its primary once promoted and unsettled, with `Show the commitment`
  and `Uncommit` as its two secondaries; once settled, no primary action at all, with `Show the
  commitment` and `Delete` as its secondaries. Uncommitting goes through `OcptConfirmDialog` like
  every irreversible action, and deletes the commitment while leaving the quote line alone.
- **Uncommitting is withheld once a journal entry has settled the commitment**, with the reason
  written where the button was: undoing the promotion would then delete a debt somebody has already
  been paid against.
- `lineId` is **not part of `OcptBudgetCommitmentFormFields`**. The form collects what a user
  typed; the provenance is where the gesture came from, which the dialog neither knows nor asks
  about — and keeping it out leaves the dialog usable, unchanged, for a commitment that has no line
  behind it.

## The mode explains itself

- The product owner used the mode and still could not say what told three of the seven old views
  apart — a real defect the screens alone never fixed, however each one's own figures were made
  honest. `OcptWorkspaceToolbar` therefore carries a nullable `helpAction` slot, the same shape and
  idiom as `exportAction`/`dockToggles`/`saveAction`/`projectSettingsAction` (`foundations.md`): a
  mode with nothing to explain renders no button at all, and every mode but this one leaves it null.
  Clicking it dispatches the very same `OcptBudgetRightDockTabSelectedEvent` the dock's own tab row
  already sends, naming `OcptBudgetRightDockTab.help`, so the toolbar button and the dock tab are
  one gesture rather than two: opening the dock on `Help`, and doing nothing on a second click
  while `Help` is already showing: a tab selects, it never closes the dock (the dock's own `×` and
  the toolbar's dock toggle do).
  `OcptBudgetHelp` (`lib/ui/pages/workspace/modes/budget/widgets/`) **writes nothing**, exactly the
  argument `OcptBudgetLogistics` used to make for itself before it started writing defrayals, so it
  carries no `isReadOnly` flag and is offered identically under a previewed version. Its content
  follows `(OcptBudgetState.view, OcptBudgetState.toolsView)`, two fields together: switching the
  header's own chip or the drawer's own second switch changes what the panel says, with no extra
  click, since the dock stays open on `Help` across a route change exactly as it stays open on
  `Inspector` across a selection. Each route's own strings are keyed on the route rather than on the
  widget drawing it — `budgetHelpExpenses…`, `budgetHelpCashFlow…`, `budgetHelpResources…` — so the
  ARB reads in the same words the chips do, and a paragraph inserted into a route's own reading order
  renumbers that route's keys rather than being appended out of place. **The panel now prints a body
  on `dashboard` too**, the one route that carries no header button of its own to open on —
  `OcptBudgetHelp._bodyOf` works through what its own chain above already introduces instead: the
  four tiles, the needs/resources balance band and the standing alerts, each in the order the
  dashboard itself draws them. There is no paragraph for a feed card any more: the dashboard
  summarises the other views and nothing else, and a card that only ever navigated elsewhere left
  with it.
- **The two-by-two matrix is gone, replaced by the chain of states a row passes through — the
  reading survives even though the pages it once described do not.** The matrix used to cross what
  is only promised against what has actually moved, promised money coming in against money going
  out — a navigation of six sibling pages, long retired, and two of the six were never in the matrix
  to begin with. What actually happens to a row, whichever of today's six routes it is read from, is
  a small chain: an estimate becomes a commitment becomes a payment, a promise becomes a receipt.
  Every route but `tools › logistics` opens on one of three chains (`OcptBudgetHelp._chainStepsOf`),
  one cell per state, left to right, each carrying the state's own word and, under it, a short
  caption naming where that figure comes from:
  - **The expenses chain** — `dashboard`, `expenses` and `tools › cashFlow` all read it, since all
    three are that same money read at a different grain: **Estimated** (the quote) · **Committed**
    (a commitment) · **Paid** (an entry).
  - **The resources chain** — `resources` alone: **Promised** (a resource or a taking) ·
    **Received** (an entry naming it) — no hand-typed step in between, unlike the expenses chain's
    own commitment.
  - **The sharing chain** — `tools › sharing` alone: **Received** (the takings) · **Already repaid**
    (the reimbursable contributions) · **Left to share** (the agreed shares).
  Under the chain, one short sentence says how a step becomes the next; the panel's own body below
  it is the detail, worded in the plain language this file already argues for, every cross-reference
  to a figure or a label resolved as an ICU argument (`intl_utils`'s own convention, "The four
  documents" below) rather than restated by hand, so the help text can never drift from the very
  word it is pointing at.
- **`tools › logistics` draws no chain** — it is not a stage of anything a row passes through, and
  its own first paragraph says what it is instead: one column computed off the schedule, one a
  running account grouped by the person each defrayal is owed to.
- **The current step wears no extra word of its own, only a wash and a weight, and is announced
  through `Semantics` rather than drawn.** A cell's label carries a second sentence — `"{label},
  You are here"` — only while it is the reader's current one; colour alone would say nothing in
  high contrast, nothing to a colour-blind reader and nothing at all to a screen reader, so the
  meaning rides the accessibility tree instead of the paint.
- **Four chips, in the design's own order** — `dashboard`, `expenses`, `resources`, `tools` — each
  its own value of `OcptBudgetView`, and, only while `tools` is picked, a second switch beside them
  between the drawer's own three pages, `cashFlow`, `logistics`, `sharing` (`OcptBudgetToolsView`).
  **Controls are contextual, not global** — there is **no reading switch at all** to withhold or
  offer, `OcptBudgetDocumentReading` having gone with the three-document shape it read. The
  tax-basis switch is offered on the three routes whose own amounts actually follow it
  (`OcptBudgetHeader._showsTaxBasisSwitch`) — `dashboard`, `expenses` and `tools › cashFlow` — every
  other route reading money that has moved, always tax-inclusive, with nothing for the toggle to
  change. The simplified/detailed switch and the account filter both follow
  `ocptBudgetViewHonoursAccountFilter` (`OcptBudgetHeader._honoursAccountKeyedControls`):
  **`expenses` alone**, the one route left that draws an account-keyed row, and withheld, never
  disabled or captioned, everywhere else — the standing rule for an affordance without a subject.
  Every one of these is a **list-literal conditional**, not a disabled or greyed control: the widget
  the header would have drawn simply is not built.
- **No chip is worded by the simplified reading, and none should be**, exactly the argument that
  held for the old seven — real trade words retitled for a five-person crew lost their reason the
  moment the navigation itself stopped naming a stage by its trade name. What the simplified toggle
  still governs is the ten CNC account labels (`budget_postes.simpleLabel`) and the empty-state
  sentences that name the ledgers in prose: real translations of opaque trade language, unlike a
  second name for a document that already said the plain thing it was.
- **The header carries no title to shed any more — see "The mode's own shape" above — so there is
  no threshold width where one disappears.** What is left is one `Wrap` (`OcptBudgetHeader.build`)
  carrying every control, which flows onto a second line the moment the centre is too narrow to hold
  them side by side, and each switch's own segments wrap inside their own border the same way,
  mirroring `OcptScheduleHeader`'s controls. The centre narrows for a reason the header cannot see —
  the right dock opening takes roughly 580 px of it — and a plain `Row` then clips silently in
  release, which had been taking the tax-basis switch off the screen altogether. A control scrolled
  out of a clipped row is worse than a disabled one: nothing on screen says it exists.
  Every other write in the mode lands the instant it is dispatched — a tax-basis radio, a reorder,
  a delete, a creation — while the free-text fields alone (`OcptBudgetField`: an account's label and
  code, a line's label, quantity, unit, unit price and notes) ride a 2 s autosave debounce, flushed
  on the selection of an account, a line, a commitment or an entry, the account filter, a dock tab
  change, a change of view, either header toggle, an export, entering a version preview and the
  mode's own `deactivate()` (see "The blocs"). Those last paths were added after the fact and
  are the reason the mode once looked like it ignored what it was told: an amount typed in the
  cost-tracking table and followed straight by a click on another view was still sitting in the
  debounce, so that view drew the snapshot from before it and corrected itself two seconds later.
  The write was never lost; it simply was not shown. Every path that stops the typing and starts the
  reading has to flush.
  A line's VAT override is the one field with no direct mirror: an empty or
  unparseable submission reads as "leave the override exactly as it is," never "clear it," since a
  stray backspace must not silently drop an override typed on purpose — going back to inheriting the
  project's rate is its own dedicated, immediate gesture
  (`OcptBudgetLineVatRateInheritedRequestedEvent`), mirroring the project settings page's own
  `No rate` button for `defaultVatRateBasisPoints`.
  **The `Export` control opens onto four documents**, `OcptWorkspaceExportDialog
  <OcptBudgetExportDocument>` drawing one card each for the quote, the financing plan, the cash
  journal and the financial report, above the dialog's own standing project-package card — see "The
  four documents" below. `OcptBudgetBloc` also mixes in `MixinOcptProjectPackageBloc` exactly as
  every other mode's bloc does, which is what let a colleague receive this project as a portable
  `.ocptz` independently of the mode's own PDFs.

## The sharing view says what each person put in, not only what comes back

- The card used to be titled `Repaying the contributions` and `ocptBudgetRepaymentLinesOf` skipped
  every resource not marked reimbursable. On a project where nothing was marked — the ordinary
  state the day it is created — that read as an empty card, and the view showed nothing but
  percentages. The product owner reported exactly that: *"je ne vois pas la valeur additionnée que
  la personne a versée"*.
- It is now `What each person put in`, and **every** resource is grouped, in cash or in kind,
  reimbursable or not. `OcptBudgetRepaymentLine` carries the two figures apart:
  `contributedCents` is what the person gave the film, `reimbursableCents` is how much of it the
  film has to give back. `outstandingCents` reads the second, never the first — nothing is owed
  against a gift, however much it was worth — and a line with nothing owed prints
  `ocptBudgetEmptyValue` rather than `0.00`, since nothing owed is not a debt that came to zero.
- **The two halves of a contract finally meet.** `budget_resources` and `budget_shares` both name a
  person, and nothing put the two together: a reader held "Marie put in 300 €" from one card and
  "Marie has 15 %" from another and joined them in their head. A contributor who also holds a share
  now says so under their own name. Matched on `personId` alone — two rows sharing a typed label
  are not evidence of one person.
- **The card that says what is owed now offers to pay it**: `Record a repayment` opens the capture
  wizard on a debit already naming the resource, for whatever is still owed. It is the same
  facilitator the resources tree's own `Record a receipt` already is, pointing the other way, and
  it writes through the same one shape of movement — see "Money is added in one way" above.
  Withheld under a previewed version, and withheld on a contributor with nothing left owed.
- A contributor whose contributions are spread over several resources is repaid against the
  **first one still owed**. The card groups them into one debt on purpose, and asking which of
  three 100 € loans a 100 € repayment settles is a question nobody has an answer to.
- **The takings left this view for the resources tree's own `Takings` family**, where every gesture
  on one already lives; this view's own left column now holds only `Repaying the contributions`,
  which is what the view is for, and its right column holds the split of what is left — see below.

## The contributions come off the top, and no remainder is redistributed

- The order the sharing view states things in **is** the rule it exists to make legible, and
  `lib/models/rules/ocpt_budget_shares.dart` is where that order is arithmetic rather than layout: the
  takings come in, the reimbursable contributions are taken off the top, and only what is left is
  anybody's to split. `ocptBudgetReimbursableTotalCents` reads `budget_resources.isReimbursable` —
  the column the resources plan stores and the sharing view reads — and nothing there branches on
  `OcptBudgetResourceGroupKind`: an in-kind contribution counts if the user marked it reimbursable,
  which is the mode's standing rule that the code carries no conditional branch on the state of the
  data. `ocptBudgetRepaidContributionsTotalOf` is the other half of the sentence
  `ocpt_budget_financing.dart` already writes when it declines to subtract a debit naming a
  resource: this is that debit's reader, and it counts only debits against a **reimbursable**
  contribution, a debit against a subsidy being a correction or an unspent balance handed back
  rather than a repayment the sharing has to clear.
  **`OcptBudgetSharingPot.shareableCents` deducts the whole reimbursable total, not merely what is
  still outstanding.** Whether a contribution has physically gone back is a question about the
  production's cash, not about what belongs to the participants: a film that has earned 4,000 €
  against 3,500 € of reimbursable contributions has 500 € to share whether the 3,500 € went back
  last week or has not gone back at all — and reading the outstanding figure here instead would let
  a production enlarge the pot simply by delaying a repayment. What is still owed is printed too,
  in its own line of the same card, because it is a real fact; it is just not this one.
  **The `Repaying the contributions` card also details who is owed what, one line per lender, above
  the three aggregate figures it always kept.** Three aggregate figures could not answer the
  product owner's own question: if Marie lends 100 € three times over, the card had no way to show
  that she is owed 300 €, all at once, ahead of everyone else. `ocptBudgetRepaymentLinesOf`
  (`lib/models/rules/ocpt_budget_shares.dart`) groups every **reimbursable** resource by lender —
  `budget_resources.personId` when it is set, the resource's own `label` otherwise, so a resource
  naming nobody still earns its own line rather than being lumped into a catch-all, and two
  resources naming nobody but sharing the same label group together, the label being the only thing
  left to tell them apart. Each line's own repaid figure reads `budget_entries` debits naming one of
  that lender's own resources through `budget_entries.resourceId`, exactly the reading
  `ocptBudgetRepaidContributionsTotalOf` already gives the whole plan — a repayment recorded against
  any one of several resources grouped under the same lender lands on that lender's own line, never
  a sibling's. **`OcptBudgetSharingPot`'s own arithmetic is untouched**: this is a presentation
  layer over readings the pot already computes, not a second way of computing them, and the card's
  existing three-line footer (the reimbursable total, what has already gone back, what is left to
  share) stays exactly as it was, now sitting under the per-lender detail rather than being the
  whole card.
  **No remainder is redistributed.** Each participant's due is `shareableCents × sharePermille ÷
  1000`, rounded on its own, in integer arithmetic throughout — so three participants splitting a
  thousand cents in thirds are each due 333 and the missing cent stays visible. Handing it to
  whoever happens to be listed last would be the app deciding a question the participants have not.
  For the same reason the shares are **stated, never policed**: `ocptBudgetSharesPermilleTotal`
  against `1000` is a line the table prints only when the two differ, showing what the shares as
  written claim (`ocptBudgetDueTotalCents`) beside what there actually is to share, which is the
  only way a reader can see that the plan does not add up — and `OcptBudgetSharesTable` refuses to
  reject the write for the reason its own doc comment gives.
  `OcptBudgetShareSplit` is named `…Split` rather than `…Row` because `OcptBudgetShareRow` is
  already drift's own data class for `budget_shares`, and a computed reading and a stored row must
  not wear one name.

## A taking is received by being named, a participant is paid the same way

- `budget_revenues` carries **no received amount** and `budget_shares` **no `paidCents`**, and that
  is the fourth and fifth time this mode has refused the same shape for the same reason: an account
  keeps no `quotedAmount`, a commitment no `settled` flag, a resource no `receivedCents`, because a
  stored second copy of one truth has to be kept in step by a write nobody can guarantee never to
  forget. A taking's own row states what was **expected** — its date, its label, the amount and how
  far its paperwork has got — and the journal states what **arrived**: the sum of the
  `budget_entries` credits naming it through `budget_entries.revenueId`
  (`ocptBudgetReceivedByRevenueId`, `lib/models/rules/ocpt_budget_shares.dart`). What a participant
  has actually been paid is the mirror image, read off the other column: the debits naming them through
  `budget_entries.shareId` (`ocptBudgetPaidByShareId`). Both go through
  `ocptBudgetEntryCreditCentsOf`/`ocptBudgetEntryDebitCentsOf` rather than the raw columns, so a row
  missing the rate it would need is *covered-but-incomplete* rather than wrong, and both answer an
  `OcptBudgetCoveredTotal` for that reason.
  `OcptBudgetRevenueStatus` is therefore **flat and three-valued** (`expected`, `confirmed`,
  `invoiced`) and deliberately carries **no `cashed`**, which is exactly the argument
  `OcptBudgetCommitmentStatus` already makes for its own missing `settled`: a status living beside a
  figure the journal already answers would be that second copy again. A prize announced in February
  and paid in June is one row and one entry, and the resources tree tells the two apart by printing
  the expected amount as a quiet second line whenever it differs from what came in.
  The two gestures follow from the shape: **`Receive`** on a taking, reached from the resources
  tree's own row menu or from the detail panel once it is selected, and **`Record a payout`** on a
  participant, reached from the sharing document, both open the capture wizard pre-filled and
  dated today — a credit for whatever the taking still has outstanding, a debit for whatever the
  participant is still owed — exactly as a resource's own `Record a receipt` and a commitment's
  `Pay` already do, so neither a receipt nor a payout can ever exist as a figure with no movement
  behind it.
  **A debit naming a taking is not subtracted, and a credit naming a participant is not either.** A
  refunded taking and a participant handing money back are each movements of their own, and neither
  is a claim that what already happened did not.

## An in-kind contribution is valued, not collected

- **Creating a resource is three explicit gestures, one per `OcptBudgetResourceGroupKind`, not
  one.** Adding a camera that is valued is not the same gesture as adding real money that is going
  to buy the crew lunch, even though both end up as a `budget_resources` row — the product owner
  could not tell a valuation from real money through a single `Resource` button, which opened one
  form for all three kinds with no word said about which one was being created.
  A `MenuAnchor` anchored on one button replaced it, naming the three kinds (`Subvention`/`Apport
  en numéraire`/`Apport en nature` in French; the `+ New` wizard's `planSubsidy` and
  `planContribution` gestures have since taken that role), chosen over three
  separate buttons the tree's own header row has no width to spare for, and over a `Wrap` of
  `MenuItemButton`s, which throws the moment a `MenuAnchor` hands one an unbounded width
  (`AGENTS.md`'s own known pitfall). Picking one opens `OcptBudgetResourceDialog` with that kind
  already set and named in the dialog's own title (`New subsidy`/`New cash contribution`/`New
  in-kind contribution`) — its own `Group` picker is not drawn while creating, since the kind is
  already decided by the very gesture that opened the dialog, and offering it again one field later
  would let that gesture be second-guessed for no reason a reader could name. **The kind stays
  editable on an existing resource**: the picker returns the moment the dialog opens on one, exactly
  as it always has, since a production is free to reclassify a resource it already created.
  Once the kind is known, the `Amount` field's own label and helper text are worded for it — an
  in-kind contribution's figure is `Valued at`, what it is *valued at*, never an amount that will be
  received, while a subsidy or a cash contribution keeps the plain `Amount` label — and the `Status`
  field's own chips are worded for it too, alongside a helper saying what progress means for that
  kind ("The word a status is called is the group's", above).
- A resource row is **selected and opens the detail panel**, whose own primary action is described
  in "The detail panel is one panel for seven kinds of row" above.
  `OcptBudgetState.selectedResourceId` is a plain getter folding onto `selection`, reconciled
  against a freshly loaded snapshot exactly as `selectedAccountId` is — see "Selecting an account
  and filtering by one are two different facts".

## A balanced in-kind contribution

- A production is often lent what it would otherwise have bought — a camera, a location, an editing
  suite — and a commission expects that **valued in kind** in the financing plan. Recorded only
  there, though, a 5 000 € valuation would read as 5 000 € of extra coverage on the needs/resources
  balance, as if the film had that much more to spend, which a lent camera precisely is not: it is a
  cost the production will not have to pay, not cash it can spend elsewhere. The CNC nomenclature's
  answer, which this mode implements, is that an in-kind contribution is **balanced** — it appears on
  both sides at the same figure, a `budget_resources` row of kind `inKind` on the resources side and
  a matching **counterpart quote line** on the quote side — so its net effect on the balance is
  zero: it covers exactly its own cost and frees no cash.
- **The link, and where the single truth lives.** `budget_lines.inKindResourceId` (nullable,
  declared exactly as `elementId` is) names the in-kind contribution a line is the counterpart of;
  null is the ordinary line, nobody's counterpart. **No new column on `budget_resources`**: the
  account a contribution offsets lives on its counterpart line (`budget_lines.accountId`), the one
  place it is stored — a `accountId` on the resource too would be the second copy of one truth "An
  account's quoted amount is not stored" already argues against, and a subsidy or a cash
  contribution offsets no account and mints no line anyway. The counterpart line is **app-managed,
  never hand-edited**: its label, account and amount follow the contribution, and it is **frozen at
  0 % VAT** — an explicit "no VAT applies", not a null inheriting the project's rate — so its value
  reads the same in either tax basis and the balance stays put whichever the header shows.
- **The wizard gains an account, for the in-kind kind alone.** `OcptBudgetResourceDialog` draws a
  CNC account picker — the same one a commitment offers — only while the selected kind is `inKind`,
  on creation and on an edit that turns a resource into one; a subsidy or a cash contribution never
  shows it. `OcptBudgetResourceFormFields.accountId` carries the pick.
- **One counterpart line, kept in step by one transaction.**
  `OcptBudgetFinancingService.createResourceWithFields` and `writeResourceFields` write the
  resource's fields and reconcile its line in **one transaction** (the line itself written through
  `OcptBudgetQuoteService`, aborting on its failure), so a refused line write never leaves the
  contribution created or edited without its counterpart; the bloc makes one call and reads the
  snapshot again whether it failed or not. The reconciliation keeps exactly one counterpart line
  whenever a contribution is in kind, and none otherwise: it mints one where there is none,
  follows the label and the amount on an ordinary edit, **re-homes** the line — deleted and
  re-minted, never moved in place, since `budget_lines.sortKey` is fractional within its own
  account ("A commitment's poste is editable, a quote line's is not") — when the account changes,
  drops it on a reclassification away from in kind, and tombstones it with the contribution when
  that is deleted. The reconciliation reads the contribution **as stored once the write is done**,
  never the dialog's fields: a save only writes the columns its person changed, so a kind or an
  amount a peer wrote meanwhile stays, and the line follows what the row holds (the account, which
  the row does not hold, comes from the dialog).
- **Covered in kind, netted out.** A counterpart line stays in its account's quoted total like any
  real quote line (`ocptBudgetAccountQuotedTotalCents` counts it), which is what lifts the needs
  side by the valuation and lets the needs/resources balance net to zero against the contribution on
  the resources side — no change to `ocptBudgetNeedsResourcesBalanceOf` or
  `ocptBudgetResourcesTotalCents` was needed, the two sides simply both move. But it must read as
  neither an unspent remainder nor a strain, and never as cash:
  `ocptBudgetInKindCoveredCentsByAccountId` sums an account's counterpart lines as a **settled
  bucket distinct from cash paid**, carried on the snapshot as `inKindCoveredByAccountId` and folded
  into `ocptBudgetRemainingCents`, `ocptBudgetVarianceCents`, `ocptBudgetConsumedRatioOf` and
  `ocptBudgetAccountStrainOf` alongside paid and committed. The counterpart line therefore nets to
  no remainder and no strain, while the cash readings — the `Dépensé` tile, `OcptBudgetCashTotals`,
  `ocptBudgetPaidCentsByAccountId` — never see it, since no journal entry names it.
- **Read as covered, not owed.** In the expenses tree the counterpart line carries an **`En nature`
  badge** and reads its own `Payé`/`Engagé` cells as the em dash and its `Reste` as zero; an account
  holding one shows a muted "(… couverts en nature)" note beside its own `Reste`. **Its detail panel
  is read-only**: it withholds `Pay`, `Commit this line…` and `Delete` — a valuation is none of
  those — and drops the editable fields and the `Estimated · Committed · Paid` stepper for a single
  `Valued at` reading and a calm banner naming the contribution it is covered by. Its sole action,
  `Edit the contribution`, opens that contribution — the one place the figure is changed, since
  editing the line directly would drift it away from the resource it must equal, which
  `OcptBudgetExpensesBloc`'s own field-edit guard also refuses. An in-kind resource's own detail
  panel mirrors it: it names the account its counterpart line offsets (read through
  `ocptBudgetInKindCounterpartLineOf`, never a field of its own) and, while no journal entry has
  named it, drops its own `Promised · Received` stepper for the same `Valued at` reading — a
  valuation runs through no collection lifecycle — keeping that stepper and a real received figure
  the moment an entry does name it.
- **The documents.** The exported quote prints the counterpart line as the quoted line it is, flagged
  `(en nature)` so a reader sees it is covered without a cash outlay; the financial report reads it
  covered in kind through the very same settled bucket, so its per-account and total variances net
  the valuation out exactly as the screen does. The financing plan is unchanged — an in-kind
  contribution was always kept visibly apart there, which is the whole point of the document for a
  commission.

## The four documents

- The mode prints four, each reached the way every export in this app is — the toolbar's own
  `Export` control, never a tab of its own (`exports.md`), and a native save dialog every time:
  the **quote** (PDF, the whole nomenclature account by account with its lines), the **financing
  plan** (PDF, its contributions in kind kept visibly apart, which is the whole point of the
  document for a commission), the **cash book** (XLSX, every entry in the order money actually
  moved, with its voucher number) and the **financial report** (PDF, the quote read against what has
  actually been paid and what is still committed, with the variance). The two the reference
  paperwork also names — the statement of justified spending and the in-kind contributions
  certificate — are on the roadmap rather than rushed.
  Every honesty rule the screens keep, the documents keep. A total that is not
  `OcptBudgetCoveredTotal.isComplete` prints the same coverage read-out beside it rather than a
  figure standing in for the rows it does not cover; a running balance the journal could not read
  writes an **empty cell**, never the balance before it; an `inKind` resource no entry names prints
  the empty-value mark for received and outstanding; and the needs/resources balance gives the same
  three-way verdict — no quote yet, covered, or short by an amount — rather than declaring a
  financing plan sufficient against a quote nobody has begun (`OcptBudgetNeedsResourcesBalance`,
  read by these documents alone now that the live screen draws its own two-tone reading instead —
  see "The resources view says what covers the film, twice" above).
  **The financial report reads the cost-tracking table's own off-quote reading too.** It draws an
  `Off quote` row, reusing the cost-tracking table's own label
  (`tr.budgetCostTrackingOffQuoteLabel`), between the last account and the totals row, only while
  `snapshot.offQuotePaidTotal` holds anything (`OcptBudgetFinancialReportPdfService._offQuoteRow`) —
  its `Quoted`, `Committed`, `Remaining` and `Variance` cells print the empty-value mark, since there
  is no quote behind it to measure any of them against, and only its `Paid` cell carries a figure.
  The totals row's own `Paid` cell folds every account's own paid total with the off-quote total
  (`ocptBudgetCoveredTotalsFoldOf`, the very fold the cost-tracking table's own total row already
  uses), so that column adds up to what actually left the account, printing the coverage read-out
  the moment either side is incomplete.
  **Only the quote offers a tax basis**, and its dialog opens on whichever one the header was
  already showing, so the document somebody exports is the one they were just reading. The other
  three are money that has moved or money coming in, which "Money that has moved is read
  tax-inclusive, always" (above) settles once for the whole mode.
  **A card that cannot print is greyed and inert with the reason in its description, never
  hidden** — the quote and the financial report while the project holds no live account at all
  (every one of the ten seeded CNC accounts can be deleted), the financing plan while it holds no
  resource, the cash book while it holds no entry. Each is a real, reachable state, and a card that
  vanished would make the panel lie about what the mode knows how to print.
  The services (`lib/managers/export/services/ocpt_budget_*`) see **no `Tr` at all**: every heading,
  column title, group name, status name and verdict sentence arrives as one of four labels classes
  the mode resolves (`ocptBudgetQuoteLabelsOf` and its three siblings,
  `lib/ui/widgets/helpers/ocpt_budget_labels.dart`). Two of those fields are **raw templates** the manager
  fills in at export time, `{amount} · {coveredCount} of {totalCount} known` and its shortfall
  sibling, because a coverage read-out is built per total, deep inside a service that cannot ask
  `Tr` for anything. `intl_utils` reads any `{word}` in an ARB string as an ICU argument whatever
  the `placeholders` map says, so the template is resolved through `Tr` with **the placeholder
  names themselves** as its arguments — which keeps each locale's own word order — and handed on as
  a plain string for the service to substitute into. The indirection is stated in the two ARB keys'
  own descriptions and at the helper that performs it, since it would otherwise read as a mistake.

## Conflicts

The poste rows, the line, commitment and entry rows of the quote tree, the resource, revenue and
share rows and the journal rows carry the dot of `OcptConflictRowMark`; a poste counts what its
lines hold. The detail panel opens with `OcptConflictInspectorGroup` for the selected object, and
the line notes field tints its label and border while a conflict is open about it.
`OcptBudgetConflictHost` flushes what is typed before a decision and, on a request to go to an
object, opens its view (expenses, resources, tools) and selects it, through the nearest live poste
when a line was deleted.

The six dialogs opened on a row (entry, commitment, resource, defrayal, revenue, share) do not close
when they are confirmed: they hand their fields to an `onSave` callback, which dispatches the
`…UpdateConfirmedEvent` with a `saved` completer and waits for the handler, and they close only once
the write answered ok (`ocptBudgetDialogSave`). A refused write leaves the dialog open on what was
typed, with the `budgetDialogSaveFailed` error notice, so that a failed save never loses it. The
events carry the columns the dialog was opened on (`ocpt_budget_edit_bases.dart`), so that only what
the person changed is written.

The capture wizard (`OcptBudgetNewDialog`) does the same for what it creates: its `onSave` is
`ocptBudgetApplyNewOutcome`, which dispatches the creation event with a `saved` completer
(`ocptBudgetAwaitWrite`) and answers its outcome, so a refused creation leaves the wizard open on
what was typed and the retry creates the row once. A creation that also makes what it names (an
entry with a taking, a resource or a share still to be made) writes them in one transaction. The
outcomes that dispatch several events (an accepted suggestion, the lines of the breakdown
selector) and the settlement and direct-payment shortcuts close once dispatched.

## The help

The mode has help pages (the common mechanism is in `foundations.md`, "The help of a mode"), and
the budget is the one mode that asks for them from somewhere other than an entry of its own in the
`⋮` menu. `ocptBudgetModeHelpPagesOf`
(`lib/ui/pages/workspace/modes/budget/widgets/ocpt_budget_mode_help_pages.dart`) builds four: the
new button and the first answers of the window it opens (below the compact breakpoint the only
button is the floating `+`, and the page and its drawing say and show that one), the three figures
of a poste and the tap that opens them in the right dock, what pays for the film (the gauge sits
under the table, and only once the quote holds an amount), and the tools. It reads the layout from
the width of the context it is built in, the window's.

The drawings are the mode's own widgets over invented data (`ocpt_budget_mode_help_sample.dart`):
`OcptBudgetNewGestureCard`, `OcptBudgetCostTrackingAccountCard` (the poste alone: a poste is not a
debt moving through steps, so it has no stepper), the gauge `OcptBudgetFinancingCoverageBand`
(which stacks its figure, its bar and its button where its row does not fit, so the drawing shows
it as the mode does) over `OcptBudgetDetailStepper` for a resource, and the header
`OcptBudgetHeader` on its `Tools` view, with its new button where the layout is wide, laid out at a
fixed width and shrunk to the room by `OcptBudgetModeHelpScaled`. Nothing in the words depends on
the simplified or the detailed reading, which only changes how a poste is named, nor on the table
or the cards of a narrow window.

The `Help` tab of the right dock (`OcptBudgetHelp`) opens with a button, the entry `Help for this
mode`, that sends `OcptModeHelpRequestedEvent`; the right dock view hands it in as a callback and
the tab leaves it out when given none. It is offered under a read-only preview, since it only reads.

`ocptBudgetCanOpenModeHelp` refuses a read-only preview and a mode reached by a request to reveal
an object, which the view latches at its first build since the workspace clears the request at
once; a budget just created, with its ten postes and nothing else, does not prevent it.
`budget_mode_help_test.dart` makes each gesture in the mounted mode (the `New` button and its
filter, the tap on a poste in the table, the simplified reading and the cards of a compact window,
the receipt of a resource, the three pages of the tools); the budget test harnesses turn the
automatic help off in their set-up.
