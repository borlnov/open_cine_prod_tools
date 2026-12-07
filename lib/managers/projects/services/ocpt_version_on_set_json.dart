// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/managers/projects/services/ocpt_version_json_keys.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_version_json_production_keys.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_version_json_reader.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// The JSON shape of the rows the on-set mode keeps in a version's payload: one serializer and one
/// parser per table, mirroring its columns.
abstract final class OcptVersionOnSetJson {
  /// Serialize one `takes` row.
  static Map<String, dynamic> takeToJson(OcptTakeRow row) => {
    OcptVersionJsonKeys.idKey: row.id,
    OcptVersionJsonKeys.shotIdKey: row.shotId,
    OcptVersionJsonProductionKeys.takeNumberKey: row.takeNumber,
    OcptVersionJsonProductionKeys.shootingDayIdKey: row.shootingDayId,
    OcptVersionJsonProductionKeys.resultKey: row.result.name,
    OcptVersionJsonProductionKeys.isCircledKey: row.isCircled,
    OcptVersionJsonKeys.isMosKey: row.isMos,
    OcptVersionJsonProductionKeys.durationMsKey: row.durationMs,
    OcptVersionJsonProductionKeys.recordedAtKey: row.recordedAt.toIso8601String(),
    OcptVersionJsonKeys.sortKeyKey: row.sortKey,
    OcptVersionJsonKeys.isDeletedKey: row.isDeleted,
  };

  /// Parse one `takes` row.
  static OcptTakeRow takeFromJson(Map<String, dynamic> json) => OcptTakeRow(
    id: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.idKey),
    shotId: OcptVersionJsonReader.readNullableString(json, OcptVersionJsonKeys.shotIdKey),
    takeNumber: OcptVersionJsonReader.readInt(json, OcptVersionJsonProductionKeys.takeNumberKey),
    shootingDayId: OcptVersionJsonReader.readString(
      json,
      OcptVersionJsonProductionKeys.shootingDayIdKey,
    ),
    result: OcptVersionJsonReader.readEnum(
      json,
      OcptVersionJsonProductionKeys.resultKey,
      OcptTakeVerdict.values.asNameMap(),
    ),
    isCircled: OcptVersionJsonReader.readBool(json, OcptVersionJsonProductionKeys.isCircledKey),
    isMos: OcptVersionJsonReader.readBool(json, OcptVersionJsonKeys.isMosKey),
    durationMs: OcptVersionJsonReader.readNullableInt(
      json,
      OcptVersionJsonProductionKeys.durationMsKey,
    ),
    recordedAt: OcptVersionJsonReader.readDateTime(
      json,
      OcptVersionJsonProductionKeys.recordedAtKey,
    ),
    sortKey: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.sortKeyKey),
    isDeleted: OcptVersionJsonReader.readBool(json, OcptVersionJsonKeys.isDeletedKey),
  );
}
