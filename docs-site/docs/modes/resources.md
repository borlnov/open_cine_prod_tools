# Resources

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

The Resources mode answers the question "who shoots the film, where, and with what?" It is
organised into four tabs in the left panel — **People**, **Roles** (the cast), **Locations** and
**Elements**. Selecting a record opens its editable sheet in the centre (which is itself the
inspector), with a shared **Versions** tab on the right. On a narrow window (a phone, a small
tablet) the lists and their add buttons are in the left panel: a tablet opens it with the left
panel button of the toolbar, and a phone opens on it, closes it when you pick or create a record,
and comes back to it with that button or the Android back button. There a sheet reads as one column:
the photo sits above the fields and the cards follow one another.

![The resources mode, showing a person sheet](/img/screenshots/resources.png)

## The address book (People)

People is your master contact list. A person appears only **once**, whatever number of hats they
wear: the same person can be a cast role, a crew position and a location's owner, without their
name ever being copied.

- **Photo**: the header avatar is a slot, not a field. A menu lets you reference a photo, then
  choose a fallback colour. A referenced photo shows up by itself in the list and on the cast
  avatar.
- **Editing**: free-text fields save themselves, after a short delay. A badly filled field (an
  invalid email, say) is **flagged** without refusing what you typed.
- **Deleting**: the sheet ends with **Delete this person**, which **asks first**.

## The cast (Roles)

Roles is the cast list. Roles are **reconciled from the screenplay** rather than typed: every
character in the script — whether cued in dialogue or only named in capitals in an action line —
gets a role. You can also add them by hand.

**Casting a role** means linking it to a person (never copying a name). It goes through
**candidacies**, on the role's sheet:

- The role sheet lists who was seen for the part. Each candidacy carries a status, an audition
  date, private notes, and the casting director's ranking.
- Eight statuses: *spotted, to meet, seen, shortlisted, retained, not retained, declined,
  unavailable*. The order is a reading convenience, not a workflow the app enforces. A candidate
  you add starts as *spotted*.
- **Retaining** a candidacy casts the role and automatically turns every other still-running
  candidacy to "not retained". The retained candidacy is pinned to the top.

**A role's wardrobe** (what a role wears, carries, is made up with) is added from the role sheet,
drawn from the same **Elements** catalogue. Deleting a role never deletes the element: a coat
outlives the character who wore it.

## Locations and their sets

A **location** holds one or more **sets**; the set is what belongs to the location. A set's
location is chosen when the set is created and changed only by **moving** the set to another
location — a set filed under the wrong place is repaired, not deleted and retyped. Scenes link to
sets. A set's **code** (A, B… AA) is minted by the application, numbered across the whole project,
and never typed.

## The elements catalogue

An **element** is anything that must be present on a shooting day and is not a person: props,
costumes, vehicles, animals… all in one catalogue, with a category and a free sub-category. The
same tracking columns apply to everything: owner, who brings it, secured, ready, returned, and
where. Its **code** (for example PRP-3) is minted by the application and rewritten if you change
its category.

### When a rented or borrowed element goes back

On the sheet of an element that is **rented** or **borrowed**, the **Tracking** card offers **To
return by**: pick the day, then, if you know it, the **Time**. The cross clears both.
Change the element's source to anything else and the date is no longer shown or announced, but it
is kept.

In the list, on that day, the element reads **Return by 18:00** (or **Return today** when no time
is set) in amber, instead of its tracking state. It turns to **Return overdue** in red from the
time you set, or from the next day when there is none. Ticking **Returned** removes the mark. The
search finds these words too.

### What a camera body has done

Once the on-set mode has recorded takes with an element as a camera's body, the sheet of that
element (category *Camera*) shows an **On set** card: **In service: camera A** while it is the last
body recorded on that camera and has not been returned, and **Reels: A001, A002** for the reels it
recorded.

## Photos and documents

Photos and documents are **referenced by their path, never embedded**. A record simply points at
a file; a missing file is a **normal, expected** situation, not an error.

## Confirmations

Every delete on a sheet — person, role, set, element — and **Remove this candidate** ask first,
through a dialog whose wording varies with the action.

## The two documents

- **Workbook (XLSX)** with four sheets: people, roles, locations, elements. The elements sheet
  says when a rented or borrowed element goes back, in the **To return by** column.
- **Contact list (PDF)** — the whole crew and cast on one circulated sheet, grouped by
  department. There is deliberately **no postal address**, since this sheet circulates to
  everybody.

A search in the toolbar filters the active tab's list, ignoring diacritics ("lea" finds "Léa").

## The help

The first time you open the Resources mode on a device, a short help opens by itself: five pages
you swipe through (or step with **Previous** / **Next**, or the arrow keys), on the four lists, the
roles that come from the screenplay, choosing an actor among the candidates, the
unavailabilities, and the gear to give back. **Skip** or **Done**, or Escape, closes it, and the
mode is then not shown the help again by itself.

- Tick **Don't show the help when a mode opens** to turn the automatic help off for every mode.
- **Help for this mode**, in the **⋮** menu of the toolbar, opens it again at any time.
- In the app settings, the **Help** switch turns the automatic help back on: each mode then shows
  its help again the next time you open it.
- It does not open by itself while you look at an old version, nor when you arrive from another
  mode or from a conflict to see a given record; it waits for the next opening.

This is kept on the device, never in the project.
