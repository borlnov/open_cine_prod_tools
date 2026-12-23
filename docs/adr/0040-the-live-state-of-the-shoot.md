<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# 0040 - The live state of the shoot

## Status

Accepted. Builds on [0010](0010-sync-ready-data-model-prerequisites.md),
[0034](0034-one-bloc-per-view-inside-a-production-mode.md),
[0036](0036-scene-identity-is-synchronised.md), [0037](0037-concurrent-edits-of-columns-are-detected.md)
and [0038](0038-a-merge-prevents-meaningless-doubles-and-shows-the-rest.md).

## Context

The on-set mode follows a shoot as it happens. Several phones and tablets of one crew look at the
same day: the script supervisor says which shot is being shot and records its takes, the director
of photography and the sound note what their devices recorded, the others read. What the mode
writes is of two different natures, and the existing record of a project (the synchronised
tables, the project versions) was built for only one of them:

- **The shot being shot** is a pointer that moves twenty times an hour and that every device must
  follow within a second. It is not a fact about the film: nobody will ever want a version to
  bring it back.
- **The takes** are the record of the shoot. What the cameras and the recorders hold is named
  after them, the editor reads them through the script supervisor's report, and losing one or
  renumbering it breaks the link between a file and its slate.

Three constraints come from the sync design. Two devices often write the *same* thing while apart
(two phones both starting take 4, or designating a shot), which must converge on one row instead
of becoming a double the merge then has to show (ADR 0038). A write that loses must not vanish
silently where it matters (ADR 0037). And no row is ever deleted (ADR 0010).

## Decision

**The pointer is synchronised and kept out of the versions.** `active_shots` holds one row per
shooting day, whose id *is* the day's id, naming the shot being shot. Two devices designating a
shot of the same day write the same row, the field merge keeps the last designation, and no
conflict is raised (the table is modeless in the conflict policy). A cleared designation is a null
shot, never a delete. The table stays out of the version payload and its digest: restoring a
version would otherwise move the screen of the whole crew back to an old shot.

**The takes are in the versions, under deterministic ids.** `takes` is synchronised and in the
payload (format 5): a version brings back the takes it held, so a restore rewinds the shoot too.
A take's id is derived from its shot and its number, so two devices creating take 4 of a shot
apart write the same row, and the marks each device gave it survive side by side. **A take number
is never edited**: it is what the slate showed. A shot that has live takes, and an episode whose
shots have some, cannot be deleted until the takes are, since what follows would take numbers the
slates already used.

**One status of a shot, written by an explicit gesture.** The progress of the shoot is the shot
list's own `status` column (to shoot, shot, retake), which the shot list and the schedule already
show; the mode keeps no second one. A good take does not validate a shot: `Shot validated` is a
gesture of its own, and it can be undone. `To redo` sets the status and nothing else; moving the
shot to another day is the schedule's job.

**A verdict, and opinions, never a computed result.** The script supervisor's verdict sits on the
take (undecided, good, no good) and `Circled` beside it. Each recording device carries its own
opinion on its own line of the take, and it never changes the verdict: the app does not compute
whether a take is good from the opinions, and it does not record who gave one, since what matters
on a set is that the file is not good, not who said so.

**Roles are views, not permissions.** The seven roles (script supervisor, director and first
assistant, director of photography, sound, production, hair-makeup-costume, set and props) are a
preference of the device, never synchronised and never written on a row. Anyone may designate a
shot, record a take or validate. A role chooses which body the mode draws and which gesture it
puts first; every role writes through the same view blocs (ADR 0034).

**A discrete gesture is pushed at once.** Designating, validating, creating a take, a verdict, a
circle, the stop of a timer and a deletion are sent to the relay as soon as they are written,
instead of waiting for the two-second pause the sync session leaves after typing.

## Consequences

What it buys: every device shows the same shot without waiting for a pause (under 150 ms
measured over the loopback interface, a real Wi-Fi adding its own latency); two devices that did
the same thing while apart end up with one row, not a double; a version is a faithful record of
what was shot; and the progress of the shoot is visible in the shot list and the schedule without
either of them knowing the mode exists.

What it costs: a restore rewinds the takes, which a crew restoring a version taken before the day's
shoot must know; a mistaken take can only be deleted, never renumbered, and only the last take of a
shot gives its number back; and since no role is recorded, the app cannot say who validated a shot
or judged a take. A production that needs to restrict who writes on set needs permissions that do
not exist (ADR 0009: whoever holds the project holds all of it).

The pointer is one row per day, which leaves room for a second unit as a column of that row rather
than a new table.

## Alternatives considered

- **The pointer in the versions** — rejected: restoring a version would move every screen on set.
- **A take numbered by whichever device created it first, under a random id** — rejected: two
  devices apart would create two takes 4, which a merge can only show as a double to settle by
  hand in the middle of a shoot.
- **A shot validated by its first good take** — rejected: a good take is often followed by one
  more for safety, and the director decides when the shot is done.
- **Roles as permissions** — rejected: a crew swaps phones, and a script supervisor who is ill is
  replaced by whoever is there; a permission would stop the shoot for a setting.
