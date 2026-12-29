<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# 0046 - Every file of a project is its own copy

## Status

Accepted, its limit on a relay's past amended by
[0047](0047-a-device-cleans-what-the-relay-keeps.md).
Replaces the reference of [0013](0013-binary-assets-referenced-by-path.md) for the kinds
it still covered. Completes [0039](0039-owned-photos-next-to-the-project.md) and
[0045](0045-storyboard-images-and-underlays-are-owned.md), and amends
[0043](0043-files-travel-through-the-relay-as-blobs.md) (the size of a file, the deletion of one).

## Context

The photos of people, locations and elements, the signed releases, the filming permits and the
budget receipts were still references (ADR 0013): the absolute path of a file of the user's, on one
machine. In a shared project the row reached the other devices and the file did not. ADR 0039, 0043
and 0045 give a way out for a file the app owns, and these five kinds differ from what they cover in
three ways:

- **A document cannot be reduced.** A signed release or a receipt is read as it is, and may weigh
  ten times the 2 MiB a relay accepted for one file.
- **Much of it is rarely wanted.** A crew of fifty does not need the scanned release of each member
  on every phone.
- **It is personal data.** Erasing a person has to remove the files, not only the rows.

## Decision

**Every file added to a project is copied beside it**, under `assets/<assetId>/`, and named by the
digest of its bytes (`<16 first characters of the SHA-256>.<extension>`). The admitted extensions
are those of `ocptDocumentFileExtensions` (`pdf`, `jpg`, `jpeg`, `png`, `webp`, `bmp`, `gif`); a
row whose relative path has another is a missing file, never read, written, sent, opened or deleted.
The user's file is read once and never modified. There is no schema change.

**A photo is reduced** to a JPEG with a thumbnail, as a storyboard image is. **A document or a
receipt is copied as it is**, without a thumbnail, and refused above 20 MiB.

**What travels, and when:**

- every thumbnail goes to every device ahead;
- the large image of a photo of a person, a location or an element is fetched when somebody opens
  it;
- a document or a receipt is sent by the device that holds it, and fetched only when somebody asks
  for it, one at a time on a lane of its own.

**A relay accepts 20 MiB for one blob by default**, and a blob is still not cut into pieces.

**Rows that hold an address are copied by themselves** when a project opens, by a device that may
follow the address and has the file, as ADR 0045 does for the storyboard.

**A file designated by an address another device wrote is followed only inside the folder of its
own asset once the project is or has been shared**: `assets/<assetId>/` beside the project file, as
written and once its links are resolved. A project counts as shared, then or now, when it holds a
`sync_pairings` row or a `sync_relay_cursors` row; stopping a share leaves the cursor. That folder
is where a join and an import unpack the files they carry, so neither loses one. The folder of the
project would be too wide: a project moved into a large folder would have everything in it read,
copied and sent. There, an address this device wrote, or that no stamp says who wrote, is followed
as it stands. A project that holds neither row is followed freely, whoever signed the address: the
same person on a new computer, or after losing the settings, is another device, and still has their
own files copied. What may not be followed is a missing file, and the disk is not asked about it.

**No other replica writes an address under a device's name**, since a changeset states the authors
of its stamps and nothing checks them: an incoming `assets.path` that is an address and claims the
receiving device is applied empty, unless the row already holds that address as that device's own;
a row group that carries a primary key value other than its row's is dropped, as it would leave
the row it writes with no author; and deciding a conflict never writes an address nor a key.

**In a project this device joined, every address is followed only inside its asset's folder**,
whoever it says wrote it, unsigned and signed by this device included, and whether the project is
still shared or not. Such a file was made by somebody else from its first byte, so none of its
stamps is evidence, and a project just joined has nothing of this device's to copy: what is added to
it since is copied as it is added. Which projects were joined is kept in the settings of the device
(`JOINED_PROJECTS`: the path of each, its relay-side id and the ids of its screenplays, any one
enough), never in the project file, and written by the join before the project's file is unpacked; a
join that cannot write it fails and leaves nothing, and one that fails later takes it back. A move
takes the mark along, a project found elsewhere is remembered there when opened, and a project
created, imported or joined where another stood does not inherit its path. A stored list that is
damaged counts every project as joined, and the next write stores that with the entries still read,
so that a join, a move and a creation still succeed. It costs that no project of the device then has
an address followed outside its asset's folder. A storage that fails to read is asked again; when it
still fails nothing is written, since the list may be whole, and a join or a move fails as for a
write that fails. Stopping a share records the screenplay ids once more before the pairing goes, so
that an action of a received schema that changed them since is not left unseen. A project already on
the device when an invite is opened, a project created on it, and one joined before this rule keep
the rule above.

A snapshot, or a package, is somebody else's database, so unpacking one drops every trigger and view
it holds (the app declares neither) before anything writes to it. A join then empties the addresses
outside their asset's folder that no stamp gives to another device. The versions such a file carries
are not rewritten: one naming an asset the project does not hold, which no version of a project's
own does since no row is ever deleted, is previewed and restored without its address. Two things are
not covered: the rest of a received file's schema, the actions of its foreign keys among it, is
taken as it is; and a `.ocpt` file handed over and opened as it stands is not stripped. In a joined
project, neither gets an address outside its asset's folder followed; both remain for a `.ocpt` file
handed over and for an imported package.

An address of this device's may therefore come back emptied, or read as a missing file, in two
cases: after a restored backup, with no row left holding it; and on joining again, on the same
device, a project whose local copy was removed, for a file the snapshot could not carry. The file
itself is not touched, and it can be added again.

**Erasing a person deletes that person's files** (their photo and documents), on every device that
hears of it and on the relay, with a `DELETE` route and a record of the deletions that two relays
exchange. The rows keep their digests, which name the blobs. A digest another row holds is never
deleted.

**Opening a document** hands the system a copy under its label, in a private temporary folder, or
shares it on a phone or a tablet.

## Consequences

What it buys: a shared project, a package, a move and a restored version carry the photos and the
documents; a phone is not filled with documents nobody there opens; a person's files really go when
the person is deleted.

What it costs:

- A project is a `.ocpt` **and a folder** as soon as it holds any file, and every file is on disk
  twice on the device that added it.
- A document is not available offline on a device that did not ask for it while connected.
- **Loading on demand is no protection.** Every member of a shared project can download every
  document.
- A relay holds larger files against the same quota, and a reverse proxy in front of it must accept
  a body of 20 MiB.
- A relay has to be updated. One from a release before this decision (0.6.1 is the last) has no
  blob route and carries no file, photos included. One built from the code between
  [0043](0043-files-travel-through-the-relay-as-blobs.md) and this decision refuses a file over
  2 MiB, which then stays on the device that added it, and cannot delete a blob.
- A build of the app from between [0043](0043-files-travel-through-the-relay-as-blobs.md) and this
  decision reads the new files ending in `.jpg`, photos among them, downloads them as it does any
  owned file, and **keeps those of a deleted person**, having nothing that deletes them. It reads
  the other extensions as missing. Release 0.6.1 cannot open the project at all.
- An erasure does not reach a device that never opens the project, never syncs again or still runs
  such an older build, a project no longer shared, a package already exported, a relay too old to
  delete, the user's original files, or a copy another application made of an opened document. Nor
  does it remove a budget receipt or a continuity photo that names or shows the person, or a file
  another record holds too.
- A relay kept the history of the project's changes and its older snapshots, which could still
  hold an erased person's details and file names. A device now takes them out
  ([0047](0047-a-device-cleans-what-the-relay-keeps.md), whose limits apply).
- A project joined, removed from the device and joined again may show as missing a file this
  device had only pointed at. So may the project created on the device and removed from it, joined
  from an invite.
- In a project that is or was shared, a referenced file is followed only for the device that wrote
  its address: after a new installation or on a new computer, which is a new device, it reads as
  missing and is added again.
- The mark is the device's: it is lost with the settings. The screenplay ids are what tells a
  joined project once it is neither shared nor where it was: a screenplay is never removed, and no
  change received alters an id. A project holding one of them counts as joined too, so opening an
  invite to one's own project into another folder makes the original count as joined: its addresses
  outside their asset's folder are no longer followed on this device.
- Some rows stay addresses: the file is on no device that may follow it, is over 20 MiB, is of a
  type not admitted or cannot be read. They are replaced by hand.

## Alternatives considered

- **Sending everything ahead**, documents and large images included: simple and always offline, but
  every phone would hold every scanned release and scouting view, wanted or not.
- **Sending a file in pieces**: a protocol, a relay storage format and a resume logic of its own, to
  avoid raising one limit. Twenty MiB covers a scanned contract.
- **Copying nothing** and sending the file a path names when sharing: a member could write any path
  in a row and have another device publish the file, and a moved original would be lost.
