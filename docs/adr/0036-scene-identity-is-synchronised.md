<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# 0036 - Scene identity is synchronised, the text has a lineage, and a changeset never blocks

## Status

Accepted. Amends [ADR-0010](0010-sync-ready-data-model-prerequisites.md): `scenes` is no longer kept
out of the merge, and the text of a screenplay is no longer a column merged against a snapshot.

## Context

ADR 0010 kept `scenes` out of the merge: a scene row was derived from the screenplay text and
recomputed on each replica after every merge, under a random UUID minted by whichever replica saw
the heading first. Eight synchronised tables name a scene by that id — `shots`, `shot_coverages`,
`breakdown_tags`, `scene_breakdowns`, `scene_elements`, `shooting_day_blocks`, `scene_sets` and
`floor_plan_symbols`. Two replicas that indexed the same text therefore held two ids for one scene,
and a changeset carrying a shot of one replica failed its foreign key on the other at `COMMIT`.

The failure was worse than a lost edit. It left `OcptMergeService.applyChangeset` as a raw
exception, `pullAndApply` never reached the line advancing the pull cursor, and the session went
offline and read the same changeset again on every try: **one changeset that cannot apply stopped
the whole project from syncing**, for good.

Deriving the id from the text does not fix it. The matching of an index against a text depends on
the path that led to it: A renames scene 2 and saves, then inserts a scene before it and saves; B
receives both at once and, matching what is left in order, hands the id of scene 2 to the new
scene. Same text, different identities. No local rule, even a deterministic one, converges: the
identity has to be data the replicas exchange.

## Decision

**`scenes` is synchronised for its identity** — `id`, `screenplayId`, `heading`, `sceneNumber`,
`position` and `isDeleted` are stamped, pushed and merged per column like any other table.
`charStart` and `charEnd`, which move with every keystroke for every following scene, stay **local to
each replica**: `ocptSynchronisedLocalColumns` names them, `OcptRowStampService` never stamps them,
the merge ignores an incoming stamp on them and starts a received row at 0 until the derivation that
closes the transaction measures it.

**A new scene gets a deterministic id**: UUID v5 of the screenplay, the SHA-256 digest of the text
and the heading's index (`ocptDeterministicSceneId`). Two replicas that save the same text mint the
same scene, and a tombstone under that id is revived when the heading is typed again.

**A changeset applies in two phases.** Every generic row first, scenes and the rows naming them
included; then the texts, then what is derived from them (scene index, cast, coverage, breakdown),
once for each screenplay a changeset touched. The derivation finds the rows the author wrote and
matches them.

**The derivation of the engine path never creates nor tombstones a scene**, and rewrites no
identity column: every heading of a text another replica wrote arrived with its row, and a replica
must not destroy a scene in the name of a text it alone holds. Only a user's save does either.

**Duplicates are folded, by count.** A heading may name several scenes, so two rows are not
duplicates for sharing a heading and a position — two replicas that each appended a different scene
under one heading put both at the same position. For each heading the live rows are counted against
the occurrences of that heading in the text being reconciled: up to that count each row is its own
scene; only the rows beyond it are one scene minted twice, and they are folded into the lowest id
(`OcptSceneIndexMergeOps.mergeScene`), every row naming them re-pointed (deduped where the survivor
has the equivalent). What the user wrote on a deduped row is merged into the survivor's first: the
breakdown status further along, the larger element quantity, the notes joined (the survivor's first,
a blank line between) when they differ. It runs on the engine path only, as a pure function of the
rows and the text, so identically on every replica: duplicates only come from rows received from
another replica, and a user who deletes one of several same-heading scenes must lose that scene's
row, its children detached, not fold it into another. It also heals a project shared before this
decision, once its scene rows are stamped: the session does it at start
(`OcptChangesetService.stampUnstampedScenes`), after pulling what the relay still carries, since a
stamp needs the device id a schema migration does not have.

**A changeset never blocks the others.** One the merge cannot apply — a foreign key or a NOT NULL
constraint failing (a row naming one this replica lacks, or editing a column of one it lacks), a
table or a column this build does not know, a payload it cannot read — is kept in the local
`sync_parked_changesets` table (schema v6) and the pull cursor moves on. Those waiting for another
changeset are tried again before each pull and after its batch, whichever relay carried what they
wait for; the others only change with a new build and are tried once per session. Other database
errors (disk, I/O) still raise. What is parked is visible: the sync status carries the count and the
dominant reason, and the status bar's panel says it. Parking is safe because the resolution of a
column is commutative: the order in which changesets apply does not change the result. One order
is kept: once a changeset of a device is parked, the later ones of that device **on the same
relay** are parked behind it.

**Mixed builds fail closed.** A changeset now carries a `format` (2; the absent key reads as 1). A
build that predates `scenes` being synchronised refuses its changesets as naming an unknown table
and goes offline, while still pushing; a build that has it parks, rather than applies or drops, what
an older peer sends and cannot be applied (reason: older peer). A file at schema v6 is refused at
opening by an older build (ADR 0022). Every replica of a shared project has to update.

**A snapshot's `sequenceUpTo` is a position in the relay's log.** It was the outbox high-water mark,
a Lamport version of the device's own stamps, while the relay deletes every changeset at or below
it: a replica pointed at a relay already holding other replicas' changesets pruned changesets its
snapshot did not cover. It is now the `lastAppliedSequence` of that relay, held short of the lowest
changeset this replica has parked for it, which is not in its file.

*Amendment (2026-12-28):*
a relay no longer prunes its log on a snapshot upload, and keeps the copy reaching the
furthest ([0047](0047-a-device-cleans-what-the-relay-keeps.md)). The rule above stands.

## The text of a screenplay has a lineage

The text was the other column two replicas could not agree on. It was merged by a three-way line
merge against the newest `screenplay_snapshots` row, which is wrong as soon as one side saved twice
(its newest snapshot predates only its own last save) and absent once pruned; on an overlap nothing
was written, so the replicas stayed diverged, and the conflict lived in a list in memory; a clean
merge rewrote the text under a stamp of the merging device, which sent it back; and an editor buffer
loaded before a merge overwrote it on its next save, in a successor stamp no detection could see.

**`screenplays.fountainText` is local to each replica** (`ocptSynchronisedLocalColumns`), the working
text, never stamped nor pushed. What replicas exchange is **`screenplay_revisions`**, a synchronised
table of immutable rows: a line delta against what the revision was written over (which also says
what it removed, so it applies backwards), a digest of the text, the author's version and device.
**`screenplay_sync_heads`**, local, remembers the leaves of the history this replica integrated and
the text they merge into. At every push the text is **sealed**: recorded as a revision written over
the head, or as a root whose id derives from the digest of the text when the replica has no head,
so two replicas holding the same text when they start sharing make the same root (the upgrade of a
project shared by an older build is that very push). A project nobody shares holds no revision.

The text of a replica is the **merge of the leaves** of the history: the complete revisions nothing
descends from. One leaf is the text; several are merged in id order by a three-way line merge
against their maximal common ancestors, which keeps every clean region of both sides. **The merge is
written nowhere.** A first design wrote a merge revision with an id derived from its two parents;
it does not settle, since replicas that merge different subsets of the leaves build different merge
trees and keep merging each other's, a revision per replica per round, for ever. As a function of
the revisions alone, the text is the same on every replica that holds the same ones, whatever the
order they arrived in. The next edit records the merge: it is written over all the leaves, which
takes them off every frontier.

On a passage both sides changed, the side whose revision has the greater `(authorVersion,
authorDeviceId)` stays in the text — a rule that does not depend on which replica computes it — and
the other is written to **`sync_conflicts`**, a synchronised table with an id derived from the step
of the merge and the passage, so a conflict two replicas detect is one row. Without a common
ancestor to reconstruct (a history not whole, an older build) the whole text of the later side
stays and the other whole text is the conflict. The conflicts survive the session. Deciding them is
described below.

`screenplay_snapshots` becomes **local**: a device's own safety copies, stamped and pushed no
longer, its pruning tombstones kept as marks (`ocptLocalTombstonedTables`). The migration removes
its stamps and those of `screenplays.fountainText`, and an older build's changeset naming them is
ignored for those columns and that table rather than refused.

The editor's save takes the text its buffer was loaded from. A stored text that is no longer that
base changed meanwhile, and the three are merged instead of the buffer overwriting the stored text.
`OcptSyncManager` announces what each run applied, the mode blocs read their data again, and the
editor replaces a clean buffer with the stored text silently.

**Roots are the same row everywhere.** A root's id derives from the digest of its text, so its
authorship is fixed too (version 0, no device, a fixed creation time): the whole-text fallback and
the choice of a winner read the authorship, and two replicas that wrote their own would pick
different winners and stay diverged.

**A text that cannot be rebuilt makes the merge wait, visibly.** A revision whose delta does not
apply or whose digest does not match, or a common ancestor that cannot be rebuilt, is not set aside
silently: the merge writes nothing, the changeset that brought the revision is rolled back and
parked (`missingDependency`, which the sync panel counts) and tried again after each pull, once what
it waits for has arrived. A whole text is set aside only for truly unrelated roots.

**A conflict, once recorded, is never written over.** Its row is written only when absent, so a
resolution made since cannot be reopened by a later merge recomputing the step. The price is that a
step superseded when another leaf arrives can leave a conflict about a passage a later step repeats:
the same lost passage can appear in more than one row, and the conflict view groups them by passage.
Each row carries the id of the **step** that wrote it (`stepId`, derived from the revisions the step
merged and the leaf it merged in): rows of one step are two passages and never group, whatever
their texts; rows of different steps group when the same device and version lost the same text over
the same base text and one side of their context is equal, whichever leaf the step ended on, which
is what a later leaf with a smaller id changes. The row that stands for the card is one whose kept
passage is found in the text.

**An empty revision is no authorship.** A decision that leaves the text alone is sealed with a
version above everything its replica has seen, which says nothing of who wrote the passages two
sides disagree on: counting it would let a replica flip a passage it never touched, depending on
when it happened to decide. The author of a side is its latest **non-empty** revision, read
recursively through the parents of an empty one (`OcptRevisionGraph.authorOf`), so the rows record
the real authors and the same merge gives the same winner with or without the decision.

**Rebuilding a text costs the distance to a text already known.** The head's text, a **checkpoint**
(`screenplay_text_checkpoints`, local: the four deepest revisions at a multiple of fifty in their
chain, and the leaves last integrated), a root, or a revision written over several parents is the
nearest anchor; the deltas are applied back down on the lines, split once, and only the target's
digest (and a checkpoint's) is checked. The number kept is bounded because each one is the whole
text: one for every fifty revisions would grow the file and the memory of every merge for ever. A
history of two thousand revisions over a five thousand line text stays near a second for a
fast-forward and for a merge forking deep in it, which a test pins; the first rebuild on a history
that has no checkpoint yet walks from its root once.

**Older builds.** A changeset of format 1 applies like any other: the text it stamps as a column is
a local column here and is dropped, and a snapshot row it carries is ignored; it is parked only on a
real failure (reason: older peer). Its text reaches the others once its sender updates and seals its
own, as a root; two replicas whose texts had already diverged then get a whole-text conflict, which
is the truth of their state. Every replica of a shared project has to update.

## The rule about synchronised tables

AGENTS.md says a new synchronised table has to reach `OcptProjectVersionCodec`'s payload, its
`contentDigest`, `applyPayload` and `hydratePreview` together. That holds for any table that holds
what the user edits. It does **not** hold for a table that records history or sync state rather than
content — the screenplay snapshots already were such a case — because putting it in a version would
make a restore tombstone rows other replicas need. Such a table is either local (no `is_deleted`,
and so not synchronised at all: `sync_parked_changesets`, `sync_relay_cursors`,
`screenplay_sync_heads`, or `screenplay_snapshots`, which keeps its pruning mark and is listed in
`ocptLocalTombstonedTables`) or synchronised and left out of the payload on purpose, with the
reason written beside it: `screenplay_revisions` and `sync_conflicts`, which a restore must not
tombstone — the text a restore writes differs from the head and is sealed at the next push like any
edit.

## Deciding a conflict

A decision about a conflict is an **immutable row** of `sync_conflict_decisions`, a synchronised
table out of the version payload for the reason of the other history tables. It carries the choice,
the passage it leaves in the text and the one it took out, its author and time, the revision it
sealed, and `replacedIds`: the ids of every decision standing for the conflict when it was made,
and of those they replaced. Nothing updates, merges or deletes a row, so the table is a grow-only
set, and **where a conflict stands is derived from the set** (`ocptConflictVerdict`): the decisions
no other replaces stand; none is open, one outcome resolved, several outcomes reopened, whichever
order the rows arrived in. An earlier design stored one record in a column of the conflict row and
merged records on receipt; it stamped the merged record as the incoming device (dropping an unpushed
local decision from the outbox), was not associative when decisions agree, and wrote nothing a later
stale save could merge against. A set has none of these.

Deciding seals a revision over every leaf of the history (an empty delta when the text is left
alone), so a later stale save merges against it and cannot recompute the passage as a new conflict.
A resolution is an edit like any other: two different decisions made apart reopen **the same**
conflict, and never become a conflict about a conflict. The merge tells them apart by **sides**: a
side is what is reachable from it minus the common ancestors of that step (a merged accumulation is
a side too). A conflict is recorded no more when each side holds, in its own part, the revision of a
decision about the same conflict, and the passage each side kept is a contiguous run of the lines
that decision left in the text (a hunk covers only the lines the sides differ on, so it is not the
whole outcome; an empty run is allowed for an empty outcome, a blank line or a deleted passage).
Decisions both sides already know are in neither side, so they never hide a later conflict whose
texts happen to equal their outcomes. The decision rows travel in the changeset that carries the
revision they sealed and are applied before the texts merge; a replica that held the revision
without the decision would write one more row, which never changes the text (the winner reads the
revisions alone) and which the grouping folds into the card. The text keeps the deterministic
winner. A conflict decided more than thirty days ago is not shown; nothing is tombstoned.

Editing a card whose passage no version is found for (rewritten since) starts from what stands
between the lines around it (`ocptLocateGap`), when both sides of that context still surround a
gap, and saving replaces it; otherwise it starts from the first candidate and the result is only
recorded.

**Device names** travel in `sync_devices`, a synchronised table written by each device for itself;
a blank name overwrites the name written before. Like the history tables it stays out of the
version payload. The presence frame is unchanged; the avatars look the name up by device id.

## Consequences

`ocpt_scene_id_convergence_test.dart` reproduces the failure and passes: two scene ids that used to
diverge converge, and the shot added on the new scene reaches the other replica. A project shared
by an earlier build converges once each replica has stamped its scenes; the duplicates fold, and the
changesets the old engine refused are replayed from the parked table.

Two edits of the same heading that contradict each other no longer leave the texts diverged: the
texts converge, the heading of the side written last stays, and the other is a conflict. A scene
contested that way keeps its identity (`ocptDeterministicSceneId`), but the text under it may still
move, which detaches nothing.

Not solved here: the conflicts of the other modes' columns. A replica that merged a
subset of the revisions before the rest arrived may have written a conflict row the final merge does
not repeat, so a passage can be told more than once. The history is never pruned.

A scene whose id was minted by a replica and folded into another leaves a tombstone; a changeset
adding a child to that tombstoned id that arrives after the fold stays pointing at it, hidden with
its scene.
