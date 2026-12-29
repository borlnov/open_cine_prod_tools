<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# 0045 - Storyboard images and underlays are owned by the project

## Status

Accepted. Amends [0013](0013-binary-assets-referenced-by-path.md): a storyboard image and a floor
plan underlay are no longer references. Completes [0039](0039-owned-photos-next-to-the-project.md)
and [0043](0043-files-travel-through-the-relay-as-blobs.md), which did the same for the continuity
photos.
Completed by [0046](0046-every-file-of-a-project-is-its-own.md), which amends it on two points: an
owned path may end with any admitted extension, not only `.jpg`, and a relay now accepts 20 MiB by
default. An image the app makes still weighs 2 MiB at most, so that an older relay takes it.

## Context

A storyboard image and a floor plan underlay were references (ADR 0013): the absolute path of a
file of the user's, on one machine. In a shared project the row reached the other devices and the
picture did not. The director of photography read empty frames on a phone on set, while the plan and
the boards are what that phone is opened for.

ADR 0039 and 0043 already give a way out: a file the app owns, named by the digest of its bytes,
travels through the relay. It needs no new column, route or protocol.

## Decision

**An imported storyboard image or underlay is copied beside the project.** The app reduces it to a
JPEG with a thumbnail, under `assets/<assetId>/`, as it does an on-set photo. A storyboard image is
2048 px at most on its long side, an underlay 3072 px, so that the small writing of a plan stays
legible. Either weighs 2 MiB at most, what a relay accepts for one file by default, losing quality
and then pixels until it fits. Transparency is laid on white. A file that cannot be read as an image
adds nothing and says so.

**The copy is fixed.** The user's file is read once, never modified, moved or followed. A newer
version is taken by replacing the image.

**Images already referenced are copied by themselves**, when a project opens and after a version
restore, by a device that has the files, in the background and one at a time. The same row is
updated. The write is recorded as the app's own, so that it raises no conflict against a device that
replaced or removed the picture meanwhile. Reducing one source gives the same bytes everywhere, so
two devices copying one file name it alike.

**In a shared project, a device does not copy a file another one named.** What a device copies, it
sends to everyone, and any member can write any path in a row. In a project that is or was shared
(it holds a relay pairing or the delivery cursor of a relay, which stopping a share leaves), the
file a row names is therefore read only when this device wrote the path or no stamp says who did,
and otherwise only inside the folder of its asset, `assets/<assetId>/`, as written and once resolved
([0046](0046-every-file-of-a-project-is-its-own.md), which also restricts a joined project): an
imported package and a joining snapshot put the files they carry there. Files already under
`assets/<assetId>/` are used whoever wrote the row. A project never shared is copied as before. This
holds between devices running the app as it is: a stamp carries the device id its sender wrote,
which nothing proves, so a modified app could still pose as the reading device.

**A relative path of a row is a file only as `assets/<folder>/<name>.jpg`.** A row comes from
another device. Any other relative path is a missing file: it is never read, written, sent, packaged
or deleted.

**Every device downloads these images ahead**, thumbnails first, as soon as it is connected. A set
may have no network where the picture is needed.

## Consequences

What it buys: the boards and the plans are read on every device of a shared project, offline once
they have arrived; a package, a move and a restored version no longer depend on where the original
file sits.

What it costs:

- A project is a `.ocpt` **and a folder** as soon as it holds one such image, so copying the bare
  file loses the images. A package carries them.
- The folder and the relay only grow: replacing an image leaves the old files (ADR 0039, 0043). They
  count against the relay's quota for the project, as photos do.
- Every device spends disk and data on every image, wanted or not.
- The copy is smaller than the original, on screen and in the PDFs, and editing the original changes
  nothing.
- Sharing them needs every device to run a version of the app that knows them, and a relay that
  carries files (ADR 0043).
- Copying the referenced images is a change of the project: it reads as modified since its last
  version.
- In a shared project, only the device that added a referenced image copies it, unless the file is
  in its asset's folder. After a reinstall or on a new computer, which is a new device, some old
  images are replaced by hand.
- Two devices copy their own different files under exactly the same path only for a path no stamp
  covers, or one inside the asset's folder; one of the two copies is then kept for everyone.
- A referenced image whose file no device has stays a reference, and is replaced by hand.

## Alternatives considered

- **Following the original** (copying again when the file changes): the app would watch files it
  does not own, on the one device that has them, and a picture would change under the crew without a
  gesture of anyone.
- **Copying on demand** (a button, or at the moment of sharing): a project shared by someone who did
  not know would arrive without its boards, which is the problem being solved.
- **Downloading on demand only**, as the full image of a continuity photo of another day is: the
  image would be missing at the moment it is opened, on a set with no network.
