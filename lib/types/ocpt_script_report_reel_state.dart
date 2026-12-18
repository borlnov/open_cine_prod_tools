// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// Where a reel stands in the offload, as the script supervisor's report words it for a reel that
/// sits on a physical card.
enum OcptScriptReportReelState {
  /// The reel is the one its device is shooting.
  inDevice,

  /// The reel is out of its device and was not offloaded yet.
  toOffload,

  /// The reel was offloaded, once or more.
  offloaded,
}
