// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_reel.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';

/// A device with the reels its lines of the day sit on.
class OcptScriptReportDeviceReels extends Equatable {
  /// The short name of the device.
  final String deviceLabel;

  /// Whether the device is a camera or a sound recorder.
  final OcptRecordingDeviceKind kind;

  /// The reels, in the order the day used them.
  final List<OcptScriptReportReel> reels;

  /// Class constructor
  const OcptScriptReportDeviceReels({
    required this.deviceLabel,
    required this.kind,
    required this.reels,
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptScriptReportDeviceReels($deviceLabel, reels: ${reels.length})";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [deviceLabel, kind, reels];
}
