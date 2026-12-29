// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

/// Convert a [OcptTaskStatus] to and from the text stored in the `tasks.status` column.
class OcptTaskStatusConverter extends TypeConverter<OcptTaskStatus, String> {
  /// Class constructor
  const OcptTaskStatusConverter();

  /// {@macro drift.TypeConverter.fromSql}
  @override
  OcptTaskStatus fromSql(String fromDb) => OcptTaskStatus.values.byName(fromDb);

  /// {@macro drift.TypeConverter.toSql}
  @override
  String toSql(OcptTaskStatus value) => value.name;
}
