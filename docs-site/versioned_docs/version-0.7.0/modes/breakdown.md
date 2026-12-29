# Breakdown

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

## What the breakdown is for

The breakdown is the pass where you read the screenplay once to **tag everything the shoot must
provide**: roles, sets, props, costumes, and more. It sits between the Screenplay and the Shot
list, because it is what **fills the catalogues** of the Resources mode: tagging a passage is how
an element, a role or a set gets attached to a scene.

![The breakdown mode, with tagged passages](/img/screenshots/breakdown.png)

The mode works on the selected episode, while the catalogues you fill belong to the whole
production. Each scene also carries a **progress status** you set by hand — **To do / In progress
/ Done** — because a scene may need nothing yet still have been read.

## The tag categories and their colours

A tag points at one of three kinds: a **role** (character, soft violet), a **set** (place, teal),
or an **element**. Elements are split into fourteen categories, each of a fixed colour (prop, set
dressing, costume, make-up, vehicle, animal, special equipment, camera, lighting, sound,
production, catering, extras, other…). A category's colour is the same in every project and every
export, so the legend always reads the same way.

## The script view (the tagging pass)

The centre shows your screenplay typeset like a paper sheet. Every word is clickable, and tagged
passages are highlighted in their category's colour.

To tag a passage:

1. click a first word to open a selection, then a second word to close it;
2. a tag popover opens, its search field pre-filled with the passage you chose; results are
   grouped by kind;
3. click a result to link it — or click a **category chip** to create a new element in that
   category on the spot and tag it in one gesture.

Good to know:

- The application **tidies** your selection: quotes, brackets, commas, full stops and emphasis
  markers hugging the ends are dropped, to keep only the thing itself.
- Only **elements** and **sets** can be created here: a role comes from the screenplay itself.
  The popover always offers **Create a set**; when the search names neither a role nor a set, it
  also offers **Open in Resources**.
- Tags never overlap. Clicking an already-tagged word **selects** that tag (and opens its sheet)
  instead of starting a new one.
- If the same wording appears elsewhere, the application **offers** to tag those occurrences, but
  never does it for you.

**Removing a tag** does not automatically remove the underlying scene link (things can be linked
by hand in Resources, with no tag): the inspector asks you about that as a separate confirmation.

## The scene's breakdown sheet (naming its décor)

Clicking a scene's heading in the script shows its **breakdown sheet** in the Inspector on the
right: its counts, its status, the elements still to find, and its tagged targets. Picking a scene
in the list on the left does not open the Inspector; if it already shows a scene's sheet, it moves
to the one you pick.

At the top sits the **sets row**, the one part of the sheet that is not about tagging. It is where
you say **which décor a scene is shot in**, without having to tag a passage:

- **link** an existing set from the picker — the place your scene heading names is offered first,
  as a suggestion;
- or **create** one on the spot, minting its **location** too when the project has never heard of
  the place. You are not asked for a name: it is read from the scene heading.

A set is a **décor** that belongs to a location, so creating one here is how you add a décor and
attach it to a place in a single gesture. The link is the same one Resources shows: a set linked
here appears there, and one linked there appears here.

## The recap (the table)

From the mode's header band, switch to the **recap**: a cross-table, **one row per element, one
column per scene**. You see at a glance which scenes call for a given prop, character or set. The
header search filters the recap's **rows**.

## The link with Resources

- Creating a tag also creates, in the same gesture, the link it implies.
- Renaming an element or a set from its sheet renames the **actual** catalogue entry: tooltips,
  legend, recap and the Resources mode all update together.
- Each target's sheet offers **Open in Resources**, the application's single cross-mode jump: it
  switches to Resources and lands on the exact record.

## The two documents

- **Breakdown sheets (PDF)** — one printed sheet per scene, the document you hand a department
  head.
- **Workbook (XLSX)** — a two-sheet spreadsheet the production office reworks: a *Scenes* sheet
  and a long, filterable *Breakdown* sheet.

The workbook asks no question: choosing its card goes straight to the save dialog. The sheets first
open a dialog of options, then the save dialog.

## The help

The first time you open the Breakdown mode on a device, a short help opens by itself: four pages
you swipe through (or step with **Previous** / **Next**, or the arrow keys), on tagging a passage
with a first and a last click, linking or creating an element in the window that opens, the scene
sheet and its state, and the legend and the recap. **Skip** or **Done**, or Escape, closes it, and
the mode is then not shown the help again by itself.

- Tick **Don't show the help when a mode opens** to turn the automatic help off for every mode.
- **Help for this mode**, in the **⋮** menu of the toolbar, opens it again at any time.
- In the app settings, the **Help** switch turns the automatic help back on: each mode then shows
  its help again the next time you open it.
- It does not open by itself while you look at an old version, nor while the screenplay has no
  scene, nor when you arrive from a conflict to see a given object; it waits for the next opening.

This is kept on the device, never in the project.
