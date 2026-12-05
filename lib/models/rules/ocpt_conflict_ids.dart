// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:uuid/uuid.dart';

/// The namespace of every conflict id derived from a stamp.
const _ocptFieldConflictNamespace = 'c4d0a7e1-5b36-4f08-9a2d-7e13b8f65c40';

/// Get the id of the conflict raised on the column [columnName] of the row [rowId] of [tableName]
/// by the stamp `(loserDeviceId, loserVersion)` losing: derived from what was detected, so two
/// replicas that detect it write one row.
String ocptFieldConflictId({
  required String tableName,
  required String rowId,
  required String columnName,
  required String loserDeviceId,
  required int loserVersion,
  String discriminator = '',
}) => const Uuid().v5(
  _ocptFieldConflictNamespace,
  discriminator.isEmpty
      ? 'field/$tableName/$rowId/$columnName/$loserDeviceId/$loserVersion'
      : 'field/$tableName/$rowId/$columnName/$loserDeviceId/$loserVersion/$discriminator',
);

/// Get the id of the conflict raised when the row [rowId] of [tableName] was deleted by the stamp
/// `(deleteDeviceId, deleteVersion)` while the device [editDeviceId] edited it: one conflict for
/// each device that edited, so an edit of another device that comes to light later is a conflict
/// of its own.
///
/// [round] is 0 for the first card of that pair. Work that comes to light after the card was
/// decided is told on the next round's: a decision is about what it was shown.
String ocptDeleteConflictId({
  required String tableName,
  required String rowId,
  required String deleteDeviceId,
  required int deleteVersion,
  required String editDeviceId,
  int round = 0,
}) => const Uuid().v5(
  _ocptFieldConflictNamespace,
  round == 0
      ? 'delete/$tableName/$rowId/$deleteDeviceId/$deleteVersion/$editDeviceId'
      : 'delete/$tableName/$rowId/$deleteDeviceId/$deleteVersion/$editDeviceId/$round',
);
