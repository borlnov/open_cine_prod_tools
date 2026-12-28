# Budget

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

## What this mode is for

The Budget is where the production's money lives, from the first quote to the sharing of revenue.
It serves two readers at once from the same figures: a **commission** or funder expecting formal
paperwork, and a small crew keeping a plain account book. It holds four things side by side:

- the **quote** — your planned budget, laid out against the French CNC categories;
- the **cash journal** — every euro in or out of the account, plus what is owed but not yet paid;
- the **financing plan** — what pays for the film;
- the **revenue sharing** — once the film earns, who gets what.

The mode is organised into four views, chosen in its header: **Dashboard**, **Expenses**,
**Resources** and **Tools** (which holds three helpers: **Cash flow**, **Catering & travel** and
**Revenue sharing**). A **New** button, in the same header, is where everything you record starts.

![The budget dashboard](/img/screenshots/budget.png)

## The money rule

Every amount is stored **exactly as you typed it** and is never quietly changed. A few visible
consequences:

- Each amount remembers whether it was entered **tax-inclusive** (the default) or
  **tax-exclusive**, and which VAT rate applies. A header toggle flips the quote from one basis
  to the other.
- If no rate is set, the application leaves the derived figures **blank** rather than guess. It
  tells you which postes a total covers ("over 6 of the 9 postes") instead of printing a wrong
  total.
- Money that has **actually moved** is always read tax-inclusive: a bank balance has only one
  honest reading.

## The quote against the CNC nomenclature

The **CNC nomenclature** is the standard chart of accounts a French commission expects: ten
top-level **postes** (budget headings), for example *Transport, allowances, on-set logistics*.
The application creates them automatically the first time you open the budget. These ten headings
are a **starting point, not a cage**: you rename, reorder or delete them like any other row.

To build a quote:

1. go to the **Expenses** view; add a poste with its **Poste** button or use the ten CNC ones;
2. press **New** and choose **Add a quote line** to create a **line** (a wording, a quantity, a
   unit price) under a poste. A poste's total is the plain sum of its lines;
3. if needed, **Add lines from the breakdown**, another answer of **New**, pulls elements from the
   script, each filed under its poste.

**New** is the one door to everything you record: it first asks what happened (a quote line to
add, a spend to commit, something you paid, a financing payment you received...), then shows the
matching form. Opened from a view, it only offers what belongs there, and **Show all** brings the
whole list back. On a narrow window or a phone it is the **+** button at the bottom of the
screen, and the form takes the whole screen. On a phone, keep scrolling to
the end of a view to bring an amount out from under that button.

## The cash journal and commitments

The **cash journal** (Tools › Cash flow) is your real account book: every entry, debit or credit,
in the order the money moved, with a running balance and a voucher number (J-001, J-002…). Its
balance is always the whole account's.

- **Off-quote spending is named, not hidden**: a receipt for something the CNC never anticipated
  appears in an *Off quote* row, so your spent total matches reality.
- A **commitment** is a debt: something ordered and owed but not yet paid. It **settles itself**
  the moment the payments naming it reach the amount owed — no "paid" flag to tick. Most of the
  time a line's button is simply **Pay**, followed by the total owed: the commitment is created
  invisibly behind the payment. You can also **Commit this line…** first, and pay in
  instalments.

The expenses table reads each poste in six columns: **Quote, Committed, Paid, Remaining, Final
cost** and **Variance**. The *estimate to complete* is a field of the poste's own sheet, in the
right panel, where a tap on a poste opens its figures; where room is short (a narrow window, a
phone) each poste is a card showing the quote, then what is committed, paid, remaining and the
variance.

## Receipts

A journal entry can carry one **receipt** (a till ticket, an invoice, a bank slip): **Attach
receipt** or **Replace receipt** in the entry's dialog. The file is **copied into the project** when
you save the entry, and your original is not touched. PDF, JPG, PNG, WEBP, BMP and GIF are accepted,
**20 MB at most**.

In a [shared project](../collaboration/how-collaboration-works.md), the other devices get the
receipt's name only: in the entry's dialog, **Download** fetches it, then **Open** shows it. This
needs a connection to the relay. Every member of the project can open every receipt. The journal's
marker says when a receipt is not on this device. More in [Photos and
documents](resources.md#photos-and-documents).

## The financing plan and catering & travel

The **Resources** tab is what pays for the film. It groups three families: **subsidies**,
**contributions** (cash or in-kind) and **takings**. A footer gauge shows coverage in two tones:
what is **promised** and what has **really arrived**. An **in-kind** contribution is *valued, not
collected*: its worth is recorded, but no cash is expected against it.

**Catering & travel** (Tools › Catering & travel, called *Régie* in French) is the catering-and-travel
pass, read in two directions:

- **left column, computed**: what each day costs in meals and craft services, read straight off
  your schedule;
- **right column, typed**: the per-person account of **defrayals** (out-of-pocket
  reimbursements). Travel defrayals can be priced from a mileage **scale**.

A band offers to **provision** these computed figures into the quote, never overwriting a figure
you edited by hand.

## The revenue sharing

The **Revenue sharing** view (Tools › Revenue sharing) divides what the film earns. The rule is arithmetic:
**takings come in, reimbursable contributions come off the top, and only what is left is
shared.** Each participant's share is stated in permille (thousandths). The application splits as
fairly as it can, leaves any leftover cent visible, and **states the shares without policing
them**: if they do not add up to 100%, it shows you rather than blocking. You pay someone with
**Record a payout**; "paid" is read off the journal, never a stored counter.

## The help

The first time you open the Budget on a device, a short help opens by itself: four pages you swipe
through (or step with **Previous** / **Next**, or the arrow keys), on the **New** button, the three
figures of a poste, what pays for the film, and the tools. **Skip** or **Done**, or Escape, closes
it, and the mode is then not shown the help again by itself.

- Tick **Don't show the help when a mode opens** to turn the automatic help off for every mode.
- **Help for this mode** is the button at the top of the **Help** tab of the right panel. The **?**
  of the toolbar opens that tab; on a phone, the **Help** entry of the **⋮** menu does. It is
  offered while you look at an old version too.
- In the app settings, the **Help** switch turns the automatic help back on: each mode then shows
  its help again the next time you open it.
- It does not open by itself while you look at an old version, nor when you arrive from another
  mode to see a given object (a conflict, say); it waits for the next opening.

This is kept on the device, never in the project.

## The four exports

From the **Export** control, each saved through a native dialog:

- **Quote** (PDF) — the whole CNC nomenclature, poste by poste. The only export that offers a VAT
  basis.
- **Financing plan** (PDF) — what pays for the film, in-kind contributions kept visibly apart.
- **Cash journal** (XLSX) — every entry in the order money moved, with its voucher number.
- **Financial report** (PDF) — the quote read against what is paid and committed, with the
  variance and an *Off quote* row.

Every honesty rule the screens keep, the documents keep: an incomplete total prints a coverage
note, an unreadable balance prints a blank cell, and an export that cannot be produced (no poste,
no resource, no entry) is greyed with the reason shown.
