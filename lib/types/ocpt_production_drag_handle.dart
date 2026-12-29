// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The part of a bar of the production's timeline a gesture holds.
enum OcptProductionDragHandle {
  /// The whole bar: both dates move.
  move,

  /// The left edge: the start moves.
  start,

  /// The right edge: the deadline moves.
  deadline,
}
