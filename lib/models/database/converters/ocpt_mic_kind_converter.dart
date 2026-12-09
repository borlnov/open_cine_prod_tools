// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/types/ocpt_mic_kind.dart';

/// Convert a [OcptMicKind] to and from the text stored in the `recording_inputs.kind` column.
class OcptMicKindConverter extends TypeConverter<OcptMicKind, String> {
  /// Class constructor
  const OcptMicKindConverter();

  /// {@macro drift.TypeConverter.fromSql}
  @override
  OcptMicKind fromSql(String fromDb) => OcptMicKind.values.byName(fromDb);

  /// {@macro drift.TypeConverter.toSql}
  @override
  String toSql(OcptMicKind value) => value.name;
}
