// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/types/ocpt_parked_changeset_reason.dart';

/// Store an [OcptParkedChangesetReason] as its own name.
class OcptParkedChangesetReasonConverter extends TypeConverter<OcptParkedChangesetReason, String> {
  /// Class constructor
  const OcptParkedChangesetReasonConverter();

  /// {@macro drift.TypeConverter.fromSql}
  @override
  OcptParkedChangesetReason fromSql(String fromDb) =>
      OcptParkedChangesetReason.values.byName(fromDb);

  /// {@macro drift.TypeConverter.toSql}
  @override
  String toSql(OcptParkedChangesetReason value) => value.name;
}
