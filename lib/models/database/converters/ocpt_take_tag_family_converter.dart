// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';

/// Convert a [OcptTakeTagFamily] to and from the text stored in the `take_tags.family` column.
class OcptTakeTagFamilyConverter extends TypeConverter<OcptTakeTagFamily, String> {
  /// Class constructor
  const OcptTakeTagFamilyConverter();

  /// {@macro drift.TypeConverter.fromSql}
  @override
  OcptTakeTagFamily fromSql(String fromDb) => OcptTakeTagFamily.values.byName(fromDb);

  /// {@macro drift.TypeConverter.toSql}
  @override
  String toSql(OcptTakeTagFamily value) => value.name;
}
