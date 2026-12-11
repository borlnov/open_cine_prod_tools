// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';

/// Convert a [OcptOnSetTopic] to and from the text stored in the `on_set_notes.topic` column.
class OcptOnSetTopicConverter extends TypeConverter<OcptOnSetTopic, String> {
  /// Class constructor
  const OcptOnSetTopicConverter();

  /// {@macro drift.TypeConverter.fromSql}
  @override
  OcptOnSetTopic fromSql(String fromDb) => OcptOnSetTopic.values.byName(fromDb);

  /// {@macro drift.TypeConverter.toSql}
  @override
  String toSql(OcptOnSetTopic value) => value.name;
}
