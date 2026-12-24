<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# 0044 - The phone inspector is a sheet drawn in the workspace shell

## Status

Accepted

## Context

On a phone (600 px wide or less) a mode's right dock (inspector, versions, alerts, help) was a
drawer covering the whole row. Selecting an entry in the centre hid the centre it was selected in,
and going through several entries meant closing the dock between each. The panel is built by the
mode, reads the mode's blocs from its `BuildContext`, and may hold text typed and not yet written.

## Decision

On a phone, `OcptWorkspaceShell` shows the right panel as **a sheet it draws itself**, in the tree
of the mode, over the bottom of the docks row: `OcptWorkspacePhoneSheet`. It has a handle, two
heights (half of the row and the whole of it), no scrim, and the panel as it is inside. It is not a
route. The centre takes the height a half sheet leaves, whatever it is, so it stays in view, none
of it under the sheet, and takes taps. A sheet that opens always shows: one opening whole takes the
focus off the centre, and one a selection opens half high leaves the caret where it is. The
same widget holds the centre of the whole compact layout, so that the centre keeps its state when
the window crosses the phone width.

The drag core of the on-set mode's sheets (`OcptSheetCloser`, `OcptSheetDrag`, `OcptSheetScope`,
`OcptSheetDragZone`, `OcptSheetEntrance`) is shared from `lib/ui/widgets/`, and the shell reuses
it.

## Consequences

The modes are unchanged: what they hand the shell is what they handed it before. The panel keeps its
blocs, and its state while the sheet changes height, while the keyboard hides it and while the
screen rotates within a phone width.

The sheet is our own code: its heights, its release rules, its reaction to the keyboard and to the
focus have to be written and tested here. The `Scaffold` above hides the keyboard's inset from its
body, so the page measures it and tells the shell (`OcptWorkspaceKeyboardScope`). A panel's scroll
never resizes the sheet: only the handle and the tab strip do.

## Alternatives considered

- `showModalBottomSheet`: the sheet would leave the tree of the mode, lose its blocs and veil the
  list behind it.
- `DraggableScrollableSheet`: it shares the scroll of the panel with its own height, and a panel has
  several scrolling views, or none.
- A full-screen panel with a better header: the centre would still be hidden.
