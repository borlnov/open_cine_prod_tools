// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// How serious the alert about the offload of the cards is, for the script supervisor and the
/// director.
enum OcptMediaCardAlertLevel {
  /// A reel of an earlier shooting day was never offloaded: the red alert.
  earlierDay,

  /// The last shot of the day is validated and a reel of the day is not offloaded yet: the amber
  /// alert, to be settled before the crew leaves.
  endOfDay,
}
