// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';

/// Convert a [OcptFileNumbering] to and from the text stored in the
/// `recording_devices.numbering` column.
class OcptFileNumberingConverter extends TypeConverter<OcptFileNumbering, String> {
  /// Class constructor
  const OcptFileNumberingConverter();

  /// {@macro drift.TypeConverter.fromSql}
  @override
  OcptFileNumbering fromSql(String fromDb) => OcptFileNumbering.values.byName(fromDb);

  /// {@macro drift.TypeConverter.toSql}
  @override
  String toSql(OcptFileNumbering value) => value.name;
}
