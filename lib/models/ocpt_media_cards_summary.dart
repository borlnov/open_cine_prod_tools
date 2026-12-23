// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_age.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_cards_summary_level.dart';

/// What the cards of one trade (the cameras' or the recorders') ask of the crew, in one reading.
class OcptMediaCardsSummary extends Equatable {
  /// A trade with no card declared.
  static const none = OcptMediaCardsSummary(level: OcptMediaCardsSummaryLevel.none, count: 0);

  /// What the cards ask of the crew.
  final OcptMediaCardsSummaryLevel level;

  /// How many cards the level counts: those to offload, or those on a single copy; zero for the
  /// two quiet levels.
  final int count;

  /// How old the oldest reel to offload is, or null when none is older than the day followed.
  final OcptMediaCardAge? age;

  /// Class constructor
  const OcptMediaCardsSummary({required this.level, required this.count, this.age});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptMediaCardsSummary(level: $level, count: $count, age: $age)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [level, count, age];
}
