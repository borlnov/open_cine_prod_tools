<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# 0036 - Scene identity is synchronised, and a changeset never blocks

## Status

Accepted. Amends [ADR-0010](0010-sync-ready-data-model-prerequisites.md): `scenes` is no longer kept
out of the merge.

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
matches them. `screenplay_snapshots` rows are applied after the texts, since the base of a text
merge is the newest snapshot this replica holds and the sender's copies must not stand in for it.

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

## The rule about synchronised tables

AGENTS.md says a new synchronised table has to reach `OcptProjectVersionCodec`'s payload, its
`contentDigest`, `applyPayload` and `hydratePreview` together. That holds for any table that holds
what the user edits. It does **not** hold for a table that records history or sync state rather than
content — the screenplay snapshots already were such a case — because putting it in a version would
make a restore tombstone rows other replicas need. Such a table is either local (no `is_deleted`,
and so not synchronised at all: `sync_parked_changesets`, `sync_relay_cursors`) or synchronised and
left out of the payload on purpose, with the reason written beside it.

## Consequences

`ocpt_scene_id_convergence_test.dart` reproduces the failure and passes: two scene ids that used to
diverge converge, and the shot added on the new scene reaches the other replica. A project shared
by an earlier build converges once each replica has stamped its scenes; the duplicates fold, and the
changesets the old engine refused are replayed from the parked table.

Not solved here: two edits of the same heading that contradict each other still leave the texts
diverged, as before, since the base of a text merge is still the newest snapshot and a conflict
still writes nothing. A scene contested that way can be tombstoned and recreated at each save of one
side, which detaches its shots. Both belong to how a screenplay's text is merged, not to its
identity.

A scene whose id was minted by a replica and folded into another leaves a tombstone; a changeset
adding a child to that tombstoned id that arrives after the fold stays pointing at it, hidden with
its scene.
