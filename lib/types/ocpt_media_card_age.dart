// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// How old the reels of the cards to be offloaded are, compared with the day followed.
enum OcptMediaCardAge {
  /// Every reel to offload that is older than the day followed was opened on the calendar day
  /// before it.
  yesterday,

  /// A reel to offload was opened earlier than the calendar day before the day followed.
  earlier,
}
