// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';

/// Store an [OcptSyncConflictKind] in a text column, by its name.
class OcptSyncConflictKindConverter extends TypeConverter<OcptSyncConflictKind, String> {
  /// Class constructor
  const OcptSyncConflictKindConverter();

  /// Read the [OcptSyncConflictKind] named [fromDb].
  @override
  OcptSyncConflictKind fromSql(String fromDb) => OcptSyncConflictKind.values.byName(fromDb);

  /// Write [value] as its name.
  @override
  String toSql(OcptSyncConflictKind value) => value.name;
}
