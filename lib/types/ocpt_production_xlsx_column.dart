// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The columns of the tasks workbook, in their order.
enum OcptProductionXlsxColumn {
  /// The milestone the task is under.
  milestone,

  /// The title of the task.
  task,

  /// The day the task starts on.
  start,

  /// The day the task has to be finished by.
  deadline,

  /// Where the task stands.
  status,

  /// The people on the task.
  people,
}
