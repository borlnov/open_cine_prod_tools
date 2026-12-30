// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_stored_day.dart';

/// Convert a calendar day, held as its local midnight, to and from the text of a day column.
///
/// The column stays `TEXT`, as a `dateTime()` one is, so no table changes: what changes is that the
/// day read is the one the text names rather than the instant it was written at (ADR 0048).
class OcptDayConverter extends TypeConverter<DateTime, String> {
  /// Class constructor
  const OcptDayConverter();

  /// {@macro drift.TypeConverter.fromSql}
  @override
  DateTime fromSql(String fromDb) => ocptReadStoredDay(fromDb);

  /// {@macro drift.TypeConverter.toSql}
  @override
  String toSql(DateTime value) => ocptStoredTextOfDay(value);
}
