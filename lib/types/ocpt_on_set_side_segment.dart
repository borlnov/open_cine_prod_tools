// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The three segments of the right column of the wide on-set layout, a choice of the view that is
/// neither stored nor shared.
enum OcptOnSetSideSegment {
  /// The text of the episode, open on the passage of the shot shown.
  text,

  /// The continuity notes and photos of the sequence of the shot shown.
  continuity,

  /// The log of the takes of the shot shown.
  takes,
}
