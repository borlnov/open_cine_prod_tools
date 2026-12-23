// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The part of the crew the on-set mode is shown for, a per-device preference persisted through
/// `OcptPropertiesManager.onSetRole`.
///
/// A role is a view, never a permission: whoever holds the device can designate the current shot,
/// give a verdict and validate a shot, whichever role the screen is set to. Only the body of the
/// mode and its central gesture change; the four accesses of the bottom bar stay.
enum OcptOnSetRole {
  /// The script supervisor, who keeps the take log: the default role.
  scriptSupervisor,

  /// The director of photography, who judges the picture of each camera.
  cinematographer,

  /// The director and the first assistant director, who keep the takes and move on.
  director,

  /// The sound mixer, who judges the sound of each recorder.
  sound,

  /// The production manager and the unit manager, who follow what is coming up the day.
  production,

  /// The hair, make-up and costume department, who prepare the characters of the next sequences.
  hairMakeUpCostume,

  /// The set decoration, props and effects department, who prepare the next sequences' dressing.
  setAndProps,
}
