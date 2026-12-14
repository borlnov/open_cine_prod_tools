// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The sheet the panel of the cards shows, if it is not the list of them.
enum OcptOnSetCardsSubSheet {
  /// No sheet: the list of the cards of the open segment.
  none,

  /// The record of one card: its latest reel, what its state asks for, its history.
  record,

  /// Declare a card: the field holding its name.
  add,

  /// Rename a card: the field holding its name.
  rename,

  /// Ask which device of a kind a card is put in, when the project has several.
  pickDevice,

  /// Change the card of a device: which card it holds now, and the reel it shoots on.
  change,
}
