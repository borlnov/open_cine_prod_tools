// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:open_cine_prod_tools/models/rules/ocpt_deterministic_link_id.dart';

/// Get the number the next take of a shot gets: the highest number among its **live** takes, plus
/// one, or 1 when it has none.
///
/// A take that was deleted counts for nothing, so deleting the last take gives its number back,
/// whereas deleting one in the middle gives back nothing: the highest number still stands.
///
/// [skipTo], when given, is the number the person asked the next take to start at: it is honoured
/// only upward, that is when it is strictly above the computed number, and ignored otherwise.
int ocptNextTakeNumber({required Iterable<int> liveNumbers, int? skipTo}) {
  final computed = liveNumbers.fold<int>(0, math.max) + 1;

  return skipTo != null && skipTo > computed ? skipTo : computed;
}

/// Get the deterministic id of the take [takeNumber] of the shot [shotId]: the same on every
/// replica, so two devices creating the same take write the same row.
String ocptTakeId({required String shotId, required int takeNumber}) =>
    ocptDeterministicLinkId(tableName: 'takes', parentIds: [shotId, '$takeNumber']);
