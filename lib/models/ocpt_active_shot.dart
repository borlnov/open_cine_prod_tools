// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';

/// The shot being shot on one shooting day, as the on-set mode reads it.
///
/// [shotId] is null while nobody designated a shot on the day, or once the designation was
/// cleared. It may also name a shot that no longer exists: the reader resolves it against the shot
/// lists and reads a missing one as "no current shot".
class OcptActiveShot extends Equatable {
  /// The shooting day this is the current shot of.
  final String shootingDayId;

  /// The id of the shot being shot, or null.
  final String? shotId;

  /// When the shot was designated.
  final DateTime setAt;

  /// The id of the device that designated it.
  final String setByDeviceId;

  /// Class constructor
  const OcptActiveShot({
    required this.shootingDayId,
    required this.shotId,
    required this.setAt,
    required this.setByDeviceId,
  });

  /// Build an [OcptActiveShot] from its stored [row].
  factory OcptActiveShot.fromRow(OcptActiveShotRow row) => OcptActiveShot(
    shootingDayId: row.id,
    shotId: row.shotId,
    setAt: row.setAt,
    setByDeviceId: row.setByDeviceId,
  );

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptActiveShot(shootingDayId: $shootingDayId, shotId: $shotId)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [shootingDayId, shotId, setAt, setByDeviceId];
}
