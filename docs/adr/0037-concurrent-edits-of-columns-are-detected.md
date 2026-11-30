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
columns of the side that edited, one for each device that edited. The delete stays (as before).
Whichever of the two replicas receives the other's write second records it, under the same id; a
replica that deleted a row it had edited itself has no card. Deleting a parent that tombstones its
children in one tick raises a conflict only on a row somebody edited. A project version restore that
tombstones a row another replica edited raises the same card; its plain overwrites of a column go to
the journal only. Bringing the row back lifts every tombstone
the very tick of its own deletion stamped (the history tables, which a decision writes in its own
tick, are never lifted nor deleted again), as ordinary stamped writes, and puts back the edit the
card shows where the row does not hold it, on a live row too, **recording every non-ignored value
it replaces** under an id derived from the stamp it replaced (an open conflict for a long text, a
journal entry otherwise): a second card of the same row, or an old card of a row restored otherwise,
never overwrites in silence. A deletion that comes from a project version restore tombstones
hundreds of unrelated rows in one tick, so its card (the conflict records it, `isFromRestore`, from
the quiet tick every replica reads alike) lifts only the row, the rows it belongs to that fell in the
tick and the rows that belong to it; it waits only for the rows **that set** belongs to
(`ocptOwnershipReferences`, a guard test over the foreign keys of the schema classifies each one as
owner or lookup), and is refused when a value it would write names a deleted row. Leaving it deleted
never deletes live work: a row that is live without a standing decision to bring it back is answered
`changed`, and over a standing restore it puts back exactly the rows that restore lifted.

**Writes that are no person's edit are never read as one.** The versions this replica stamps while
applying a changeset (what it derives from a text, the conflict rows, a scrub), except the stamps
the changeset itself carries, are recorded in `sync_quiet_ticks` (keyed by device, so a copied file's
ticks are not this replica's) as engine ticks, and the tick of a project version restore that wrote
something as a restore tick; the ticks of a changeset travel in its payload (`quiet`). An engine
write never raises anything. A restore's overwrites of a column go to the journal only, never a
card, so restoring a version while another replica edits converges quietly; its deletes are cards.
Quiet ticks no current stamp carries any more are forgotten.

**Deciding reuses the decisions of the screenplay** (`sync_conflict_decisions`, immutable rows, a
verdict derived from the set). *Keep* writes only the decision. *Take the other* and *edit* write the
column through a stamped write in the same transaction, when the value differs from what is in place,
and the decision carries that write's stamp (`writeDeviceId`, `writeVersion`): two concurrent writes
that come from decisions about the **same** conflict create no new row, and the conflict reopens (the
decisions stand side by side with different outcomes), exactly as two decisions about a passage do.
An informed decision, written after both are known, replaces them. A stale decision is refused. A
conflict stays a conflict and is never a conflict about a conflict.

**Erasing a person is a fact, and the fact drives the scrub.** A person row tombstoned is not an
erasure: a project version restore tombstones people too, and undoing it brings them back. The
erasure writes a row of `person_erasures` in its transaction, grow-only and synchronised, out of the
version payload so that restoring an older version never forgets it; every replica records it in its
own `local_erasures` when it receives it, which is what makes a restore of its versions scrub the
person. A project from before the fact existed gets its facts, stamped, from `local_erasures` at the
session start. Only the facts drive what follows. The erasure itself scrubs, with no changeset to
wait for, every conflict about the person and every decision about such a conflict (emptied and
tombstoned) and what they say in the payloads of the parked changesets that can be read as JSON; and
after a changeset that touches what an erasure concerns, a replica blanks again, as stamped
idempotent writes, the person's row (a concurrent edit may have brought a value back), the rows only
they own (positions, skills, unavailabilities, candidacies, assets) and the roles cast with them,
and scrubs a conflict or a decision that arrived later. A parked payload is **blanked, never
stripped of a stamp**: a stamp that is dropped may be the insert of a row, which then never applies
(a column that cannot be null, a row others reference) and holds back every later changeset of its
device for ever. The person's stamps take the values of the erasure, an owned row's owned columns
are emptied, the texts of a conflict or a decision about them are emptied, and each is tombstoned;
identity, references and bookkeeping stay. A payload is blanked when it is parked and when a person
is erased, and read again only for a person a changeset newly says is erased; the conflicts a
changeset rescans are those it brought or the engine wrote for it. What concerns a person is their
row, the rows only they own and a kept value that is their id; a row that merely links them (a
location's contact, a crew assignment, a budget line) keeps its conflicts, and an edit-versus-delete
card of such a row loses only the edited value that is their id, keeping its other values and its
decisions. A local erasure of a person who is live and not blank, brought back by a version restore
under an older build, is forgotten and not made a fact. No edit-versus-delete conflict is raised
for a person or for the rows only they own. The package export and the snapshot
scrub both tables the same way and drop the parked payloads. What cannot be reached: a parked
payload that is not JSON, the parts of a conflict row that say nothing of the person on their own,
the relay's copies, and the bytes of freed pages of the file. The decisions table is otherwise
immutable; this is its one exception.

**The history tables stay out of the version payload**: conflicts, decisions and the two local
tables record what happened, and a restore that tombstoned them would remove what the other replicas
show.

## Consequences

Each replica pays one read of the knowledge table per changeset, two indexed lookups of the highest
version of its own stamps (`row_field_versions` is indexed by device and version, and by version),
a read of the quiet table for the versions of a candidate only, and one candidate check per incoming
stamp that meets a stamp of its own (a replay or a foreign stamp costs a range lookup). The
knowledge is seeded once per open project, and for a device nobody has heard of when its first
changeset arrives; the scrub runs only when a person was erased and the changeset touches what an
erasure concerns. Applying a changeset of about two thousand stamps
costs the same within measurement error; a changeset in which every column of seventy-seven rows
contradicts the replica's own is about three times slower, by the rows it writes.

Two replicas that edited the same column before either pushed always produce a conflict at the
replica that receives the other's changeset first, and the replica that already knew the other's
write may produce none; the row arrives with the next changeset. A chain (A loses to B, then B loses
to C) gives one row per lost value, each about the column and not about the chain.

Not solved here: the conflict view and the marks on the objects, which read what this exposes. A
replica restored from a backup under the same device id reuses versions it already pushed: nothing
says which of them were quiet.
