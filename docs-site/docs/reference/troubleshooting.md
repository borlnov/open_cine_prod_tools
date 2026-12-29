# Troubleshooting

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

## Windows refuses to launch the application (SmartScreen)

Because the application is unsigned, SmartScreen shows "Windows protected your PC" on first
launch. Click **More info**, then **Run anyway**. The warning does not appear again afterwards.

## macOS refuses to launch the application (Gatekeeper)

Right-click the application in `Applications`, choose **Open**, then **Open** again. See the
[Installation page](../getting-started/installation.md) for the command-line alternative.
Reminder: the macOS build has never been tested.

## "This file was created by a newer version"

A project saved by a **newer** version of the application cannot be opened by an older one: the
file is **refused, not damaged**, and left untouched. Update the application to the latest
version, then reopen the file.

## "This file must be migrated"

Conversely, a project in an **older format** asks to be migrated before it opens. The application
has you confirm and states where it keeps a **backup copy** (a `.backup-v<n>.ocpt` file placed
beside the original) before migrating. No backup, no migration.

## A photo or a document does not appear

The project keeps its own copy of every file, in the `assets` folder beside the `.ocpt`.

- A document shows **Download**: it is not on this device yet. Press it while connected to the
  relay. The message under it says why when the download brings nothing.
- **Not on the relay yet**: the device that added it has not sent it. Open the project there while
  connected.
- **This relay does not carry files.** The relay is from an older version and carries no file, no
  photo either. Update it: see [If you run your own relay
  server](../collaboration/sharing-a-project.md#if-you-run-your-own-relay-server).
- **The relay does not accept a file this large**: the relay is older or has a lower limit. See [If
  you run your own relay
  server](../collaboration/sharing-a-project.md#if-you-run-your-own-relay-server).
- **File not found**: the project was copied without its `assets` folder, or an old file was never
  copied into the project. Add it again from the record.

For [storyboard images and floor plan
underlays](../modes/shot-list.md#the-images-of-the-project), one marked as not on this device has not
arrived yet, or was copied without its `assets` folder. An old image of a shared project may also
never have been copied: replace it.

## Spell check underlines nothing

Two settings must both be on: the **screenplay language** (project settings — not **None**) and
**Show spell check** (the **⋮** menu). See [Spell check and the
dictionary](../concepts/spell-check-and-dictionary.md).

## Sending a project reports missing files

Before writing an `.ocptz` package, the application checks the project's files and warns you if
some are missing from this device, documents never downloaded among them. You can go ahead anyway:
the package then carries their names, without the absent files.
