// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/models/ocpt_recording_device.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_status.dart';

/// Where a physical card stands, with the reel and the device that say so.
class OcptMediaCardState extends Equatable {
  /// The card.
  final OcptMediaCard card;

  /// Where the card stands.
  final OcptMediaCardStatus status;

  /// The latest reel of the card, or null when the card was never used.
  final OcptMediaLoad? reel;

  /// The device of [reel], or null when the card was never used or the device is gone.
  final OcptRecordingDevice? device;

  /// Class constructor
  const OcptMediaCardState({
    required this.card,
    required this.status,
    required this.reel,
    required this.device,
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptMediaCardState(card: ${card.label}, status: $status)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [card, status, reel, device];
}
