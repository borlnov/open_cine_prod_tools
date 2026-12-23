// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_kind.dart';

/// Convert a [OcptTakeKind] to and from the text stored in the `takes.kind` column.
class OcptTakeKindConverter extends TypeConverter<OcptTakeKind, String> {
  /// Class constructor
  const OcptTakeKindConverter();

  /// {@macro drift.TypeConverter.fromSql}
  @override
  OcptTakeKind fromSql(String fromDb) => OcptTakeKind.values.byName(fromDb);

  /// {@macro drift.TypeConverter.toSql}
  @override
  String toSql(OcptTakeKind value) => value.name;
}
