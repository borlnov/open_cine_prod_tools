<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# 0039 - Owned photos next to the project

## Status

Accepted. Amends [0013](0013-binary-assets-referenced-by-path.md): the app now writes files of its
own beside the project, and still never touches a file it only references.
How the files reach the other devices is [0043](0043-files-travel-through-the-relay-as-blobs.md).
Completed by [0045](0045-storyboard-images-and-underlays-are-owned.md): storyboard images and floor
plan underlays are owned files too.
Completed by [0046](0046-every-file-of-a-project-is-its-own.md): every file of a project is owned,
a document keeps its own extension, and the files of an erased person are deleted, against
"never deleted" below.

## Context

ADR 0013 made every binary asset a **reference**: an `assets` row holding the absolute path of a
file the user owns on their machine, no byte of it in the `.ocpt`, and the app "never copies, moves
or writes the referenced files". That fits a headshot, a scouting photo or a signed release the
user already has. It does not fit a continuity photo taken or imported **on set**, for three
reasons:

- **There is no file to refer to.** The photo exists because the script supervisor pressed a
  button: nothing else holds it, so a path to the gallery of a phone would be a path to a file the
  user never chose and may delete without knowing the project needs it.
- **It must be small.** A phone photo weighs several megabytes; what the crew needs is a detail
  legible at four times the zoom, not a beautiful image. The app has to reduce it (2048 px on the
  long side, JPEG at quality 60, and a 320 px thumbnail), which a reference to an untouched
  original cannot do.
- **It must travel.** A photo that lives only at an absolute path of one device can be shared
  with no other (ADR 0009), and a project sent as a package (ADR 0021) would arrive without the
  photos taken for it.

The `.ocpt` still must not hold the bytes, for the reasons ADR 0013 gives: the sync design is sized
for small column edits, and a version payload captures every row in full.

## Decision

A photo taken or imported on set is **an asset the app owns**: an `assets` row of kind
`OcptAssetKind.onSetPhoto` and two files the app writes itself, beside the `.ocpt`.

- **The path is relative to the project file.** `assets.path` holds `assets/<assetId>/<short
  digest>.jpg` and its thumbnail is the sibling `….thumb.jpg`. The layout is the one a package
  import and a joining already write beside the project. One rule, `ocptAssetLocalPathOf`
  (`lib/models/rules/ocpt_asset_local_path.dart`), resolves a path: an absolute one is a reference
  and is returned as it is, a relative one is an owned file and is resolved against the folder of
  the project file. Nothing else tells the two apart, so the existing assets (people, locations,
  elements, receipts, whose paths are absolute) keep working untouched.
- **Written once, never modified, never deleted.** The name of a file holds the digest of its
  bytes. Removing a photo tombstones its row (ADR 0010) and leaves its files; deleting a shot or a
  take buries the rows of its photos the same way. A file missing from the disk stays a normal
  state, drawn as a grey tile, never an error. What the app still never does is write, move or
  delete a file it only **references**.
- **The row carries what names the files**: the SHA-256 of the image (`contentDigest`) and of the
  thumbnail (`thumbnailDigest`) and the size (`byteLength`), written once with the row, so that a
  device which receives the row can later fetch the bytes it names. The subject (`sceneId`,
  `shotId` or `takeId`, exactly one), the `roleId` and the `topic` ride on the same row. The
  digests and the subject are `ignored` by the conflict policy, the topic and the character are
  merged as short fields.
- **`OcptAssetsService` stays the only place that creates or tombstones an asset reference**; the
  photos service writes the files, then asks it for the row.
- **It travels with the project.** The portable package carries the owned files at their relative
  path (an `owned` flag on the manifest entry tells the import not to rewire the row onto an
  absolute path), and moving a project copies the asset folders its rows name before swapping,
  then removes the old ones once the move has succeeded.
- **It travels between devices by digest.** A shared project sends the thumbnail, then the
  image, as blobs named by their SHA-256 (`docs/architecture/sync.md`), and a receiving device
  writes a download only when it hashes to the digest the row names. A snapshot therefore leaves
  out the files of an owned asset that carries a `contentDigest`, while the portable package still
  carries them. Where a transfer stands is a local table, `asset_blob_transfers`, never a payload.
- **It never reaches the version payload as a file.** A version holds the rows (including the new
  columns), not the files, exactly as for every other asset: a restore can bring back a row whose
  files are on the disk or are not, and both are handled.

## Consequences

What it buys: a photo is the app's own, so it can be reduced, named by its content and one day sent
to another device by its digest; a project package and a move no longer lose it; the `.ocpt`
stays the size of its text.

What it costs: a project is now a `.ocpt` **and a folder** for the day it holds a photo, so copying
the bare file to a USB key loses the photos again, which is what the package is for; the folder
only grows, because nothing ever deletes a photo file; and the app writes to the disk beside the
project, which it must be allowed to (a project opened from a read-only location cannot take a
photo, and the write fails like any other).

The constraint ADR 0013 left stands for the kinds that are still references: the app must never
assume a referenced file is still there, and a feature that writes files beside the project must not
reuse an absolute path for them.
