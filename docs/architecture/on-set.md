<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# Architecture — the on-set mode

Following the shoot from the set: which shot is being shot today, and whether it is done.

## What the mode is

- The mode lives in `lib/ui/pages/workspace/modes/on_set/` and sits between the schedule and the
  budget in the mode switcher (`OcptWorkspaceMode.onSet`). It is **phone first**: the centre is one
  column (`OcptOnSetView`), at most 480 px wide and centred on a wider window, with no dock. The
  toolbar carries a chip naming the day followed (`D2 ▾`), which opens the day sheet; the bottom
  bar opens `Next up`.
- It reads **the whole schedule and every episode's shot list**, like the schedule (ADR 0019): a
  shooting day belongs to no episode, so the shell draws no episode selector. The read is the one
  the schedule uses, `ocptReadShotLists` (`lib/ui/pages/workspace/blocs/ocpt_shot_lists_read.dart`),
  and the day's order and hours come from `OcptSchedulePlanSnapshot` built over empty catalogues,
  since this mode only reads blocks, hours and shots.
- It follows **one day at a time**. `ocptOnSetDefaultDay` (`lib/models/rules/ocpt_on_set_day.dart`)
  picks today's day, failing that the next one to come, failing that the last one shot. A project
  with no day gets a screen saying so and a button that switches to the schedule: no shot can be
  designated without a day.

## The data

- **`active_shots`** (`OcptActiveShotsTable`) holds the shot being shot on each day. It is
  synchronised, so every device of the crew sees the same current shot, and the row's **id is the
  shooting day's id**: two devices designating a shot on the same day write the same row, which the
  field-level merge settles (the last designation wins, no conflict is raised — the table is
  `ocptConflictModelessTables`, every column ignored by `ocpt_conflict_policy.dart`). A cleared
  designation is a row with a null `shotId`, never a delete (ADR 0010).
- `active_shots` is **out of the version payload and its digest**, on purpose: it is the living
  state of the
  shoot, and restoring a version would move the screen of the whole crew to the shot that was
  current when the version was saved. The reason is written beside the table.
- **`takes`** (`OcptTakesTable`) holds the takes of the shots: one row per attempt, with its
  number, the shooting day it was made on, the verdict of the script supervisor (`result`:
  undecided, good, no good), whether it is circled, whether it was shot without sound (copied
  from the shot when the take is created), how long it ran and when it was recorded. It is
  synchronised, **and in the version payload** (format 5) and its digest: unlike the designation,
  the takes are the record of the shoot, which a version must be able to bring back. Its id is
  deterministic (`ocptTakeId`: the shot's id and the number), so two devices that write take 3 of a
  shot at the same time write the same row. A shot or an episode deleted tombstones its takes
  (`OcptTakeCascadeOps`). A take stays a row of its shot whatever the day it was made on: the
  `shootingDayId` only says when.
- `OcptOnSetService` (`lib/managers/projects/services/`) reads and writes both, answering an
  `OcptDatabaseStatus` like every project service, and refuses a write on a read-only preview.
- **What validating a shot writes is the shot list's own `status` column**
  (`toShoot`, `shot`, `retake`). The shot list and the schedule show it without being told, and
  nothing else keeps the progress of the shoot. Undoing a validation writes `toShoot`; `To redo`
  writes `retake`.
- The size of the text is a preference of the device (`OcptPropertiesManager.onSetTextSize`),
  never shared.

## The blocs

- `OcptOnSetBloc` is the mode bloc (ADR 0034). It holds the data, the day followed
  (`selectedDayId`), the shot looked at (`consultedShotId`, this device's alone), the open sheet
  (`OcptOnSetPanel`) and the text size. Its reload scopes are `plan` (the schedule and the shot
  lists) and `onSet` (the designations); a change applied from a replica reloads both. A reload
  drops a day or a shot looked at that disappeared.
- `OcptOnSetShotBloc` is the only view bloc: it writes what a tap on the shot does — designating,
  validating, undoing, redoing — through `writeImmediately`, then asks the mode bloc to read the
  data again. A failed write sets `hasWriteError`, which the mode turns into a notice.
- Nothing is confirmed by a dialog: each gesture is undone by the next one, and no gesture
  deletes anything.
- **Shown shot.** The banner and the body are about `OcptOnSetState.shownShot`: the shot looked at
  while there is one, else the current one. Looking at another shot never changes the current
  shot; `Make it the current shot` does, and `Live ▸` (the band, or the bottom bar) goes back.
- **Read-only preview.** A gesture that writes is withheld, not disabled, under a read-only
  preview: the widgets take null callbacks.

## The screen

- Three control heights only, which depend on the pointer and never on the width of the window.
  `OcptOnSetMetrics` (`lib/constants/ocpt_on_set_metrics.dart`, a `ThemeExtension`) holds two
  instances: `touch` (48 for a chip or an icon button, 56 for a list row, a secondary button or a
  sheet header, 64 for the buttons that decide, gap 8), and `pointer` (28, 36 and 40, gap 8, the
  density of the rest of the app). `OcptOnSetMode` picks `touch` when `PlatformManager.isMobile`
  (a phone or a tablet) and `pointer` otherwise, and hands it to `OcptOnSetView`, whose
  `ocptOnSetThemeOf(base, metrics)` applies it to the mode's subtree and puts it in the theme's
  extensions; every widget reads it back with `OcptOnSetMetrics.of(context)`, and none declares a
  size of its own. A list row holds one line of text, so it keeps its height whatever the metrics.
  The shot banner is at least one large height and grows when its two lines need more (the pointer
  metrics, a larger text size), never with the shot's status; the bottom bar is one medium button
  plus 24 of padding (80 with the touch metrics), and the body takes what is left. Fonts are not
  part of it.
  `test/ui/pages/workspace/modes/on_set/on_set_mode_heights_test.dart` freezes both sets, the touch
  one on a 390 by 844 phone.
- The toolbar chip lives in the shell's own 44 px toolbar and keeps its height; the shell's status
  bar (the validated shots of the day, `3/8`) is a few pixels shorter than 24 on the test theme
  (23), which the body absorbs.
- The bottom bar's central gesture appears only when it means something: `{done}/{total} ▸` once
  the current shot is validated and a next shot exists, `Live ▸` while another shot is looked at.
- `Next up` lists the day's blocks in the schedule's order and hours: a shot is a row to tap, a
  planned sound-only take shows a microphone instead of its size, anything else (a meal, a move)
  is a grey line that only gives its hour.
- A shot with no take shows `No take for this shot` and a full-width `Validate shot`. Nothing else
  is offered yet: takes, the text of the scene and continuity are not part of the mode.

## What is not here

Roles and card tracking in the day sheet, a `New shot` gesture, folds, takes (`Takes` and `+ Take`)
and the screenplay text and continuity tabs are absent, not greyed out.
