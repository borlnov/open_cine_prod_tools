// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// What one device recorded of one take, as one cell of the table of takes.
class OcptScriptReportDeviceCell extends Equatable {
  /// The reel the file is on, or an empty text when the line sits on none.
  final String reel;

  /// The number of the file.
  final String number;

  /// Whether the number was verified: an unverified one is printed in italics and followed by a
  /// question mark.
  final bool isVerified;

  /// The lens mounted, or an empty text (a recorder has none).
  final String lens;

  /// The opinion of the device on its own file.
  final OcptTakeVerdict opinion;

  /// Whether the cell says the take was shot without sound rather than naming a file.
  final bool isNoSound;

  /// Class constructor
  const OcptScriptReportDeviceCell({
    required this.reel,
    required this.number,
    required this.isVerified,
    required this.lens,
    required this.opinion,
    this.isNoSound = false,
  });

  /// Build the cell of a recorder on a take shot without sound.
  const OcptScriptReportDeviceCell.noSound()
    : reel = "",
      number = "",
      isVerified = true,
      lens = "",
      opinion = OcptTakeVerdict.undecided,
      isNoSound = true;

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptScriptReportDeviceCell($reel $number, noSound: $isNoSound)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [reel, number, isVerified, lens, opinion, isNoSound];
}
