// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/managers/projects/services/ocpt_version_json_keys.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_version_json_production_keys.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_version_json_reader.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

/// The JSON shape of the rows of the production's plan in a version payload: the milestones, the
/// tasks and who takes them on.
abstract final class OcptVersionProductionJson {
  /// Serialize one `milestones` row.
  static Map<String, dynamic> milestoneToJson(OcptMilestoneRow row) => {
    OcptVersionJsonKeys.idKey: row.id,
    OcptVersionJsonKeys.nameKey: row.name,
    OcptVersionJsonProductionKeys.dateKey: row.date.toIso8601String(),
    OcptVersionJsonProductionKeys.descriptionKey: row.description,
    OcptVersionJsonKeys.isDeletedKey: row.isDeleted,
  };

  /// Parse one `milestones` row.
  static OcptMilestoneRow milestoneFromJson(Map<String, dynamic> json) => OcptMilestoneRow(
    id: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.idKey),
    name: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.nameKey),
    date: OcptVersionJsonReader.readDateTime(json, OcptVersionJsonProductionKeys.dateKey),
    description: OcptVersionJsonReader.readString(
      json,
      OcptVersionJsonProductionKeys.descriptionKey,
    ),
    isDeleted: OcptVersionJsonReader.readBool(json, OcptVersionJsonKeys.isDeletedKey),
  );

  /// Serialize one `tasks` row.
  static Map<String, dynamic> taskToJson(OcptTaskRow row) => {
    OcptVersionJsonKeys.idKey: row.id,
    OcptVersionJsonKeys.titleKey: row.title,
    OcptVersionJsonProductionKeys.descriptionKey: row.description,
    OcptVersionJsonKeys.startDateKey: row.startDate.toIso8601String(),
    OcptVersionJsonProductionKeys.deadlineKey: row.deadline.toIso8601String(),
    OcptVersionJsonKeys.statusKey: row.status.name,
    OcptVersionJsonProductionKeys.milestoneIdKey: row.milestoneId,
    OcptVersionJsonKeys.isDeletedKey: row.isDeleted,
  };

  /// Parse one `tasks` row.
  static OcptTaskRow taskFromJson(Map<String, dynamic> json) => OcptTaskRow(
    id: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.idKey),
    title: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.titleKey),
    description: OcptVersionJsonReader.readString(
      json,
      OcptVersionJsonProductionKeys.descriptionKey,
    ),
    startDate: OcptVersionJsonReader.readDateTime(json, OcptVersionJsonKeys.startDateKey),
    deadline: OcptVersionJsonReader.readDateTime(json, OcptVersionJsonProductionKeys.deadlineKey),
    status: OcptVersionJsonReader.readEnum(
      json,
      OcptVersionJsonKeys.statusKey,
      OcptTaskStatus.values.asNameMap(),
    ),
    milestoneId: OcptVersionJsonReader.readNullableString(
      json,
      OcptVersionJsonProductionKeys.milestoneIdKey,
    ),
    isDeleted: OcptVersionJsonReader.readBool(json, OcptVersionJsonKeys.isDeletedKey),
  );

  /// Serialize one `task_assignees` row.
  static Map<String, dynamic> taskAssigneeToJson(OcptTaskAssigneeRow row) => {
    OcptVersionJsonKeys.idKey: row.id,
    OcptVersionJsonProductionKeys.taskIdKey: row.taskId,
    OcptVersionJsonKeys.personIdKey: row.personId,
    OcptVersionJsonKeys.isDeletedKey: row.isDeleted,
  };

  /// Parse one `task_assignees` row.
  static OcptTaskAssigneeRow taskAssigneeFromJson(Map<String, dynamic> json) => OcptTaskAssigneeRow(
    id: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.idKey),
    taskId: OcptVersionJsonReader.readString(json, OcptVersionJsonProductionKeys.taskIdKey),
    personId: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.personIdKey),
    isDeleted: OcptVersionJsonReader.readBool(json, OcptVersionJsonKeys.isDeletedKey),
  );
}
