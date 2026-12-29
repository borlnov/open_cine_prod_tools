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

- **Photo**: the header avatar is a slot, not a field. While it is empty, pressing it opens a menu
  to **Add a photo…** and to choose a fallback colour. Once it shows a picture, pressing it opens
  the photo large, and the **…** button in its corner offers **Replace the photo…**, **Remove the
  photo** and the colour. The photo shows up by itself in the list and on the cast avatar.
- **Editing**: free-text fields save themselves, after a short delay. A badly filled field (an
  invalid email, say) is **flagged** without refusing what you typed.
- **Deleting**: the sheet ends with **Delete this person**, which **asks first**. It erases their
  personal details, their photo and their documents (see [What deleting a person
  erases](#what-deleting-a-person-erases)).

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

A person, a set's location and an element can have photos: the person's and the element's from the
slot at the top of the sheet, a location's **Scouting photos** with **+ Add a photo**. A person's
**Image rights** card and a location's **Filming permit** card take a document with **Add a
document…** and drop it with **Remove this document**. The permit also offers **Replace the
document…**; on the **Image rights** card, remove the document, then add the new one.
[The budget](budget.md) does the same with receipts.

Every file you add is **copied into the project**, in an `assets` folder beside the `.ocpt` file.
Your original file on your disk is never changed, moved or deleted, and the project does not follow
it: to take a newer version, replace it in the project.

- A **photo** is made smaller (2048 pixels on the long side, 2 MB at most). JPG, PNG, WEBP, BMP and
  GIF are accepted.
- A **document** is copied as it is: PDF, JPG, PNG, WEBP, BMP or GIF, **20 MB at most**. A file
  that is too large, of another type or unreadable is refused with a message, and nothing is added.

Removing or replacing a file takes it off the sheet but keeps the old copy in the folder, and on the
relay of a shared project: only deleting a person erases files.

Press a photo on a sheet to see it large. **Open** under a document hands a copy of it to your computer's
default application, or to the sharing menu on a phone or a tablet; changes made there do not come
back into the project.

### In a shared project

- The **small version** of every photo reaches every device in advance. The large one is downloaded
  when somebody opens the photo, which shows the small one meanwhile.
- A **document** arrives by its name only. Press **Download** to fetch it, then **Open**. Without a
  connection to the relay, a message says the download failed: try again once connected. A
  document you downloaded stays on your device.

**Every member of a shared project can open every document**, whatever it holds. Loading a document
only when asked saves space; it protects nothing. Share a project only with people who may read all
of it.

A project made with an earlier version only pointed at your files. The application copies them by
itself, in the background, when you open the project (or restore a version) on a device that has
them. In a project that is or has been shared, your device does not copy a file that another device
designated, and in a project you joined from an invite it copies none that the project only pointed
at. A file that stays uncopied (not found, over 20 MB, of another type, unreadable) reads **File not
found** on the other devices: add it again.

### What deleting a person erases

Deleting a person also deletes their photo and their documents from the project folder, and in a
shared project from every other device and from the relay. Your original files are not touched.
It does **not** reach:

- a device that never opens the project again, or never connects again;
- a device still running an older version of the application: it keeps the files;
- budget receipts and continuity photos that name or show the person: they belong to the entry or
  to the shoot. You can remove them yourself, but that does not erase the files either: the copies
  stay in the project folders, and on the relay of a shared project;
- a file that another record holds too (the same picture added twice): it stays with that record,
  and on the relay;
- a project that is no longer shared: the other devices are not told;
- a package (`.ocptz`) already exported, or a copy of the project folder made by hand;
- a relay that is too old to delete files, until it is updated;
- a copy another application saved of a document you opened or shared;
- a backup of the relay's database made before the deletion.

**What a relay keeps of the past.** A relay also holds the earlier changes of the project and a full
copy of it. Once everybody has updated the application, and the relay is updated too, the deleted
person's details leave them as well, the next time a device connects. A relay that is not updated
keeps them. A device still running an older version of the application can also put them back, by
sharing the project again or switching its relay.

A device that holds a change waiting for a newer version of the application does not clear the
relay; another device does.

## Confirmations

Every delete on a sheet — person, role, set, element — and **Remove this candidate** ask first,
through a dialog whose wording varies with the action. So does removing a photo or a document from
a sheet: in a shared project it is taken off for every member.

## The two documents

- **Workbook (XLSX)** with four sheets: people, roles, locations, elements. The elements sheet
  says when a rented or borrowed element goes back, in the **To return by** column.
- **Contact list (PDF)** — the whole crew and cast on one circulated sheet, grouped by
  department. There is deliberately **no postal address**, since this sheet circulates to
  everybody.

A search in the toolbar filters the active tab's list, ignoring diacritics ("lea" finds "Léa").

## The help

The first time you open the Resources mode on a device, a short help opens by itself: six pages
you swipe through (or step with **Previous** / **Next**, or the arrow keys), on the four lists, the
roles that come from the screenplay, choosing an actor among the candidates, the
unavailabilities, the gear to give back, and photos and documents. **Skip** or **Done**, or Escape,
closes it, and the mode is then not shown the help again by itself.

- Tick **Don't show the help when a mode opens** to turn the automatic help off for every mode.
- **Help for this mode**, in the **⋮** menu of the toolbar, opens it again at any time.
- In the app settings, the **Help** switch turns the automatic help back on: each mode then shows
  its help again the next time you open it.
- It does not open by itself while you look at an old version, nor when you arrive from another
  mode or from a conflict to see a given record; it waits for the next opening.

This is kept on the device, never in the project.
