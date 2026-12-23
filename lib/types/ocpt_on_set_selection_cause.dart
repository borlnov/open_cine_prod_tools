// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Why the on-set mode's shared selection moved, for the view blocs to react to.
enum OcptOnSetSelectionCause {
  /// The selection has not moved yet.
  none,

  /// The mode was loaded, which chose the day.
  load,

  /// A day was picked.
  day,

  /// A shot other than the current one is looked at.
  consulted,

  /// The mode went back to the current shot.
  live,

  /// What was selected disappeared from the data read.
  dropped,
}
