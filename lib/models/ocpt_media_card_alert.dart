// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_alert_level.dart';

/// The alert the script supervisor and the director get when cards are not offloaded.
class OcptMediaCardAlert extends Equatable {
  /// How serious the alert is.
  final OcptMediaCardAlertLevel level;

  /// The reels that are not offloaded and raise the alert, oldest first.
  final List<OcptMediaLoad> reels;

  /// Get how many reels raise the alert.
  int get count => reels.length;

  /// Get how many distinct cards the reels that raise the alert sit on: a card whose reels are
  /// several counts once.
  int get cardCount => {for (final reel in reels) reel.cardId ?? reel.id}.length;

  /// Class constructor
  const OcptMediaCardAlert({required this.level, required this.reels});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptMediaCardAlert(level: $level, count: $count)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [level, reels];
}
