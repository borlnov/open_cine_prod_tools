<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# 0037 - Concurrent edits of columns are detected, and what loses is kept

## Status

Accepted. Completes [ADR-0036](0036-scene-identity-is-synchronised.md) for the columns of every
other table: the text of a screenplay already kept what a merge set aside, the other columns lost
it silently.

## Context

The per-column merge of [ADR-0010](0010-sync-ready-data-model-prerequisites.md) converges: of two
writes of a column, the one with the higher `(version, deviceId)` stays. It also loses the other
write without a trace. Two people who typed a different framing for the same shot never learn that
one of the two is gone, and a long note written in the call sheet of a day is replaced by a
colleague's.

A Lamport clock gives half of what detection needs: a write made in knowledge of another has a
higher version. It cannot say the opposite, that a write with a higher version was made in
knowledge of the lower one: the replica may have been edited a lot, or have seen unrelated stamps
of others.

## Decision

**What each replica has applied is recorded, and carried.** The local table
`sync_device_knowledge` says, for each other device, which of its versions this replica applied. A
changeset carries the stamps of the pushing device above the version it stopped at for that relay
(`since`) up to the highest it carries: a replica that applies it knows every write of that device
in that range, which it records **in the transaction that applies it**, and nothing else. The
structure is a contiguous prefix plus ranges (`OcptVersionCoverage`), and not "the highest version
seen", because a later changeset of a device can be applied through one relay while an earlier one
waits parked, or on another relay: a maximum would claim knowledge of writes never applied. Every
changeset carries the pushing device's table (`knowledge`); a changeset without it (an older build's)
says nothing of what its writer saw, and nothing is detected for it. A project upgraded to this
schema seeds the table from the stamps the file holds, and so does a copy of another replica's file
for the devices it has no row for.

**Concurrent means neither writer had seen the other's write.** When an incoming stamp meets a
stamp of the same column that **this replica** wrote, with a different value, and the writer's
`knowledge` of this device does not contain that stamp's version, the two writes are concurrent.
The replica that holds one of the two detects it, on receiving the other: an edit made before seeing
the peer's, but pushed after pulling it, is detected by its author at that pull. A write already
applied (its version is in the coverage that was held before the changeset) is a replay and raises
nothing; nor do equal values, nor a column the policy ignores. The winner stays the one the stamps
pick: nothing about convergence changes. What changes is that the value that loses is recorded in
`sync_conflicts` under an id derived from the table, row, column and the stamp that lost, written
only when absent, so two replicas that detect it write one row. Candidates are collected while the
rows are overlaid and settled after every row of the changeset is applied, in the same
transaction, so the decisions a changeset carries are known when its candidates are settled.

**A policy says what each column is** (`ocpt_conflict_policy.dart`, with a guard test that fails on
a column nobody classified): a long text is a conflict to decide, a short value is an entry of the
journal of what was overwritten automatically (`fieldJournal`, same table, no decision needed to
leave it, and the value can be taken back), and what the application computes or files away is
ignored. A field whose input spans several lines is long; four single-line texts of the address book
and the notes of the link tables are long too, since overwriting them in silence could hurt.

**An edit meeting a delete is one conflict about the row**, gathering the edited non-ignored
columns of the side that edited. The delete stays (as before). Deleting a parent that tombstones its
children in one tick raises a conflict only on a row somebody edited. Bringing the row back lifts
every tombstone stamped by the very same tick as the deletion, as ordinary stamped writes; a row
whose parent another deletion took cannot be restored alone and is refused.

**Writes that are no person's edit are never read as one.** The versions this replica stamps while
applying a changeset (what it derives from a text, the conflict rows, a scrub) are recorded in
`sync_quiet_ticks` as engine ticks, and the tick of a project version restore as a restore tick;
the ticks of a changeset travel in its payload (`quiet`). An engine write never raises anything. A
restore writes to the journal only, never a card, so restoring a version while another replica edits
converges quietly. (A restore that deletes a row another replica edited leaves the edit in the
deleted row, with no card.)

**Deciding reuses the decisions of the screenplay** (`sync_conflict_decisions`, immutable rows, a
verdict derived from the set). *Keep* writes only the decision. *Take the other* and *edit* write the
column through a stamped write in the same transaction, when the value differs from what is in place,
and the decision carries that write's stamp (`writeDeviceId`, `writeVersion`): two concurrent writes
that come from decisions about the **same** conflict create no new row, and the conflict reopens (the
decisions stand side by side with different outcomes), exactly as two decisions about a passage do.
An informed decision, written after both are known, replaces them. A stale decision is refused. A
conflict stays a conflict and is never a conflict about a conflict.

**Erasing a person erases what the merges kept of them.** After every changeset, a replica blanks
again, as stamped idempotent writes, the row of an erased person (a concurrent edit may have brought
a value back), the rows only they own, and the roles cast with them; and every conflict about the
person, their rows, or holding their id in a kept value, and every decision about such a conflict, is
emptied and tombstoned. A conflict that arrives after the erasure is scrubbed on receipt, and one an
erasure meets later is scrubbed when it arrives. No edit-versus-delete conflict is raised for a
person or a row about an erased person, so nothing can restore them. The decisions table is
otherwise immutable; this is its one exception. (The relay holds changesets opaquely and is out of
reach, as for the rest of an erasure.)

**The history tables stay out of the version payload**: conflicts, decisions and the two local
tables record what happened, and a restore that tombstoned them would remove what the other replicas
show.

## Consequences

Each replica pays one read of the knowledge and quiet tables per changeset, an aggregate over the
stamps of its own device, and one candidate check per incoming stamp that meets a stamp of its own
(a replay or a foreign stamp costs a range lookup). Applying a changeset of about two thousand stamps
costs the same within measurement error; a changeset in which every column of seventy-seven rows
contradicts the replica's own is about three times slower, by the rows it writes.

Two replicas that edited the same column before either pushed always produce a conflict at the
replica that receives the other's changeset first, and the replica that already knew the other's
write may produce none; the row arrives with the next changeset. A chain (A loses to B, then B loses
to C) gives one row per lost value, each about the column and not about the chain.

Not solved here: the conflict view and the marks on the objects, which read what this exposes, and
a restore that tombstones a row another replica edited.
