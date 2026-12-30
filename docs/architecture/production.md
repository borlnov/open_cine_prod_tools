<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# Architecture — the production mode

Holding the production itself: the milestones that stand for the dates the project cannot move, and
the tasks left to do before them.

## What the mode is

- The mode lives in `lib/ui/pages/workspace/modes/production/` and is the last entry of
  `OcptWorkspaceMode` (`production`), after the budget. It has a right dock and **no left dock and
  no episode selector**: one plan serves the whole project, series or not.
- The centre is the plan in one of two views, `Timeline` (the default) or `Board`, over a header
  holding the view switch, the zoom and `Today` (timeline only), the person filter and `New`. An
  empty plan shows an invitation with `New task` and `New milestone` instead.
- The status bar counts the tasks, the finished ones, the late ones (in the shared alert slot of
  `OcptWorkspaceStatusBar`) and names the next milestone that has not passed.

## The data

- Three synchronised tables, schema v8 (`ocpt_migration_v8.dart`), in the version payload (format
  6), its digest, `applyPayload`, `hydratePreview` and the conflict registries: **`milestones`** (a
  name, a date, a description), **`tasks`** (a title, a description, a start date, a deadline, a
  status `toDo`, `inProgress` or `done`, and a nullable milestone) and **`task_assignees`** (one row
  per task and person). `OcptProductionService` writes them and `loadPlan` reads them as one
  `OcptProductionPlan`.
- **Nothing is ordered by hand.** Neither table has a `sortKey`: a place in a list comes from the
  dates. A task belongs to the project and to no episode.
- **`task_assignees` has a deterministic id** (`ocptDeterministicLinkId` over the task and the
  person), so two devices that put one person on one task write one row, and putting them back
  revives it. The row belongs to the person: erasing them takes it away
  (`ocptPersonOwnedColumns`). A deleted person is left out of the assignees at read time.
- **A task keeps the milestone it names when that milestone is deleted.** It reads as one with no
  milestone (`loadPlan` drops an id that is not live), without the row forgetting it, so a milestone
  brought back finds its tasks again. Deleting a milestone therefore deletes no task, and its
  confirmation says how many are kept.
- **Lateness, the position on a milestone and the shown dates are computed, never stored.** The
  rules are pure and in `lib/models/rules/ocpt_production_*.dart`.

## Dates

- A date is a **calendar day**: every computation goes through `ocptDayOf`, which keeps the year,
  month and day, `ocptAddDays` counts on the calendar and `ocptDaysBetween` on UTC midnights, so a
  day of 23 or 25 hours is still one day. They are stored as every calendar day of the file is
  ([`foundations.md`](foundations.md), "Calendar days"), so every device reads the day written.
- **A task is late** while it is not finished and its deadline is before today. It is **after its
  milestone** when its deadline falls after the milestone's day, finished or not. Both are marks:
  moving a milestone moves no task.
- **A start after the deadline**, which two replicas can leave behind by writing one date each, is
  shown brought back to the deadline (`ocptTaskShownDates`); the rows are not rewritten. The sharing
  alerts report it (see below). Editing the start past the deadline pushes the deadline, editing the
  deadline before the start pulls the start, and a resize never goes below one day.
- A new task runs seven days from today, stopping at a milestone that is still to come. A new
  milestone falls thirty days from today.
- **Today** comes from a clock the mode bloc is given, is read again with every reload, by `Today`
  and before a creation, and a timer armed for the next midnight reads it while the mode stays open.
  A timer does not count the time a device sleeps, so the app resumed (`AppLifeCycleManager`) reads
  today and arms it again.

- A date is written without its year when it is that of today (`ocptProductionDayLabel`), in the
  labels, the drag, the milestone picker and the notes.

## Rows, columns and the person filter

- The timeline lists the milestones by date, each with its tasks, then a `No milestone` group only
  when it holds tasks. A milestone with no task still shows. A group folds (not persisted).
- The board has one column per status. To do and In progress sort by deadline, the closest first,
  Done the latest first, then by title and id.
- The person filter (`OcptProductionPersonFilter`: everyone, unassigned, one assignee) is not
  persisted. It is reset when its person takes no task any more, and lifted when it would hide the
  task being inspected.

## The blocs

The mode is split as ADR 0034 describes:

| Bloc | Holds |
| --- | --- |
| `OcptProductionBloc` (mode) | the plan, the people and the shooting days, today, the view, the width of a day, the filter, the shared selection and its cause, the right dock, the write error |
| `OcptProductionInspectorBloc` | the creations, the sheets' picks and the texts typed and not written |
| `OcptProductionTimelineBloc` | the folded groups, the drag in progress, the dates held after a drop, where the view was left |
| `OcptProductionBoardBloc` | the card held and the statuses held after a drop |
| `OcptProductionExportBloc` | the export notice; it reads the mode's state and owns no data |

- **Selection causes** (`OcptProductionSelectionCause`: `none`, `selected`, `created`, `revealed`,
  `reconciled`). Only `created` and `revealed` make a view unfold the group and scroll to the row
  (`bringsIntoView`); revealing a milestone switches to the timeline. A selection flushes the
  pending writes first, a read-only preview clears it, and a reload that no longer holds the row
  drops it.
- **Texts** are written `defaultFieldEditDebounce` (2 s) after the last keystroke, or when the mode
  flushes; creations, dates, status, milestone, people and deletions are written at once, each value
  replaced carrying the base it was chosen from. A deleted row takes what was typed into it.
- A **drag is a preview held in the state**, written once when dropped. The bar, or the card, stays
  where it was dropped (the held dates and statuses, with the ids not read back yet) until the plan
  is read again, so nothing jumps back; a failed write lets go at once. A drag is given up with no
  write when its row goes away, a version is previewed, or (timeline) Escape is pressed or the view
  leaves the tree. A keyboard step is written at once.
- **One row is held at a time.** A second finger on another bar or card starts nothing, and every
  step of a gesture names its row, so that another pointer can neither move nor drop what is held.
  A row taken again before its write is read back starts from the dates dropped.

## The timeline and the board

- The timeline is two lists of rows of one height that scroll together, under a header of months and
  days, with the spans of the shooting days drawn behind (read from the schedule, never edited
  here, cancelled days left out) and today's line. The axis starts on the first day of the month of
  the earliest date (see the knobs below for the room kept before a task) and ends on the last day
  of the month following the latest one, today included.
  It opens with today at the first third of the width, keeps the day at the centre through a change
  of zoom and the days on screen through a longer axis, and does not scroll by itself at the edge
  while something is dragged.
- **The width of a day is continuous**, from 2.5 to 60 px, and kept on the device. `Weeks` and
  `Months` set 22 and 7 px, and are highlighted at those widths only; the two buttons beside them
  multiply or divide it by 1.25 around the centre, and are withheld on a phone. A pinch of two
  fingers (`OcptProductionPinchRecognizer`, which claims both fingers from the scrolls and the long
  press, starts nothing once a bar is held, and ends when its second finger takes a knob), a
  trackpad pinch, and Ctrl (Cmd on macOS) with the wheel zoom around where they are. A gesture holds
  the width in the view and hands it to the mode, which writes it, when it ends.
- **The header and the lines behind follow one rule**
  (`ocptProductionTimelineMarksOf`): each day is numbered and separated when its number fits,
  otherwise the weeks are, one in two or four when they are too close, and the months likewise.
  The PDF has its own axis.
- **The timeline keeps its place** across a switch of view, as long as the mode lives: the view
  tells the bloc, as it leaves the tree, the day at its left edge with the part of it already gone
  past (never a number of pixels, the axis may grow meanwhile) and how far down the rows are, and
  opens there, the rows clamped to what the list then holds. A request to bring a row into view is
  answered once: a move of the selection already answered, or made while the board was shown,
  moves nothing on coming back. A milestone revealed from the board switches the view first, so it
  is still brought into view. A window that crosses the compact width lays the view out
  elsewhere: a key keeps its state, the scrolls included.
- **Mouse and keys**: a bar is dragged to move it, its edges to resize it, a diamond to move a
  milestone, alone. A bar too narrow for two edges and a middle (under 18 px, a day or two in
  `Months`) is moved by the whole of it, and resized just outside it. A selected bar, focused, moves
  a day with the arrows and its deadline with Shift; Enter or Space selects. A diamond has no resize.
- **Touch**: a swipe scrolls; a long press, with a haptic tap, takes a bar.
- **Knobs**: the selected, editable task bar has a round knob of 16 px at each end, which a finger
  or a mouse drags to resize it. Its target is 40 px wide and the row's height, 8 of them on the bar,
  and it claims the pointer as it lands, so that no scroll can take it. Under 40 px of bar, knobs and
  targets stay outside, and the bar is moved by its middle. The axis starts at least 40 px before the
  earliest start of a task, so that its knob is reached.
- **What is held** (long press, mouse drag or knob) is drawn at 0.6 of opacity, with a shadow
  around it and none under it: a grey fill would no longer tell the status.
- **A list that gets shorter keeps the selected row in view**, scrolling just enough, which is what
  brings it above the half sheet of a phone; higher still when the floating button would cover the
  deadline knob.
- **The narrow layout** (the centre under 600 px) narrows the names column, raises the rows, drops
  the legend and the people, dates and counts of the labels, keeping them as semantic labels. At a
  compact width `New` is the floating button, and the right dock is a drawer, or on a phone the
  half-height sheet of `foundations.md`, which leaves the timeline usable above it.
- The board's cards are dragged by a mouse, or taken by a long press on touch, and each card has a
  `Move to …` menu that writes the same status. On a phone a column takes most of the width, the
  columns snap, and a card held near an edge brings the next one. A drop in the card's own column
  writes nothing.

## The inspector

- A task sheet holds the title, what is late or after the milestone, the status, the two dates, the
  milestone, the people (picked from the Resources, searched by name or position, the picker saying
  apart that the Resources hold nobody and that everyone is on the task already), the description
  and `Delete`. A milestone sheet holds the name, the date, how long to go or since, its progress,
  the description, `Task for this milestone` and `Delete`. Both deletions are confirmed by
  `OcptConfirmDialog`, asked by the mode. Both sheets hold the conflicts their row marks, a
  milestone's those of its tasks too.
- The other right dock tabs are `Alerts` (only on a shared project, below), `Versions`, `Help` and
  `Conflicts`.

## The exports

- Two documents from the toolbar's `Export` control, beside the project package: the **timeline** as
  a PDF, landscape at the project's page format, and the **tasks** as an XLSX workbook. Each asks,
  with no preview, for a person (or everyone) and whether to include the finished tasks. The
  services hang off `OcptExportManager` through `MixinOcptProductionExports`.
- With everyone's tasks every milestone stays, even one without a task; limited to one person, only
  the milestones holding one of theirs do. The export bloc flushes the pending edits first and
  exports nothing if one cannot be written.
- The PDF's axis spreads whole months over the page. Its month labels
  (`ocptProductionMonthLabels`, in `lib/models/rules/`) are one every so many months, the fewest
  that leaves each label clear of the next, years replacing months from a step of twelve on. The
  first month is labelled even off the step, unless the next label would squeeze it.
- The words are resolved by the mode and handed in (`OcptProductionTimelineLabels`,
  `OcptProductionXlsxLabels`).

## Conflicts, alerts and previews

- The rows and cards carry `OcptConflictRowMark`, the sheets their conflict group, and
  `OcptProductionConflictHost` brings the object of a conflict or an alert into view once the mode
  is loaded (an assignment brings up its task, a deleted task its milestone), and has what the mode
  holds written before a decision.
- **One alert** can arise here: a task whose deadline is before its start, which only a merge
  produces (`OcptConsistencyRule.windowEndsBeforeStart`, shared with the windows of the Resources and
  the budget). The `Alerts` tab is offered only on a shared project.
- **A read-only preview** withholds every write: no `New`, no drag, no menu, no delete, read-only
  fields, and a banner. The help, the exports and the views stay.

## The help

Three pages (milestones and tasks, the timeline, the board and the exports) through the common part
(`foundations.md`), opening by themselves unless the project is previewed or the mode was reached to
reveal an object. The mode adds no `⋮` entry: the toolbar's help action opens the `Help` tab of the
right dock, which says the same of the view shown and holds the button opening the pages. The
gestures are worded for the platform (a finger on a phone or a tablet, a mouse elsewhere), the way to
add for the width of the window.

## Out of scope

The plan is a list of dates and a list of things to do, not a project management tool:

- **No links between tasks and no sub-tasks**: the dates say the order, and a film's preparation is
  short enough not to need a dependency graph, whose edits two replicas would have to reconcile.
- **No comments or reminders**: the description holds the note, and the app sends nothing.
- **No manual ordering and no import** from another tool.
- **Moving a milestone does not move its tasks**: the mark tells which fall after it, and the person
  decides what to move.
