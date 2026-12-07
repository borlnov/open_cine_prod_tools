// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// One take of a shot, as the on-set mode reads it.
class OcptTake extends Equatable {
  /// The deterministic id of the take.
  final String id;

  /// The id of the shot the take is a take of.
  final String shotId;

  /// The number announced for the take.
  final int takeNumber;

  /// The id of the shooting day the take was made on.
  final String shootingDayId;

  /// What the script supervisor decided about the take.
  final OcptTakeVerdict verdict;

  /// Whether the take is circled: kept for the edit.
  final bool isCircled;

  /// Whether the take was shot without sound.
  final bool isMos;

  /// How long the take ran in milliseconds, or null while it was not timed.
  final int? durationMs;

  /// When the take was created.
  final DateTime recordedAt;

  /// Class constructor
  const OcptTake({
    required this.id,
    required this.shotId,
    required this.takeNumber,
    required this.shootingDayId,
    required this.verdict,
    required this.isCircled,
    required this.isMos,
    required this.durationMs,
    required this.recordedAt,
  });

  /// Build an [OcptTake] from its stored [row], which must name a shot.
  factory OcptTake.fromRow(OcptTakeRow row) => OcptTake(
    id: row.id,
    shotId: row.shotId!,
    takeNumber: row.takeNumber,
    shootingDayId: row.shootingDayId,
    verdict: row.result,
    isCircled: row.isCircled,
    isMos: row.isMos,
    durationMs: row.durationMs,
    recordedAt: row.recordedAt,
  );

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptTake(shotId: $shotId, takeNumber: $takeNumber, verdict: $verdict)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [
    id,
    shotId,
    takeNumber,
    shootingDayId,
    verdict,
    isCircled,
    isMos,
    durationMs,
    recordedAt,
  ];
}
