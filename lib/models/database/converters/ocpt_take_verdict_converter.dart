// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// Convert a [OcptTakeVerdict] to and from the text stored in the `takes.result` column.
class OcptTakeVerdictConverter extends TypeConverter<OcptTakeVerdict, String> {
  /// Class constructor
  const OcptTakeVerdictConverter();

  /// {@macro drift.TypeConverter.fromSql}
  @override
  OcptTakeVerdict fromSql(String fromDb) => OcptTakeVerdict.values.byName(fromDb);

  /// {@macro drift.TypeConverter.toSql}
  @override
  String toSql(OcptTakeVerdict value) => value.name;
}
