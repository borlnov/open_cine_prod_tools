// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Where a task of the production stands, from waiting to be taken up to finished.
///
/// Stored by name in `tasks.status`, so a value is never renamed.
enum OcptTaskStatus {
  /// Nobody has started it.
  toDo,

  /// Somebody is working on it.
  inProgress,

  /// It is finished.
  done,
}
