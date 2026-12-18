<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# 0042 - Take notes and planned sound are rows

## Status

Accepted. Builds on [0037](0037-concurrent-edits-of-columns-are-detected.md) and
[0040](0040-the-live-state-of-the-shoot.md).

## Context

A script supervisor writes a few words about almost every take: "false start", "boom in shot",
"line missed by Anna", "eyeline wrong". On paper it is a column of free text. On a phone held in
one hand between two takes, typing it is too slow, and on a shared project it has a worse problem:
two people noting the same take at the same moment write the same column.

ADR 0037 detects concurrent writes of a column and keeps what loses, which is right for a framing
or a call-sheet note that someone wrote with care, and wrong here. Two people adding "boom in
shot" and "plane" to one text field would produce a conflict to settle in the middle of a shoot,
for two notes that never disagreed.

Sound has a related problem. Ambiences, room tones and wild lines are recorded without a camera,
but they are planned like shots: the assistant director places "room tone, the kitchen" on the
day the crew is in the kitchen. The schedule only places shots.

## Decision

**A note on a take is a row of `take_tags`, one per note.** A note is either a phrase of a seeded
vocabulary or a text typed on set, under a family (image, sound, acting, dialogue, continuity,
form, directing, other), and it may name a character, a camera or a microphone. Its id is
deterministic on the take, the phrase or the typed text, and what it names: two devices that note
the same thing write the same row, removing a note tombstones it and adding it again revives the
same row. Every column is ignored by the conflict policy, so a note is never a conflict. "False
start" and "Incomplete" are ordinary notes, not verdicts.

**A seeded phrase is stored by its key, not its words.** The vocabulary is worded in both
languages of the app, and a project stores the key, so the same note reads in English on one phone
and in French on another, and rewording a phrase never rewrites a project. A typed text is kept as
typed.

**The attachments of a sound-only take are rows too.** A sound-only take may be attached to any
number of sequences, through `take_scenes`, one row per sequence under a deterministic id, for the
same reason as the notes: two devices attaching the same sequence write the same row.

**A planned sound-only take is a shot of a particular nature, not a list of its own.** A shot with
a `soundOnlyKind` (lines, ambience, room tone, effect) has no camera fields. It lives in its
sequence beside the image shots, ranked in its own series, so adding one renumbers no image shot;
the schedule places it like any shot, and its takes are keyed on it like the takes of any shot. A
sound-only take improvised on set, with no planned shot, is numbered per day instead and attached
to whatever it was recorded for.

## Consequences

What it buys: a note is two touches from a list, or a few typed letters; two people noting the
same take never conflict, and never lose a note; the report reads in the language of the device
that prints it; and an ambience is planned, called and recorded with the tools that already plan,
call and record shots.

What it costs: a take's notes are a set, not a sentence, so their order is the order they were
added and a nuance has to fit in one tag; a role merged or deleted is not rewritten in the notes
that name it, since the id contains it (the note keeps its text and loses the name); and every
reader that is about the camera has to leave the sound-only shots out, which the shot list does
through one list of image shots.

## Alternatives considered

- **A text column, with the conflict policy turned off for it** — rejected: two notes typed at
  once would still lose one of them, silently this time.
- **Phrases stored in the words of the device that added them** — rejected: a crew mixing
  languages would print a report in two.
- **A separate list of planned sound recordings** — rejected: the schedule, the call sheet, the
  shooting plan and the take cascade would each need to learn a second kind of thing to place.
