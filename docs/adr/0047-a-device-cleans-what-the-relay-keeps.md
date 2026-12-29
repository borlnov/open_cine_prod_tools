<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# 0047 - A device cleans what the relay keeps

## Status

Accepted. Amends [0009](0009-offline-first-sync-through-a-domain-blind-relay.md) (what a snapshot
upload does, the relay's routes), [0036](0036-scene-identity-is-synchronised.md) (the pruning its
`sequenceUpTo` rule was written for), [0043](0043-files-travel-through-the-relay-as-blobs.md) and
[0046](0046-every-file-of-a-project-is-its-own.md) (what a relay keeps of an erased person).

## Context

A shared project is a log of changes kept by a relay that knows nothing of the domain. Deleting a
person blanks their data on every device, but the relay's past changes and snapshots still held it.

The relay also dropped the changes a snapshot covered. Only a joining device reads a snapshot, so a
device that was offline while another published one (which every relay switch does) never received
the changes it had not read.

## Decision

**The relay keeps the whole log, one snapshot and one opaque mark per project**, and lets a client
replace the content of one past changeset whose identity it repeats, naming the content it was made
from by its SHA-256. It still parses nothing.

**A device does the cleaning.** After a sync run, a device that knows of erased people and finds
another mark than `v1:<SHA-256 of their sorted ids>` blanks every changeset of the log that names
them, with the rule that already blanks its parked changesets, publishes a new snapshot, checks the
relay holds it, and writes the mark last. A blanked stamp is never removed: a row whose insert is
missing would never apply.

**A later rule is left alone.** The number of the mark is the version of the blanking rule. A device
cleans when the mark is not there, cannot be read, is of an earlier rule or is for other people, and
leaves a mark of a later rule for the same people: two versions of the app would otherwise clean over
each other for ever. With other people it cleans as usual, and the later version cleans again, once.

**A replacement made from an older read is refused.** Two devices may clean at once, or one may
blank what it reads while another cleans, each knowing another deletion. The later replacement would
write back what the earlier took out, under a mark saying it is gone. The relay compares and writes
in one transaction and answers that the content changed: the cleaning then ends with no mark, and
starts again later.

**It also blanks as it reads**, forgetting the mark before it replaces anything, so that what an
offline device pushes later does not stay. A replacement that does not go through holds its reading
cursor before that changeset, since a cleaning that read the log earlier may still write its mark.

**Publishing a snapshot forgets the mark**, since the publisher may not know of a deletion.

**A relay of an earlier release is left alone**: its `404` carries none of our errors.

## Consequences

What it buys: a device that was away loses nothing, and once everybody and the relay are updated, the
details of a deleted person leave the relay's database as soon as a device that knows of the deletion
synchronises.

What it costs:

- **The log grows without bound**, the changeset that seeds a new relay included.
- A cleaning reads the whole log once per new erasure and per relay, in one answer, since the log
  has no pages, and sends a full copy. Every publication costs one more cleaning.
- The interface stays free: large bodies, the zip and the digest run in isolates and the blanking
  yields. On 20 000 changes and a 40 MB project (desktop, debug build) the longest stretches left
  are 60 ms blanking, up to 190 ms handing bodies to and from an isolate and 250 ms in SQLite
  while the copy is built.
- A device that keeps a changeset parked does not clean; another has to.
- A relay holding a snapshot numbered above the log, as apps up to v0.5.1 numbered them from their
  own clock, drops the new one until a later change passes that number.
- A relay of an earlier release keeps everything. So does a backup of a relay's database made
  earlier.
- **An older app does not forget the mark when it publishes.** A copy it sends of a project it has
  not synchronised holds the deleted person until the next erasure or publication by a newer one.
- A device unaware of the deletion that publishes between the moment the cleaning reads its own
  copy back and the moment it writes the mark leaves that older copy behind a current mark, until
  the next erasure or publication.
- Nothing locks the log: a device whose replacement is refused starts its cleaning again, and two
  that clean at once may both do so.
- A full copy is not compared in this way. One sent late by a device unaware of a deletion is dropped
  by the relay when it stops short of the held one, and is the window above when it reaches as far.
- The mark says which erasures were cleaned, not that nothing arrived since: an original copied
  later to a cleaned relay by reconciliation stays until a device reads it.

## Alternatives considered

- **The relay blanking the log**: it would have to learn what a changeset holds.
- **Removing the changesets that name the person**: they carry other rows and the inserts later
  changes rest on.
- **Writing the log anew under a new project id**: every device would have to pair again.
