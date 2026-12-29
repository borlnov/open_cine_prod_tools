// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// A tab of the production mode's right dock. The names are what the preferences store.
enum OcptProductionRightDockTab {
  /// The sheet of the selected task or milestone.
  inspector,

  /// The consistency alerts of the project.
  alerts,

  /// The project versions.
  versions,

  /// The help of the mode.
  help,

  /// The conflicts left by the synchronisation.
  conflicts,
}
