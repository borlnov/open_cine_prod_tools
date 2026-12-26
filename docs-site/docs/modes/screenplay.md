# Screenplay

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

The Screenplay mode is where you write the screenplay of the selected episode. The application
works in **Fountain** (a plain-text screenplay format), but you never have to think in "code":
you write on a formatted page, or you edit the raw Fountain text with a preview beside it.

![The screenplay mode, showing the styled page](/img/screenshots/screenplay.png)

## The two editing modes

- **Styled editor** — a surface that shows the screenplay the way it will print. Each paragraph
  is a typed block (scene heading, action, character, dialogue…), formatted automatically. With
  page simulation, your text lays onto real paper-sized sheets, printed page numbers included.
- **Raw Fountain text** — a text field where you type the Fountain source directly, with a
  **paper-simulated preview side by side** that shows the formatted result as you go.

To switch between the two: **Ctrl+Shift+M**, or the button of the toolbar that names the other
mode. On a phone the styled editor is the only one, and there is no button. Undo history belongs to
the surface you are on: switching starts a fresh history, so finish an edit before you toggle.

## Zooming the page

You can zoom the page, in the styled editor and in the paper preview of the raw mode (the raw
Fountain text keeps its size). The zoom is the same in both, and it is remembered for you,
whatever the project.

- Use the **`−`**, the percentage and the **`+`** at the right of the status bar. Click the
  percentage for the list of sizes, from 50 % to 200 %, and **Fit to width**: the page then fills
  the width of the area and follows the window when you resize it.
- Hold **Ctrl** (**Cmd** on a Mac) and turn the mouse wheel: one step per notch, around the point
  under the pointer, however far a notch turns on your system. A smooth wheel or a trackpad, which
  send many small movements, steps each time they add up to a notch. A plain wheel still scrolls.
- **Ctrl** and **+** (or **=**) zoom in, **Ctrl** and **−** zoom out, **Ctrl** and **0** go back
  to 100 %.

The pagination does not change with the zoom: the same lines fall on the same pages. When the page
is wider than the area, scroll sideways. On a phone or a narrow window there is no zoom.

## The elements the editor understands

The editor recognises and formats the standard screenplay elements: **scene headings**
(`INT.`/`EXT.`, with a number written `#N#` if needed), **action**, **character** (with
extensions such as `(V.O.)`), **dialogue** and **parentheticals**, **transitions**, **centered
text**, **notes** (kept out of print), plus **sections**, **synopses** and **lyrics**.

A few useful gestures in the styled editor:

- **Tab / Shift+Tab** cycles the current block's type through the six common types and locks it.
- **Enter** starts the block type that normally follows; **Shift+Enter** keeps the same type.
- A block-type menu and the **B / I / U** toggles live in the toolbar; a right-click offers Cut,
  Copy, Paste, Select all, Insert note and Remove note, and a block-type submenu.
- Copy-paste inside the app preserves block types; text pasted from outside is analysed and
  split into the right elements.

## Dual dialogue

Two characters who speak at the same time are written as a **dual dialogue**: the second
character's name ends with `^` (for example `KIM ^`), and the two speeches are printed **side by
side**, one column each, on the page of the preview, the PDF and the sheets of the other modes.
A pair is never cut by a page break: if it does not fit, it moves whole to the next page. A `^`
with no speech right before it to pair with prints as an ordinary dialogue, and a note or any
other line between the two speeches breaks the pair.

In the styled editor you do not type the `^`: put the caret in the second speech and choose
**Dual dialogue** in the right-click menu, in the toolbar's format controls (or their **⋮**
menu), or press **Ctrl+Alt+D** (**Cmd+Alt+D** on macOS). The entry is checked while the speech is
part of a pair, and choosing it again undoes the pairing. It only appears when another speech
sits next to the one you are in. The styled editor keeps the two speeches **one under the other**,
and a **bracket in the left margin** shows they are a pair; a `^` that pairs with nothing appears
dimmed after the character's name. Typing a `^` at the end of a name works too, and the raw Fountain
text shows it as written.

## Notes

A note is text for you and your team that never prints: a reminder, a question for the sound
team, a prop to check. Fountain writes it between double brackets, `[[like this]]`, and the raw
Fountain text shows it that way.

In the styled editor, a note is a small **speech bubble** in the line, and its text sits in a
**card in the margin**, to the right of the page, level with its line:

- **Click a bubble**, or a card, to select the note: its card moves towards the page, joined to
  the bubble by a line, and you can write in it straight away.
- **Enter** or **Escape** takes you back to the screenplay, the cursor just after the bubble.
  **Shift+Enter** starts a new line in the note.
- **Ctrl+Z** undoes the whole edit of a note in one step, even from inside its card.
- To add a note, right-click where it belongs and choose **Insert note**: an empty card opens,
  ready for you to write. If you leave it empty, the note is removed.
- To delete one, use the **Remove note** button of its card, or **Remove note** in the right-click
  menu.

When the window is too narrow for the margin, the cards are hidden and a click on a bubble opens
the note in a **popover** under it, where you write the same way. A click outside closes it. On a
phone the note opens in a **sheet** at the bottom of the screen: a tap above it, a drag down or the
back button closes it. The margin comes back as soon as there is room again.

Find and replace (**Ctrl+F**, **Ctrl+H**) also looks inside the notes: the bubble of a note holding
a match is tinted, and when the current match is inside a note, its card or its popover opens with
the match highlighted. A note cannot hold `]]`, `/*` or `*/`, so a replacement that would put one
there leaves that note unchanged.

A note can run over several lines. Within a paragraph of action or dialogue it cannot hold a blank
line, which would split that paragraph in two; a note standing on lines of its own can.

## The scene panel (on the left)

A resizable panel lists your scenes so you can navigate and jump between them.

About **scene numbers**: an explicit `#N#` is always respected. In styled mode, the editor can
also **display a computed number** for a heading that has none (the *Scene numbers* toggle
in the **⋮** menu, on by default). Computed numbers are display only: they are never written into
your file, and an explicit `#N#` always wins. The preview and the PDF print only explicit
numbers.

## The title page

In styled mode, the title page is an **editable first sheet**. It shows its six fields —
**Title, Credit, Author, Draft date, Contact, Source** — with hints for empty ones, laid out
like a real title page. You edit in place, or via the **Edit…** button in the metadata panel. If
every field is empty, no title page is written; when present, it occupies the whole of page 1 and
does not count in the numbering.

## Importing a screenplay from another format

The application opens a screenplay received from a production — a **Final Draft `.fdx`** or a
**Celtx `.celtx`** — and converts it to Fountain, which becomes your source. Headings, action,
characters, parentheticals, dialogue, transitions, dual dialogue, act breaks, emphasis and the
title page are brought across.

:::caution The conversion is one-way and not exhaustive

An `.fdx` leaves behind its margin notes, its revision marks and its locked pages. A `.celtx`
brings in only its **first** script document. Importing **replaces** the current screenplay: the
application has you **confirm** before it overwrites your text.

:::

## Statistics and tools

- The **status bar** shows live counters over the printable screenplay: number of pages, scenes,
  speaking characters, words and signs.
- The tabbed right-hand panel holds a preview, a scene inspector (heading, speaking characters,
  estimated duration), the title page, the versions, and a **Fountain syntax guide** available
  in both modes.
- **Spell checking** runs as you type: see [Spell check and the
  dictionary](../concepts/spell-check-and-dictionary.md).

## What this mode exports

- a **screenplay PDF** (paginated, with the title page and your explicit scene numbers);
- a **`.fountain`** file (text).

Both suggest a file name that includes the episode, so a screenplay from another episode saved
into the same folder is not overwritten.

## The help

The first time you open the Screenplay mode on a device, a short help opens by itself: four pages
you swipe through (or step with **Previous** / **Next**, or the arrow keys), on writing with Enter
and Tab, the type of a block, the notes and finding and laying out. The first three pages describe
styled editing, and the first says so where raw editing exists. A window of 600 px or less, a
phone's, has three: the notes page is left out, and the find page does not name the page simulation.
The wording follows your window, also when you resize it with the help open: the block type is the
toolbar's dropdown on a wide window and the **Format** button on a narrower one. **Skip** or
**Done**, or Escape, closes it, and the mode is then not shown the help again by itself.

- Tick **Don't show the help when a mode opens** to turn the automatic help off for every mode.
- **Help for this mode**, in the **⋮** menu of the toolbar, opens it again at any time.
- In the app settings, the **Help** switch turns the automatic help back on: each mode then shows
  its help again the next time you open it.
- It does not open by itself while you look at an old version, nor while the raw Fountain text is
  shown; it waits for the next opening. An empty screenplay does not prevent it.

This is kept on the device, never in the project.
