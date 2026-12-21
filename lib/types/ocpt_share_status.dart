// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// What came of showing the OS share sheet, as `OcptShareService.shareFiles` tells it.
enum OcptShareStatus {
  /// The files were handed to an application, or the platform cannot say what the user did
  /// (`ShareResultStatus.unavailable`, which is every desktop and the older Android versions): the
  /// share is taken as done rather than called a failure the user would be told about wrongly.
  shared,

  /// The user closed the share sheet without choosing anything, which is a cancellation.
  dismissed,

  /// The share sheet could not be shown, or the share raised: logged by the service.
  failed,
}
