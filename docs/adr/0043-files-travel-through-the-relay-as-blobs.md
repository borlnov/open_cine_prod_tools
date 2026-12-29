<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# 0043 - Files travel through the relay as blobs

## Status

Accepted. Amends [0009](0009-offline-first-sync-through-a-domain-blind-relay.md): the relay gains
four routes for opaque files, and stays blind to what they are. What a relay keeps of an erased
person beside their files is taken out by
[0047](0047-a-device-cleans-what-the-relay-keeps.md). Completes
[0039](0039-owned-photos-next-to-the-project.md), which made the continuity photos files the app
owns.
Amended by [0046](0046-every-file-of-a-project-is-its-own.md): the default cap of a blob is 20 MiB,
a blob can be deleted (the files of an erased person), and a document is fetched only when asked.

## Context

A continuity photo is useless on one phone only: the costume department takes it, the script
supervisor and the hair and make-up department need it at the next take, on their own devices.
ADR 0039 made such a photo a file the app owns, named by the SHA-256 of its bytes and recorded by a
synchronised `assets` row. The row travels in a changeset like any other; the bytes have no way to
travel.

ADR 0009 gave the relay five routes: changesets, snapshots and a live socket. None carries a file
on its own. A snapshot does hold files, but it is read whole in memory and sent in base64, which is
sized for bringing up a new device, not for a few hundred photos a day arriving one by one while
the crew is shooting.

The constraints of ADR 0009 still hold: the relay must not learn the domain, must stay one small
binary any production can host, and must keep working against older builds of the app.

## Decision

**The relay stores opaque blobs under a content-derived id.** A blob is bytes, keyed by the
lowercase hex SHA-256 of those bytes, in a `blobs` table of the project. The relay never learns
that a blob is a photo, which row names it, or whether it is still wanted.

**Four routes, behind the same project token:** `PUT` a blob (raw bytes, refused unless they hash
to the id, idempotent), `GET` it, `HEAD` it, and `GET` the list of the project's blob ids, which
lets two relays reconcile their blobs as they already reconcile changesets. A stored blob pings the
project's live socket, since a device may be waiting for it.

**The size is capped at the source and at the relay.** No blob is cut into pieces: a photo is
reduced on the device before it exists (ADR 0039), and the relay refuses a blob over its per-blob
cap and a project over its quota (2 MiB and 2 GiB by default, both configurable), with codes of
their own.

**The client moves bytes after the row, and only the bytes it can prove.** The thumbnail goes up
before the row is pushed and the image after it, so a device that receives the row finds the
thumbnail already there. A receiving device fetches the thumbnails of every row whose file it
lacks, the images ahead for the day and on demand, and keeps a download only when it hashes to the
digest the row names. Where each transfer stands is a local table, never synchronised and never in
a version. A failed transfer is retried, never raised to the user as an error: a missing file is a
grey tile.

**An older relay is told apart from a missing blob.** A relay with no blob routes answers a plain
`404`; one that knows blobs names the code (`unknownBlob`, in the body or, for a `HEAD`, in a
header). The client marks the first as carrying no photos, says so on screen, and keeps
synchronising everything else.

**A snapshot leaves out the files a blob carries**, since they travel on their own; the portable
package (ADR 0021) still carries them.

## Consequences

What it buys: a photo taken on one phone reaches the others in a few seconds over the set's
network, without the relay learning anything new about the domain; a relay hosted for someone else
still never parses what it holds; and an instance not yet updated keeps synchronising the rows.

What it costs: the relay now stores files, so its disk grows with the shoot and needs the quota;
nothing ever deletes a blob, as nothing ever deletes an owned file (ADR 0039), so a project's blobs
only grow; and a production must update its relay to share photos, the app saying so meanwhile.

The encryption of payloads that ADR 0009 left to a record of its own would have to cover the blobs
too.

## Alternatives considered

- **The bytes in the changeset of the row** — rejected: a changeset is sized for column edits, and
  every device would download every full image, wanted or not.
- **A file service of its own (S3 or similar) beside the relay** — rejected: a second thing to host
  and secure, which a production on a location with no internet cannot reach.
- **A photo in the snapshot only** — rejected: a snapshot is rebuilt rarely and read whole, and a
  photo is needed at the next take.
