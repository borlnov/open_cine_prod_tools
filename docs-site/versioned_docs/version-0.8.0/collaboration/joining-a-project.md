# Joining a project

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

Joining is how a shared project reaches a device that does not have it yet — a new tablet on set,
a producer's laptop, anyone the invite from [Sharing a project](sharing-a-project.md) was sent to.

## Opening the joining screen

From the home screen's toolbar, choose **Join a shared project…** (on a phone, it is in the
toolbar's **⋮** menu). Unlike opening a project, joining does not need one already on your device
— that is the point of it — so it is reachable at all times from the home screen, not from inside
a project you would need to have first.

The screen that opens is titled "Join a shared project", with a "No local copy yet" badge and two
tabs: **Scan (tablet)** and **Enter manually**.

![The Join a shared project screen](/img/screenshots/collab-join.png)

## Scanning or pasting the invite

You need the invite someone shared with you, in whichever form it reached you:

- **On a tablet or phone**, the screen opens on the **Scan (tablet)** tab, which offers a camera
  scan: point the camera at the QR code shown on the sharing screen of the device that invited
  you. The first time, the device asks to use the camera. If you refuse, the tab says the
  application is not allowed to use it and offers **Allow the camera**, which asks again, or opens
  the application's settings once the device no longer asks. You can also allow it there yourself,
  or paste the link on **Enter manually** instead.
- **On desktop**, the screen opens on **Enter manually**: paste the **Invite link** you were sent
  into that field, then choose **Join**. A computer has no camera scan here — its Scan tab only
  says "Camera unavailable".

Either way resolves to the same invite; there is nothing else to configure. A banner on the
screen reminds you what joining does: it creates a full local copy of the project by downloading
the relay's snapshot, then keeps syncing, and a new card appears on the home screen once it is
done. If the code or link is not a valid invite, a message at the bottom of the screen says the
project could not be joined and asks you to check the invite link.

## What joining actually does

Confirming the invite:

1. Asks where the project lands: on a computer, a folder picker lets you choose — it suggests the
   folder you last saved a project in, and its confirm button reads **Join here** — and the
   project creates its own folder inside whichever one you pick; on a tablet or phone, where
   there is no such dialog, it is placed alongside your other projects automatically. Cancelling
   the picker cancels the join.
2. Shows a progress panel — "Connecting to the relay…", "Downloading the project…", "Opening…" —
   while it downloads the project's current content from the relay named in the invite, into a
   fresh project file there, and records the project's pairing, so your device is now syncing
   against the same relay as everyone else who joined it. A **Cancel** button stops it.
3. Ends on "Project retrieved", with an **Open** button that takes you into the project.

From here your device behaves like any other one holding the project: it has a full copy, works
offline, and syncs its edits the moment it can reach the relay again — see
[How collaboration works](how-collaboration-works.md) for what that means day to day.

## A project already on your device

If the project is already on your device, joining does not make a second copy: the progress panel
becomes "This project is already on this device", with two choices.

- **Open** opens the copy you already have, and links it to the invite you just used, so it keeps
  syncing from there.
- **Replace with a fresh copy** deletes the copy on your device and downloads the project again.
  A confirmation first says what this costs: whatever that copy holds that the relay never
  received is lost. Choose it only when the copy is broken, or when you are sure everything in it
  has already been synced. On a computer, only the project file is deleted: other files you keep
  in its folder stay where they are.

**Close** leaves everything as it was. A different project that merely has the same name is not in
the way: the new one is placed in a folder numbered beside it (`Name (2)`).

## If the connection drops, or the phone locks

A download that cannot reach the relay is tried again by itself, up to three more times (after 2,
5 and 10 seconds), and at once when the app comes back to the foreground after your phone was
locked or the app was in the background. The panel stays on "Downloading the project…" and says
"Trying again…" underneath. A connection that gets no answer is given up on after ten seconds
rather than left hanging. **Cancel** stops the retries.

## If the join fails

When it does fail, the panel stays on screen instead of vanishing: it says what went wrong and
what to do, and offers **Close** or **Try again** (which joins the same invite again).

- **Couldn't reach the project** — the device sharing the project did not answer, even after
  trying again. Check that it is switched on and on the same network as you, and that its
  firewall lets the application through (on the sharing computer, allow Open Cine Prod Tools on
  private networks). If the relay has moved, ask for a fresh invite (see
  [The on-set server](on-set-server.md)).
- **Invitation refused** — the link has expired or been revoked. Ask for a new one.
- **Nothing to retrieve yet** — the project has not been published to the relay. Ask the person
  sharing it to open it once on their device, then try again.
- **The project could not be read** — the copy received is damaged or incomplete. Try again; if
  it keeps failing, ask the person sharing to publish it again.
- **The project could not be opened** — it was downloaded but cannot be opened on this device.
  Try again, and check that the application is up to date.
- **Secure storage unavailable** — see below.

A pasted or scanned text that is not an invite at all is told with a short message at the bottom
of the screen instead.

## Linux without a keyring

The project's access key is kept in the system's secure storage. On Linux that is a Secret
Service such as gnome-keyring, which a minimal desktop, a WSL distribution or a session started
without one does not run. The app starts and works without it, but sharing, joining and syncing
cannot: the Share and Join screens show "Secure storage is unavailable" in place of their forms.
Start a keyring (installing `gnome-keyring` and logging in again is the usual way; the `.deb`
package recommends it), then reopen the screen.
