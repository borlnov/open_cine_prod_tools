// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The short sheet the sheet of a sound-only take shows in place of its body while the take is
/// being attached to something, if any.
enum OcptOnSetAttachStep {
  /// No short sheet: the body shows.
  none,

  /// The four things a sound can be attached to.
  menu,

  /// The sequences of the episode, to tick.
  scenes,

  /// The shots of the episode, grouped by sequence.
  shot,

  /// The takes of the shot picked, as chips.
  shotTakes,

  /// The locations of the project.
  location,

  /// The sets of the project, grouped by location.
  set,
}
