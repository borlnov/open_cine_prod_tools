// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_status.dart';

/// Store an [OcptSyncConflictStatus] in a text column, by its name.
class OcptSyncConflictStatusConverter extends TypeConverter<OcptSyncConflictStatus, String> {
  /// Class constructor
  const OcptSyncConflictStatusConverter();

  /// Read the [OcptSyncConflictStatus] named [fromDb].
  @override
  OcptSyncConflictStatus fromSql(String fromDb) => OcptSyncConflictStatus.values.byName(fromDb);

  /// Write [value] as its name.
  @override
  String toSql(OcptSyncConflictStatus value) => value.name;
}
