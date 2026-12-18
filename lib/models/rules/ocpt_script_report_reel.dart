// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/types/ocpt_script_report_reel_state.dart';

/// A reel of a device that a take of the day sits on.
class OcptScriptReportReel extends Equatable {
  /// The label of the reel (`A003`, or the folder of a recorder).
  final String label;

  /// The label of the physical card the reel sits on, or null when the crew does not track its
  /// cards or the reel carries none.
  final String? cardLabel;

  /// Where the reel stands in the offload, or null with no card to speak of.
  final OcptScriptReportReelState? state;

  /// How many copies of the reel exist once it is offloaded.
  final int copyCount;

  /// Class constructor
  const OcptScriptReportReel({required this.label, this.cardLabel, this.state, this.copyCount = 0});

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptScriptReportReel($label, card: $cardLabel, state: $state)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [label, cardLabel, state, copyCount];
}
