// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Which side drawer, if any, `OcptWorkspaceShell` shows at a compact width.
///
/// A single value rather than two independent booleans is what makes the two drawers mutually
/// exclusive *by construction* — there is no state this enum can hold in which both sides are
/// open at once.
enum OcptWorkspaceDrawerSide {
  /// Neither drawer is open — the starting state every time a mode mounts at a compact width, but
  /// for a mode that opens on its list on a phone.
  none,

  /// The left drawer is open.
  left,

  /// The right drawer is open.
  right,
}
