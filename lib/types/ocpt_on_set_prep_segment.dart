// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The two segments of the body of a department that prepares the sequence being shot and the next
/// ones (hair, make-up and costume, set and props), a choice of the view that is neither stored nor
/// shared.
enum OcptOnSetPrepSegment {
  /// What the breakdown plans for the sequence being shot and for the ones that follow.
  prepare,

  /// The continuity notes and photos of the department's topics, for the sequence being shot.
  continuity,
}
