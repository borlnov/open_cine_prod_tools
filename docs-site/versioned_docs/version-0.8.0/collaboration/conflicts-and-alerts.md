# Conflicts, alerts and names

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

On a [shared project](how-collaboration-works.md), two people can change the same thing before
either has seen the other's change. This page explains what the application does then, what it asks
you to decide, and the few things it points out afterwards. None of it ever stops you working: a
question waits until somebody answers it, and the project carries on in the meantime.

## What becomes a conflict

When two devices change the same thing without having seen each other's change, the application
looks at **what** was changed.

| What was changed | What happens |
| --- | --- |
| Different fields of one record | Both changes stay. Nothing to decide. |
| A short value — a name, a date, a time, an amount, a status, a link | The latest edit stays, and the value it replaced is listed so you can take it back. Nothing to decide. |
| A longer text — notes, a description, a shot's framing, a day's notes | **A conflict.** Both versions are kept and somebody chooses. |
| A passage of the screenplay that two people rewrote | **A conflict.** |
| A record one person deleted while another edited it | **A conflict.** |
| Something one person added inside a record another person deleted | **A conflict**, on the record that was deleted. |

Nothing is thrown away to make a conflict disappear: the version that did not stay is kept in the
card until the conflict is settled and for thirty days after.

## The Conflicts tab

Every mode has a **Conflicts** tab in its right dock, beside **Versions**. The number on the tab
is how many conflicts are waiting. The tab shows the conflicts of the mode you are in; a switch at
the top, **All modes**, shows every mode's.

You are told in four places that a conflict exists, and never by a dialog that interrupts you:

- the count on the Conflicts tab;
- a small dot on the icon of every mode that has a conflict, in the bar at the bottom (on a phone,
  the modes the bar does not show put theirs on **More**);
- a count in the sync indicator's panel, with a **View** action that opens the tab;
- a brief notice when a conflict arrives that involves something **you** edited, naming who changed
  or deleted it at the same time as you.

Each conflict is a **card**. It says where the thing is (mode, then the record, then the field),
which version **stayed** and which was **lost**, who wrote each and when, and what you can do.
**Go to the object** takes you to the record itself, in its mode.

### Deciding

For a text, a card offers three answers:

- **Keep** — the version that stayed remains. The other is archived with the card.
- **Take the other** — the version that was set aside replaces the one that stayed.
- **Edit…** — opens an editor that shows the current version and the lost one side by side, so you
  can write the result by hand.

Putting a whole other screenplay text in place of yours is the one answer that asks you to confirm
first, because it replaces everything written since.

When a record was deleted while somebody edited it, the answers are **Restore** and **Leave
deleted**. Restore brings the record back with the edits that were made to it; Leave deleted keeps
it deleted. A screenplay scene is the exception: it was deleted because its heading left the text,
so it cannot be brought back, and its card offers **Leave deleted** only.

When somebody added things inside what was deleted — "Léa was adding or changing 2 shots and 1 set
in it" — the card says so in words, by kind, and **Show where** lists the places. Restoring the
record brings that work back with it; leaving it deleted keeps the work hidden. The shots added to
a scene that was cut are not lost: they appear under **Orphaned shots** in the shot list.

### In the screenplay

In the screenplay, only the version that stayed is in the text, so the screenplay is always valid
and exportable. A vertical amber bar in the left margin runs alongside each passage that has a
conflict; click it to open the card in place (the Fountain source tints the passage instead). The
scene list marks the scene with a dot, and the inspector says how many passages of the scene are in
conflict, with a **View** that opens the tab. While you are typing, what a colleague wrote elsewhere
is merged into your editor without moving your cursor; if the passage under your cursor changed, a
short notice says who changed it.

### After you decide

A decided conflict moves to the **Resolved** section at the bottom of the tab, collapsed, with
who decided what and the version that was set aside. It stays there for **30 days**, then
disappears. Because it can still be read, **Take the other** is not a leap of faith. If two people
decide the same conflict differently while they are offline, the card opens again, says who decided
what, and lets you choose among the outcomes.

### Short values that were overwritten

The **Overwritten automatically** section, also collapsed and with no count on the tab, lists the
short values that a later edit replaced, grouped by record. **Take back** puts the old value in
place again; it is an ordinary edit that your colleagues will see as one.

### Working offline

A conflict is only found when the two devices meet. Offline, you simply carry on: your edits wait
on your device, and when the connection returns the application merges them. Any conflict then
appears the way it does for any other, and nothing is lost in between. A project opened as a
read-only preview shows the cards but withholds every answer.

## Names

Cards, notices and the presence list say **who** did something by the name the device goes by. The
first time you share a project or join one, the application asks "How should others see you?" —
your own name, or the device's, such as "Julie" or "Control tablet". **Later** skips it, and it
asks again next time. You can change the name at any moment in the application's settings, under
**Name for syncing**. A device with no name is shown by its system and a short identifier, such as
"Linux · a3f", or as "Unnamed device · a3f" where its system is not known. Two devices that went by
the same name each show it followed by their short identifier. On your own device a card says
"You".

## Alerts

A conflict is a question about something two people changed at once. An **alert** is something
else: a thing the application notices in the project once the changes have merged, and that you may
want to look at. Alerts are never conflicts, are never counted with them, and never come with a dot
or a notice of their own.

In a shared project, the **Alerts** tab appears in the right dock of the modes the alerts are about
— today the **resources**, the **budget** and the **production** — beside Versions, with a small
grey count. A mode no alert can concern, and a project that is not shared, has no such tab. The tab
shows the alerts of the mode you are in: the people, locations, sets, elements, roles and periods of
the resources, the cash entries, commitments and allowances of the budget, and the tasks of the
production.

There are two kinds.

**Duplicates.** Two people each added the same thing by hand without knowing: two people of the
same name, two locations of the same name and town, two sets of one location and one name, two
elements of one category and one name, two roles of one name. The card says what the application
thinks — "2 people seem to be the same person" — and lists each one with where it is, who added it
and a few values that tell them apart (an e-mail address, a phone number, a town). **View** takes
you to each. Two things of the same name that one person added, or that an e-mail address or a
phone number tells apart, are never flagged: that is on purpose.

- **Merge** is offered for roles only. It folds the roles into one: casting, shots, breakdown and
  schedule move to the one that stays, and the others are deleted. It asks you to confirm first.
- **Not a duplicate** removes the alert **for everyone** working on the project. It comes back only
  if one of the things it compared changes.

For people, locations, sets and elements the application never merges anything by itself: you
choose which to keep and delete the other in its own mode.

**Contradictions.** Something a merge left that does not make sense, said in one sentence with a
**View** — a cash entry that has both a debit and a credit, a period that ends before it starts, a
task whose deadline is before its start, a commitment tied to a budget line of another poste. Edit
the record to fix it; the alert goes away by itself.

## When a person is deleted

Deleting a person erases their personal details — contact information, address and notes — and it
cannot be undone. In a shared project the erasure travels to every device. Restoring an older
project version never brings the person back, on any device, and what a conflict or a decision
recorded about them is wiped. If somebody edited a person's record while another erased it, no
conflict is raised: the erasure wins, and the details are blank on every device. An alert that was
set aside about that person is dropped too.

Their photo and documents are deleted from every device and from the relay too, with the limits
listed in [What deleting a person erases](../modes/resources.md#what-deleting-a-person-erases).

## Every device must update together

Every device of a shared project has to run a version of the application that knows conflicts. A
device left on an older version keeps its own work and can still send it, but **it stops receiving**
what the others do: its indicator shows it offline until it is updated. What it sends is applied
where it can be, and the sync panel of the others says so: "A device uses an older version of the
app. Its changes will apply once it is updated; nothing else is blocked." Its edits made at the same
time as somebody else's are not found as conflicts. A device on a newer version than yours says the
opposite — "Update this one to apply its changes." — and waits for you to update. Update every
device, the tablets on set included, before a shared shoot.

## Where to go next

- [How collaboration works](how-collaboration-works.md) for the picture of sharing as a whole.
- [Project versions](../concepts/project-versions.md) to keep a checkpoint before a delicate edit.
