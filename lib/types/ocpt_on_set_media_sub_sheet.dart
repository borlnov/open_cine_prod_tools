// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The short sheet the sheet of the devices of a take shows in place of its cards, if any.
enum OcptOnSetMediaSubSheet {
  /// No short sheet: the cards show.
  none,

  /// Add a camera to the take: one the project already knows, or a new one.
  addCamera,

  /// Rename a camera.
  rename,

  /// Open a new reel for a camera.
  newReel,

  /// Ask whether a corrected number carries the lines that follow along.
  shift,
}
