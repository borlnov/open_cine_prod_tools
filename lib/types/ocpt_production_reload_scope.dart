// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The parts of the production mode's shared data that can be read again.
enum OcptProductionReloadScope {
  /// The milestones, the tasks and who takes them on.
  plan,

  /// The people of the Resources.
  people,

  /// The shooting days of the Schedule.
  shootingDays,
}
