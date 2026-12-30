# Production

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

## What this mode is for

The Production mode holds the production itself: the **milestones**, which are the dates the
project cannot move (the first day of shooting, the picture lock, a festival), and the **tasks**
left to do before them (ask for a permit, book a boat, write the press kit).

One plan serves the whole project, series or not, so there is no episode selector and no left
panel. It is a list of dates and a list of things to do, not a project management tool: tasks are
not linked to each other, have no sub-tasks and are never ordered by hand. Their place comes from
their dates. The application sends no reminder.

The plan is shown in one of two views, chosen at the top: **Timeline** or **Board**. The
application remembers your choice on this device. Beside them are the list of people that
[filters the tasks](#filtering-by-person) and the **New** button.

![The timeline, with a late task selected and its sheet on the right](/img/screenshots/production-timeline.png)

An empty plan offers two buttons instead: **New task** and **New milestone**.

## Milestones

A milestone has a **name**, a **date** and a **description**. Create one with **New**, then
**Milestone**: it is dated thirty days from today, its sheet opens in the right panel, and you type
its name.

The sheet also says how far the date is (**In 12 days**, **Today**, **12 days ago**) and how many
of its tasks are done. **Task for this milestone** creates a task already filed under it.

Moving a milestone **does not move its tasks**. Those whose deadline now falls after it are marked
**After milestone**, and you decide what to move.

**Delete milestone** asks for confirmation and deletes no task: the dialog says how many are kept,
and they move to **No milestone**.

## Tasks

Create a task with **New**, then **Task**. It starts today, has a deadline one week later counting
today, is **To do** and has no milestone. A task created from a milestone's sheet also stops at
that milestone, when the date is still to come and falls within that week.

Click a task to open its sheet:

- **Title** and **Description**;
- its status: **To do**, **In progress** or **Done**;
- **Start** and **Deadline**, two calendar days, both included. A start set after the deadline
  pushes the deadline to it; a deadline set before the start pulls the start to it;
- **Milestone**: the one it comes under, or **No milestone**;
- **Assigned to**: one or several people of the [Resources](resources.md). **Person** opens the
  list, which you search by name or position; the cross beside a name removes it. Deleting a person
  in the Resources also takes them off their tasks;
- **Delete task**, which asks for confirmation.

A task is **late** while it is not done and its deadline is before today. It is **after its
milestone** when its deadline falls after the milestone's date, done or not. The sheet says both,
with the number of days; on the timeline and the board a task shows one mark, **Late** first.

The status bar at the bottom counts the late tasks in red, all the tasks and the finished ones,
whatever the filter, and names the next milestone that has not passed with the days left to it.

## The timeline

The timeline lists the milestones by date, each with its tasks below, then the tasks of **No
milestone** when there are some. Beside a milestone you read its date and, for its tasks, how many
are done out of how many. The arrow before it folds the group: a thin line then shows the span of
its tasks.

On the right, each **bar** is a task and each **diamond** a milestone, over the months and weeks. A
dashed line on a task's row marks the day of its milestone, and a vertical line marks **today**.
The days of shooting are shaded behind: they are read from the [Schedule](schedule.md), cancelled
days left out, and cannot be changed here. A legend under the timeline explains the colours, and the
orange end of a bar due after its milestone. A date of another year than today's carries its year.

**Weeks** and **Months** set two widths of a day, the buttons beside them zoom out and in, and
**Today** brings the present back into view. To zoom freely, pinch with two fingers on a touch
screen or a trackpad, or hold **Ctrl** (**Cmd** on a Mac) and turn the mouse wheel: what is under
the fingers or the pointer stays there. A phone has no zoom buttons. The width is remembered on the
device, and the header numbers every day, or only some weeks and months, as room allows. Scroll in
both directions; on a computer, **Shift** and the mouse wheel scroll sideways, as
does the scrollbar. Going to the board and back shows the same days and the same rows.

### Moving dates on the timeline

With a mouse:

- drag a bar to move the task, keeping its length;
- drag one of its ends to change its start or its deadline, never below one day (on a very short
  bar, take it just beyond the end: the whole bar moves it);
- drag a diamond to move a milestone, alone.

The dates show beside what you drag. Nothing is saved until you let go, and **Esc** gives up. The
timeline does not scroll by itself when you reach its edge.

With the keyboard, on a bar or diamond you have clicked: **←** and **→** move it by a day, and
**Shift** with them moves a task's deadline. **Enter** or **Space** selects the one that has the
focus.

With a finger, a swipe scrolls. **Hold** a bar, then drag it to move it. **Tap** a task's bar, then
drag one of the round **knobs** at its ends to change its start or deadline. A mouse can drag the
knobs too. While something is held, it is drawn slightly see-through, with a shadow. On a phone,
the rows scroll if need be to keep the bar you tapped above the sheet.

## The board

![The board, one column per status](/img/screenshots/production-board.png)

The board has one column per status: **To do**, **In progress** and **Done**. The first two are
sorted by deadline, the closest first; **Done** the latest first. A card gives the title, the
milestone, the people, the deadline and the **Late** or **After milestone** mark.

Change a status by dragging a card to another column (hold it first with a finger), or through the
card's own menu, **Move to…**. **Esc** gives up a drag.

## Filtering by person

The list at the top of both views shows **Everyone**'s tasks, the **Unassigned** ones, or those of
one person who has a task. The milestones stay on the timeline. The filter goes back to
**Everyone** when it would hide the task you are opening or creating, or when its person has no
task left. It is not remembered.

## The exports

The toolbar's **Export** control offers two documents, besides the project package:

- **Production timeline** (PDF): the milestones, the tasks with the initials of the people on them,
  and the days of shooting, on landscape pages at the project's page format. It covers the whole
  months of the exported milestones and tasks, from the first to the last; a day of shooting outside
  them does not appear. Lateness is written in words too, so it reads in black and white.
- **Tasks workbook** (XLSX): one row per task, with its milestone, start, deadline, status and
  people.

Each asks two things first: **Tasks of** (**Everyone** or one person) and **Include the finished
tasks**, ticked at first. The filter of the screen has no effect on them. With everyone's tasks, the
PDF keeps every milestone, even one without a task; limited to one person, it keeps only those
holding one of their tasks.

## On a phone

![The timeline on a phone](/img/screenshots/production-timeline-phone.png)

The header wraps onto two lines, the names column is narrower (a mark is an icon there, and the
people, dates and counts are left out), the legend is not shown, and **New** is the round **+**
button at the bottom. Tapping a task or a milestone opens its sheet over the lower half of the
screen, so what you chose stays in view.

![A task's sheet on the lower half of a phone screen](/img/screenshots/production-sheet-phone.png)

On the board, a column takes most of the width: swipe to reach the others. A card held near an edge
brings the next column. **Export** and **Help** are in the **⋮** menu. More in
[Working on a tablet or phone](../collaboration/tablet-and-phone.md).

## On a shared project

Each row and card with a conflict is marked, and the right panel's **Conflicts** tab settles it.
An **Alerts** tab points out a task whose deadline is before its start, which only happens when two
devices each changed one of the two dates: the timeline and the board then show it on its deadline
day until you correct it. See [Conflicts, alerts and
names](../collaboration/conflicts-and-alerts.md).

## Previewing an old version

While you [preview a version](../concepts/read-only-preview.md), the plan is read only: there is no
**New**, nothing can be dragged, a card has no menu, a sheet cannot be edited or deleted. The two
views, the exports and the help stay.

## The help

The first time you open the Production mode on a device, a short help opens by itself: three pages
you swipe through (or step with **Previous** / **Next**, or the arrow keys), on milestones and
tasks, the timeline, and the board with the exports. **Skip** or **Done**, or Escape, closes it,
and the mode is then not shown the help again by itself.

- Tick **Don't show the help when a mode opens** to turn the automatic help off for every mode.
- **Help for this mode** is the button at the top of the **Help** tab of the right panel. The **?**
  of the toolbar opens that tab; on a phone, the **Help** entry of the **⋮** menu does. It is
  offered while you look at an old version too.
- In the app settings, the **Help** switch turns the automatic help back on: each mode then shows
  its help again the next time you open it.
- It does not open by itself while you look at an old version, nor when you arrive from another
  mode to see a given object (a conflict, say); it waits for the next opening.

This is kept on the device, never in the project.
