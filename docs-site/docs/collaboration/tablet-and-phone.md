# Working on a tablet or phone

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

The same application and the same shared project follow you from a desktop to a tablet on set to
a phone in your pocket. The workspace adapts to the screen it runs on rather than offering a
separate, cut-down app.

## On a tablet

A tablet wide enough to hold them keeps the full workspace described in
[The workspace](../getting-started/workspace-tour.md): the toolbar, the side panels, the centre,
the status bar, the mode switcher at the bottom. The side panels stay **resizable by dragging
their edge**, exactly as on desktop, so you can widen the scene list or narrow it to give more
room to the page — whichever suits the screen size and the job at hand. A tablet held narrower
than about 800 pixels — upright, or in a split view — switches to the compact layout described
next. This is the natural device for an assistant director following the schedule on set,
or a script supervisor logging takes, all while their edits sync with everyone else's the moment
there is a connection.

The [On set mode](../modes/on-set.md) is made for exactly this. It does not wait for the compact
breakpoint above: it measures the area it is drawn in and picks its own **phone** layout (under
720 pixels), **upright tablet** layout (720 to 1099 pixels, where a sheet opens as a drawer
beside the shot) or **three-column** layout (1100 pixels and more). Its controls are larger on a
touch screen than on a desktop.

## On a phone

A phone's screen is too narrow for the same layout side by side, so the workspace switches to a
**compact layout**: the side panels are no longer shown docked next to the centre but tucked away
behind their own toolbar controls, opened one at a time over the content rather than beside it — on
a phone, an opened left panel fills the whole width, and the right panel rises from the bottom as a
sheet. The toolbar also drops the project title and mode name, and on a phone it folds **Export**,
the project settings and **Help** into its **⋮** menu. The screenplay mode in particular reflows its
page to the narrower width rather than shrinking the whole layout down to an unreadable size. The
mode switcher, the toolbar's essential controls and the [sync status and
presence](how-collaboration-works.md#the-sync-status-indicator) indicators all stay reachable.

On a phone, the right panel (inspector, versions, help) is a **sheet** at the bottom of the screen:

- Selecting something in the centre opens it on the **lower half**, so what you selected stays in
  view above; select something else and the sheet follows without moving. The panel button of the
  toolbar opens it over the **whole** screen, and so does **Help** in the Budget and Production
  modes, whose help is a tab of that panel. The other modes show their help in a window of its own.
- Drag its **handle** or its row of tabs to change its height, or tap the handle to go from half to
  whole and back. Drag it well below the middle, or flick it down, to close it; scrolling inside it
  does not move it.
- Touching a text field of the sheet raises it over the whole screen. While you type somewhere else,
  the sheet steps aside and comes back when the keyboard leaves.
- While the keyboard is up, the mode switcher and the status bar are hidden to leave room.

A panel that covers the screen also gets out of your way:

- Choosing something in the left panel (a sequence, a shot, a shooting day, a record), or creating
  a record, a shot or a day from it, **closes the panel** and shows what you chose.
- The **Resources** mode opens on its lists, and comes back to them once no record is chosen.
- The **back** button or gesture of an Android phone closes the open panel before it leaves the
  project. In Resources it returns to the lists, and leaves the project from there. The back
  button of the toolbar always leaves the project.

Some windows rise from the bottom as sheets too: tagging a passage, picking a set, a shot, a crew
position, a camera or a lens, a person for a task, a note, a conflict, what a floor plan shows
(**View**), the other modes and their order, and choosing what to export or import. Drag one down,
tap above it or use the back button to close it. The others, an export's options included, stay in
the middle of the screen.

A few things are not on a phone: the screenplay is written in the styled editor only (there is no
raw Fountain mode), and the shot list's **Board** and **Floor plans** views are [read
only](../modes/shot-list.md#reading-on-a-narrow-window), as on a tablet in the compact layout:
drawing and editing them take a wide window.

![The breakdown on a phone, with the inspector open on the lower half](/img/screenshots/phone-breakdown-inspector.png)

### The modes on a phone

The band at the bottom shows **four modes and More**, each with its name. **More** opens a sheet
holding the other modes; pick one, and the band shows its icon and its name in place of **More**
until you leave it. Tap it again to reach the others. Until you choose otherwise, the four are
**Screenplay**, **Schedule**, **On set** and **Production**.

![The bar, the sheet of the other modes, and the choice of their order](/img/screenshots/phone-modes.png)

To choose which modes stay in the band, tap **More**, then **Choose the mode order**. Drag a mode by
its handle: the first four are in the band, the others in **More**. Each move is kept at once.
**Classic order** puts everything back; it only shows once you have changed something.

This order belongs to the device you set it on: it is not shared with the project or with your other
devices. It only counts while the window is as narrow as an upright phone; anything wider shows every
mode, in the usual order.

## Exporting from a phone

Choose **Export** (in the ⋮ menu on a phone) and pick what to export: a PDF, a spreadsheet, a
Fountain file or a portable project package. These are the same formats as on desktop, described
in [Exporting your work](../exports/exporting-your-work.md); only where the file goes differs.

On an **Android** phone or tablet, the application then asks where the export goes:

- **Save on this device**: the system asks where to put the file, in the phone's own storage or
  in a cloud-storage app it offers. An export made of several files, such as call sheets, asks for
  a folder once and writes all of them there. A file of the same name already in it is replaced.
- **Share**: the system's sharing menu sends the file to another app or another person, by email
  for instance.

Closing the question, or the system's own screen, exports nothing.

On an **iPhone or iPad**, the export goes straight to the **share sheet**, which also offers to save
it in Files.

## Joining and sharing on a small screen

Joining a shared project on a tablet or a phone favours the camera: the [joining
screen](joining-a-project.md) opens straight onto its **Scan (tablet)** tab rather than a field to
paste a link into, since typing a long invite link on a touch keyboard is exactly the friction
scanning avoids. Switching a project to another relay can scan a relay's QR code the same way.
Hosting a relay yourself, on the other hand, stays a desktop feature — see [Sharing a
project](sharing-a-project.md#hosting-is-desktop-only).
