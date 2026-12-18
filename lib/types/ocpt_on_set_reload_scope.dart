// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The parts of the on-set mode's shared data a view can ask the mode to read again.
enum OcptOnSetReloadScope {
  /// The schedule and the shot lists of every episode: what a day holds and the status of each
  /// shot.
  plan,

  /// What the mode keeps of the shoot itself: the shot being shot on each day.
  onSet,
}
