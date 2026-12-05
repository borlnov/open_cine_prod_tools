<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# 0038 - A merge prevents meaningless doubles, and shows the rest

## Status

Accepted. Completes [ADR-0036](0036-scene-identity-is-synchronised.md) and
[ADR-0037](0037-concurrent-edits-of-columns-are-detected.md): they made the merge converge and tell
what it set aside, this one says what a merge may leave in a project and what the application then
does about it.

## Context

Two replicas that edit apart can each create the same fact: the same link between a scene and a
set, the character a new cue introduces, the scene of one heading. A random id for each leaves two
rows for one fact, which every list and every count then has to tell apart. A first attempt at
repairing such states by rewriting them (folding the doubles, moving the rows hanging from a
deleted owner, deleting orphans) moved or lost what people had written, could keep a changeset
from applying, and raised alerts about ordinary deletions. It was dropped.

## Decision

**Never rewrite or move what a person wrote on its own.** What is prevented is prevented where the
row is created; what cannot be prevented is shown, and a person decides.

1. **A link row has the id of its pair.** `scene_sets`, `scene_elements`, `role_elements`,
   `role_episodes`, `role_candidates`, `shooting_slot_cast`, `shooting_block_candidates` and
   `scene_breakdowns` (one per scene) are created under a UUID v5 of the table and the ids they
   link (`ocptDeterministicLinkId`). The services already looked a pair up before creating it;
   they now also create it under that id, so two replicas write the same row and the per-column
   merge of ADR 0037 settles what they put in it (a long note raises one conflict, a short value a
   journal entry, two equal creations nothing). A row of an older build under a random id is reused
   as before. Several crew rows of one person, several blocks of one shot and overlapping coverage
   ranges are meant and keep random ids.
   What a creation says of a column nobody typed in (a default, or what the engine minted) is a
   **floor stamp** (version 0, below every tick): it creates the row on a replica that has none
   and loses to anything else, so a default never beats a typed value whichever replica has the
   higher clock. The id of the row and what the person supplied carry the tick.
2. **A character of the text is one role.** The role a reconciliation creates gets
   `ocptDeterministicScreenplayRoleId(name)`, its episode link the id of its pair. An id that
   already holds a row (a deleted role of the name, which a cue that comes back does not resurrect,
   or a live role that was renamed) is passed over for the next generation of the name, the same on
   every replica that holds the same rows: the new role is fresh and uncast, as it always was. Two
   replicas whose rows differ (one deleted generation 0, the other 0 and 1) each mint a live
   generation, and may end with two live roles for one character: nothing may resurrect or delete
   one on a person's behalf, so the outcome is the duplicate-role alert (6), with its merge action.
3. **Old doubles are read once and never repaired.** A read that lists or counts a pair keeps the
   row of the lowest id (`ocptFirstRowPerKey`); a write to the pair goes to it; removing a scene
   from a set removes every twin. Nothing is written to settle them.
4. **A fold is a fact.** `scene_folds` (grow-only, synchronised, out of the payload) records that a
   scene was folded into another, written by the fold alone. A row received under a scene that has
   a fold follows the survivor, through the chain of folds, as an engine write (quiet, and a second
   run finds nothing). Never by heading: a scene a person deleted or cut from the text has no fold
   and moves nothing, and two identical headings stay two scenes. A shot written under a scene cut
   from the text is detached, as a save of the text detaches it, so that it stays listed.
5. **Work inside something deleted is a conflict on what was deleted.** A row created or changed by
   a device that did not know of the deletion of an owner of it (`ocptOwnershipReferences`,
   transitively) is told on the topmost deleted owner, once for each deletion and each worker, with
   the list of rows. It is detected like an edit of a deleted row (by the author of one of the two
   writes, from the knowledge of ADR 0037) and decided like it: Restore lifts the deletion, so the
   work is there; Leave deleted keeps it hidden. A deletion that leaves rows nobody touched since,
   an erased person and an engine write raise nothing. A scene cannot be restored (its heading left
   the text): its card only leaves it deleted.
6. **Alerts are computed, never stored, and few.** Hand-made duplicates that two different devices
   created (people of one name that no e-mail or phone tells apart, locations of one name and
   town, sets of one location and name, elements of one category and name, roles of one name and
   one origin: added by hand, or introduced by the text) and the contradictions only a merge
   produces (a cash entry with a debit and a credit, a window ending before it starts, a
   commitment on a line of another poste). Nothing on codes,
   days or the placement of a slot. Only for a paired project. Values are compared without case,
   accents or repeated spaces.
7. **A dismissal is a fact.** `dismissed_alerts` (grow-only, synchronised, out of the payload)
   holds the key of the alerts somebody said are no problem: a digest of the rule, the rows and the
   values compared, so that nothing of the project is in it in clear and the alert returns when a
   row changes. The only actions are dismissing and merging two hand-made roles through the merge
   that already exists.

## Consequences

- Two schema additions to the unreleased v6, both out of the version payload: a restore must not
  forget a fold or an answer.
- A deterministic id is a promise for ever (the namespaces are frozen), like the ones of scenes and
  of the roles of ADR 0030.
- A project with doubles from an older build keeps them: they are read once, and a person can merge
  two roles by hand.
