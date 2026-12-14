// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_device_reels.dart';

/// The summary of a day: only what says something, a count of zero being left out by its reader.
class OcptScriptReportSummary extends Equatable {
  /// When the first take of the day was recorded, in local time, or null with no take.
  final DateTime? firstTake;

  /// When the last take of the day was recorded, in local time, or null with no take.
  final DateTime? lastTake;

  /// How many shots were shot this day.
  final int shotsShot;

  /// How many shots were shot again this day.
  final int shotsRetaken;

  /// How many shots are to be redone.
  final int shotsToRedo;

  /// How many shots have a take that day and are neither validated nor to redo.
  final int shotsStarted;

  /// The codes of the shots the schedule placed on the day that have no take and are not
  /// validated, in running order.
  final List<String> plannedNotShot;

  /// The numbers of the sequences finished this day.
  final List<String> sequencesFinished;

  /// The numbers of the sequences started this day and not finished.
  final List<String> sequencesStarted;

  /// The useful time in milliseconds: zero when no shot has a circled or good take.
  final int usefulMs;

  /// The planned time of the same shots in milliseconds, or null when none has an estimate.
  final int? plannedMs;

  /// How many picture takes the day holds.
  final int takeCount;

  /// How many of them carry the `false start` tag.
  final int falseStartCount;

  /// How many of them carry the `incomplete` tag.
  final int incompleteCount;

  /// How many sound-only takes the day holds, planned or improvised.
  final int soundOnlyCount;

  /// How many shots were added on set and are still to be completed.
  final int addedOnSetCount;

  /// Whether the crew tracks the offload of its cards.
  final bool tracksMediaOffload;

  /// The devices with the reels their lines of the day sit on, cameras then recorders.
  final List<OcptScriptReportDeviceReels> reels;

  /// How many reels of the day, on a card, are not offloaded yet; zero while the crew does not
  /// track its cards.
  final int reelsToOffloadCount;

  /// How many file numbers of the day are not verified.
  final int unverifiedCount;

  /// Tell whether the useful time says something: a time was counted or a time was planned.
  bool get hasUsefulTime => usefulMs > 0 || plannedMs != null;

  /// Class constructor
  const OcptScriptReportSummary({
    required this.firstTake,
    required this.lastTake,
    required this.shotsShot,
    required this.shotsRetaken,
    required this.shotsToRedo,
    required this.shotsStarted,
    required this.plannedNotShot,
    required this.sequencesFinished,
    required this.sequencesStarted,
    required this.usefulMs,
    required this.plannedMs,
    required this.takeCount,
    required this.falseStartCount,
    required this.incompleteCount,
    required this.soundOnlyCount,
    required this.addedOnSetCount,
    required this.tracksMediaOffload,
    required this.reels,
    required this.reelsToOffloadCount,
    required this.unverifiedCount,
  });

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptScriptReportSummary(takes: $takeCount, shot: $shotsShot)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    firstTake,
    lastTake,
    shotsShot,
    shotsRetaken,
    shotsToRedo,
    shotsStarted,
    plannedNotShot,
    sequencesFinished,
    sequencesStarted,
    usefulMs,
    plannedMs,
    takeCount,
    falseStartCount,
    incompleteCount,
    soundOnlyCount,
    addedOnSetCount,
    tracksMediaOffload,
    reels,
    reelsToOffloadCount,
    unverifiedCount,
  ];
}
