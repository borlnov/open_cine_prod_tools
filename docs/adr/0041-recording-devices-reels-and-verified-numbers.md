<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# 0041 - Recording devices, reels and verified numbers

## Status

Accepted. Builds on [0040](0040-the-live-state-of-the-shoot.md).

## Context

A take is not one file. On a set with two cameras and a sound recorder, take 4 of shot 2-3 is clip
`C012` of reel `A003` on camera A, clip `C009` of reel `B002` on camera B, and file 14 of folder
`261209` on the recorder. Those numbers are what the editor looks for, weeks later, and the only
place they are ever written beside the slate is the script supervisor's report. Today they are
copied by hand, from shouts across the set, and a slip on one take shifts every take after it.

Each device also has its own opinion of a take (focus buzzed on camera B, a plane over the sound)
that has nothing to do with whether the acting was good. And the media itself has a life: a card
is filled, taken out, offloaded, copied and formatted to be used again, and leaving a location
with a card that was never offloaded loses a day of shooting.

Not every crew uses the app in the camera and sound departments. Whatever the app does with the
cards must therefore not get in the way of a crew where only the script supervisor uses it.

## Decision

**One row per take and per device.** `recording_devices` declares a camera or a recorder, and
`take_media` holds what one device recorded of one take: its reel, its file number, the lens, its
opinion and whether the number is verified. A recorder carries its microphones
(`recording_inputs`), so that a note about sound can name the boom or a lavalier. Every id is
deterministic (the device on its kind and its rank, the reel on its device and label, the line on
its take and device), so two phones declaring the first camera or opening reel `A003` while apart
write the same row. A device's name is a column, renamed for the whole project at once.

**The opinion of a device is its own.** It sits on the device's line and never changes the script
supervisor's verdict on the take (ADR 0040).

**The numbers are pre-filled the way the devices count, then verified.** A new take proposes for
each device the number its device will write: the next clip of the same reel for a camera that
counts on, the same scheme for a recorder, or the slate (`2-3-T04`) for one that names its files
after it. A proposed number is **unverified** until someone checks it with the crew. **Verifying
a line verifies the earlier unverified lines of the same device and reel**, in one transaction and
undone in one gesture, because a number that matches the device vouches for the ones before it;
opening the lock of a verified line touches that line only. When a number is corrected and later
takes sit on the same reel, the app asks once whether to shift them by the same gap, which puts
them back to unverified.

**A physical card and a reel are two rows.** The reel (`media_loads`) is the number written in the
file names and is never reused. The card (`media_cards`) is the object in hand ("Card 2"), which
holds one reel after another as it is formatted and reused. A card stores no state: whether it is
in a device, to offload, on a single copy or reusable is read from its latest reel's offload
columns.

**Card tracking is a synchronised option, off by default.** `on_set_settings` holds it for the
whole crew, since the script supervisor's device must know that the camera department tracks its
cards. Off, nothing about cards shows anywhere, and reels and numbers work as before. On, the
director of photography and the sound manage the cards, and the script supervisor and the director
get an alert only: a reel from an earlier day still not offloaded, or once the last shot of the
day is validated, a reel of the day still not offloaded. Only reels that carry a card count, so
turning the option on during a shoot raises nothing from before.

**The app never says a card may be formatted.** It records that a reel was offloaded and how many
copies were made, and calls a card with two copies or more *reusable*; it checks no file and no
checksum, and it does not say the data is safe.

## Consequences

What it buys: the report carries the numbers of every device for every take, checked on set rather
than reconstructed from memory; one corrected number does not silently shift the rest; a crew
where only the script supervisor uses the app gets the numbers without ever seeing a card; and a
crew that tracks its cards is warned before leaving a location with one not offloaded.

What it costs: six synchronised tables, all in the version payload, its digest, its restore and its
preview, and in the conflict registries; a device with lines cannot be deleted, nor a card that has
ever held a reel; and verification is a gesture the crew has to make, since the app cannot read a
camera's file names.

What is left out: the lens is the only camera setting kept (iris, filter, ISO and frame rate, the
end slate, the out timecode, checksums and the camera and sound reports as documents of their own
are left to a later change).

## Amendment: the camera body is on the line

A camera of the set stays a position ("Camera A"): it is what the slate and the report name, what
its reels and numbers follow, and it outlives the hardware standing in it. Which body stands there
is nonetheless worth knowing, when a rented one has to go back or a fault turns up in the rushes.
`take_media.elementId` names it, an element of the Resources, next to the lens and carried from take
to take the same way. A body changed in the middle of a day, or of a reel, therefore leaves the
earlier takes as they were.

A column of `recording_devices` would have kept only the body of today and lost who shot what; a
column of the reel would be wrong when the body changes within one.

## Alternatives considered

- **The numbers as columns of the take** — rejected: the number of devices varies from day to
  day, and each needs its own opinion and its own verification.
- **One row per card, holding its state** — rejected: a card is reused, and the numbers written in
  the files belong to the reel it held at the time.
- **Card tracking always on** — rejected: it means nothing unless the camera and sound departments
  use the app, and would raise alerts nobody can clear.
