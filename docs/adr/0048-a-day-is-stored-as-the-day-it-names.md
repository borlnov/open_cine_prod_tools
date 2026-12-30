<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# 0048 - A day is stored as the day it names

## Status

Accepted.

## Context

A project holds calendar days (a shooting day, a deadline, a birth date, the day a rented element
goes back) and instants (when a take was recorded, when a conflict was detected). Both were drift
`dateTime()` columns stored as text: an instant is written with its offset and read back in the
reading device's zone, which is right for it. A day was written the same way, as the writer's local
midnight, `2026-03-02T00:00:00.000 +01:00`, and read through `.toLocal()`: a device west of the
writer read the day before. A shared project, and a file carried across zones, showed the wrong
day.

Two constraints bound the fix. The released 0.7.0 exchanges changesets with later builds, column by
column and in the same format, so whatever is written has to read as the right day there; its
drift reads a text with no zone by appending a `Z`, so a bare `2026-03-02` would throw. And the
schema of the open cycle (version 8) is not released, so its migration step can still change.

## Decision

**A calendar day is stored as `yyyy-MM-ddT00:00:00.000Z`, and read from its first ten characters.**

- The day columns (`ocptDayColumns`, `lib/models/rules/ocpt_stored_day.dart`) are `TEXT` columns
  with `OcptDayConverter` instead of `dateTime()`: the same SQL type, so no table changes. The
  converter reads the day the text names, whatever follows it (an offset, a `Z`, nothing), as a
  local midnight, which is what the rest of the app works with. It writes the one form above,
  dropping the time of the value given.
- Every other date column is an instant. A guard test lists each date column of the schema as one
  or the other, so a new one has to choose.
- The version 8 migration step rewrites the days of an older file in that form, **without a
  stamp**: every replica makes the same text of the same row.
- A changeset is brought to that form for the day columns where it is merged, before anything is
  compared or stored, and so are the values that conflicts and decisions hold, when they are read.
  The same day written in two zones is one value.
- A project version keeps writing a day as a local midnight with no zone, which was already the
  same day everywhere, and reads any form through the same rule.

## Consequences

- A day reads the same on every device. The writer's zone is lost, on purpose.
- A file written by a build of the version 8 cycle before this decision is not migrated again: its
  days keep their offset until written again, and read right all the same.
- A 0.7.0 peer reads the new form as a UTC midnight of the right day, but keeps reading through
  `toLocal()` in a few places (the sun times, the value shown on a conflict), and compares a text
  it wrote itself with offset against the new form as two different values. Both end with the
  update of that device.
- A day is compared as text in SQL. The canonical form sorts by day; an equality on a column of a
  file not yet rewritten would need `substr(column, 1, 10)`.

## Alternatives considered

- A bare `yyyy-MM-dd`: unreadable by 0.7.0.
- An integer day number: a table change on twenty columns, and unreadable by 0.7.0.
- Keeping the offset and reading it: every query, sort and merge would have to apply the same rule
  to values that differ for the same day.
