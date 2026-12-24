// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/managers/projects/services/ocpt_version_json_keys.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_version_json_production_keys.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_version_json_reader.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_mic_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';

/// The JSON shape of the rows the on-set mode keeps in a version's payload: one serializer and one
/// parser per table, mirroring its columns.
abstract final class OcptVersionOnSetJson {
  /// Serialize one `takes` row.
  static Map<String, dynamic> takeToJson(OcptTakeRow row) => {
    OcptVersionJsonKeys.idKey: row.id,
    OcptVersionJsonKeys.kindKey: row.kind.name,
    OcptVersionJsonKeys.soundOnlyKindKey: row.soundOnlyKind?.name,
    OcptVersionJsonKeys.shotIdKey: row.shotId,
    OcptVersionJsonProductionKeys.relatedTakeIdKey: row.relatedTakeId,
    OcptVersionJsonKeys.locationIdKey: row.locationId,
    OcptVersionJsonProductionKeys.setIdKey: row.setId,
    OcptVersionJsonKeys.labelKey: row.label,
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
    kind: OcptVersionJsonReader.readEnum(
      json,
      OcptVersionJsonKeys.kindKey,
      OcptTakeKind.values.asNameMap(),
    ),
    soundOnlyKind: OcptVersionJsonReader.readNullableEnum(
      json,
      OcptVersionJsonKeys.soundOnlyKindKey,
      OcptSoundOnlyKind.values.asNameMap(),
    ),
    shotId: OcptVersionJsonReader.readNullableString(json, OcptVersionJsonKeys.shotIdKey),
    relatedTakeId: OcptVersionJsonReader.readNullableString(
      json,
      OcptVersionJsonProductionKeys.relatedTakeIdKey,
    ),
    locationId: OcptVersionJsonReader.readNullableString(json, OcptVersionJsonKeys.locationIdKey),
    setId: OcptVersionJsonReader.readNullableString(json, OcptVersionJsonProductionKeys.setIdKey),
    label: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.labelKey),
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

  /// Serialize one `recording_devices` row.
  static Map<String, dynamic> recordingDeviceToJson(OcptRecordingDeviceRow row) => {
    OcptVersionJsonKeys.idKey: row.id,
    OcptVersionJsonKeys.kindKey: row.kind.name,
    OcptVersionJsonKeys.labelKey: row.label,
    OcptVersionJsonProductionKeys.numberingKey: row.numbering.name,
    OcptVersionJsonKeys.sortKeyKey: row.sortKey,
    OcptVersionJsonKeys.isDeletedKey: row.isDeleted,
  };

  /// Parse one `recording_devices` row.
  static OcptRecordingDeviceRow recordingDeviceFromJson(Map<String, dynamic> json) =>
      OcptRecordingDeviceRow(
        id: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.idKey),
        kind: OcptVersionJsonReader.readEnum(
          json,
          OcptVersionJsonKeys.kindKey,
          OcptRecordingDeviceKind.values.asNameMap(),
        ),
        label: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.labelKey),
        numbering: OcptVersionJsonReader.readEnum(
          json,
          OcptVersionJsonProductionKeys.numberingKey,
          OcptFileNumbering.values.asNameMap(),
        ),
        sortKey: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.sortKeyKey),
        isDeleted: OcptVersionJsonReader.readBool(json, OcptVersionJsonKeys.isDeletedKey),
      );

  /// Serialize one `recording_inputs` row.
  static Map<String, dynamic> recordingInputToJson(OcptRecordingInputRow row) => {
    OcptVersionJsonKeys.idKey: row.id,
    OcptVersionJsonProductionKeys.deviceIdKey: row.deviceId,
    OcptVersionJsonKeys.labelKey: row.label,
    OcptVersionJsonKeys.kindKey: row.kind.name,
    OcptVersionJsonProductionKeys.roleIdKey: row.roleId,
    OcptVersionJsonKeys.sortKeyKey: row.sortKey,
    OcptVersionJsonKeys.isDeletedKey: row.isDeleted,
  };

  /// Parse one `recording_inputs` row.
  static OcptRecordingInputRow recordingInputFromJson(Map<String, dynamic> json) =>
      OcptRecordingInputRow(
        id: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.idKey),
        deviceId: OcptVersionJsonReader.readString(json, OcptVersionJsonProductionKeys.deviceIdKey),
        label: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.labelKey),
        kind: OcptVersionJsonReader.readEnum(
          json,
          OcptVersionJsonKeys.kindKey,
          OcptMicKind.values.asNameMap(),
        ),
        roleId: OcptVersionJsonReader.readNullableString(
          json,
          OcptVersionJsonProductionKeys.roleIdKey,
        ),
        sortKey: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.sortKeyKey),
        isDeleted: OcptVersionJsonReader.readBool(json, OcptVersionJsonKeys.isDeletedKey),
      );

  /// Serialize one `media_cards` row.
  static Map<String, dynamic> mediaCardToJson(OcptMediaCardRow row) => {
    OcptVersionJsonKeys.idKey: row.id,
    OcptVersionJsonKeys.kindKey: row.kind.name,
    OcptVersionJsonKeys.labelKey: row.label,
    OcptVersionJsonKeys.sortKeyKey: row.sortKey,
    OcptVersionJsonKeys.isDeletedKey: row.isDeleted,
  };

  /// Parse one `media_cards` row.
  static OcptMediaCardRow mediaCardFromJson(Map<String, dynamic> json) => OcptMediaCardRow(
    id: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.idKey),
    kind: OcptVersionJsonReader.readEnum(
      json,
      OcptVersionJsonKeys.kindKey,
      OcptRecordingDeviceKind.values.asNameMap(),
    ),
    label: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.labelKey),
    sortKey: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.sortKeyKey),
    isDeleted: OcptVersionJsonReader.readBool(json, OcptVersionJsonKeys.isDeletedKey),
  );

  /// Serialize one `on_set_settings` row.
  static Map<String, dynamic> onSetSettingsToJson(OcptOnSetSettingsRow row) => {
    OcptVersionJsonKeys.idKey: row.id,
    OcptVersionJsonProductionKeys.tracksMediaOffloadKey: row.tracksMediaOffload,
    OcptVersionJsonKeys.isDeletedKey: row.isDeleted,
  };

  /// Parse one `on_set_settings` row.
  static OcptOnSetSettingsRow onSetSettingsFromJson(Map<String, dynamic> json) =>
      OcptOnSetSettingsRow(
        id: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.idKey),
        tracksMediaOffload: OcptVersionJsonReader.readBool(
          json,
          OcptVersionJsonProductionKeys.tracksMediaOffloadKey,
        ),
        isDeleted: OcptVersionJsonReader.readBool(json, OcptVersionJsonKeys.isDeletedKey),
      );

  /// Serialize one `media_loads` row.
  static Map<String, dynamic> mediaLoadToJson(OcptMediaLoadRow row) => {
    OcptVersionJsonKeys.idKey: row.id,
    OcptVersionJsonProductionKeys.deviceIdKey: row.deviceId,
    OcptVersionJsonKeys.labelKey: row.label,
    OcptVersionJsonProductionKeys.cardIdKey: row.cardId,
    OcptVersionJsonProductionKeys.shootingDayIdKey: row.shootingDayId,
    OcptVersionJsonProductionKeys.mountedAtKey: row.mountedAt.toIso8601String(),
    OcptVersionJsonProductionKeys.offloadedAtKey: row.offloadedAt?.toIso8601String(),
    OcptVersionJsonProductionKeys.offloadedByKey: row.offloadedBy,
    OcptVersionJsonProductionKeys.backupCountKey: row.backupCount,
    OcptVersionJsonKeys.notesKey: row.notes,
    OcptVersionJsonKeys.isDeletedKey: row.isDeleted,
  };

  /// Parse one `media_loads` row.
  static OcptMediaLoadRow mediaLoadFromJson(Map<String, dynamic> json) => OcptMediaLoadRow(
    id: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.idKey),
    deviceId: OcptVersionJsonReader.readString(json, OcptVersionJsonProductionKeys.deviceIdKey),
    label: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.labelKey),
    cardId: OcptVersionJsonReader.readNullableString(json, OcptVersionJsonProductionKeys.cardIdKey),
    shootingDayId: OcptVersionJsonReader.readNullableString(
      json,
      OcptVersionJsonProductionKeys.shootingDayIdKey,
    ),
    mountedAt: OcptVersionJsonReader.readDateTime(json, OcptVersionJsonProductionKeys.mountedAtKey),
    offloadedAt: OcptVersionJsonReader.readNullableDateTime(
      json,
      OcptVersionJsonProductionKeys.offloadedAtKey,
    ),
    offloadedBy: OcptVersionJsonReader.readString(
      json,
      OcptVersionJsonProductionKeys.offloadedByKey,
    ),
    backupCount: OcptVersionJsonReader.readInt(json, OcptVersionJsonProductionKeys.backupCountKey),
    notes: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.notesKey),
    isDeleted: OcptVersionJsonReader.readBool(json, OcptVersionJsonKeys.isDeletedKey),
  );

  /// Serialize one `take_media` row.
  static Map<String, dynamic> takeMediaToJson(OcptTakeMediaRow row) => {
    OcptVersionJsonKeys.idKey: row.id,
    OcptVersionJsonProductionKeys.takeIdKey: row.takeId,
    OcptVersionJsonProductionKeys.deviceIdKey: row.deviceId,
    OcptVersionJsonProductionKeys.loadIdKey: row.loadId,
    OcptVersionJsonProductionKeys.fileNumberKey: row.fileNumber,
    OcptVersionJsonKeys.lensKey: row.lens,
    OcptVersionJsonProductionKeys.elementIdKey: row.elementId,
    OcptVersionJsonProductionKeys.isVerifiedKey: row.isVerified,
    OcptVersionJsonProductionKeys.verdictKey: row.verdict.name,
    OcptVersionJsonKeys.isDeletedKey: row.isDeleted,
  };

  /// Parse one `take_media` row.
  static OcptTakeMediaRow takeMediaFromJson(Map<String, dynamic> json) => OcptTakeMediaRow(
    id: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.idKey),
    takeId: OcptVersionJsonReader.readString(json, OcptVersionJsonProductionKeys.takeIdKey),
    deviceId: OcptVersionJsonReader.readString(json, OcptVersionJsonProductionKeys.deviceIdKey),
    loadId: OcptVersionJsonReader.readNullableString(json, OcptVersionJsonProductionKeys.loadIdKey),
    fileNumber: OcptVersionJsonReader.readString(json, OcptVersionJsonProductionKeys.fileNumberKey),
    lens: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.lensKey),
    elementId: OcptVersionJsonReader.readNullableString(
      json,
      OcptVersionJsonProductionKeys.elementIdKey,
    ),
    isVerified: OcptVersionJsonReader.readBool(json, OcptVersionJsonProductionKeys.isVerifiedKey),
    verdict: OcptVersionJsonReader.readEnum(
      json,
      OcptVersionJsonProductionKeys.verdictKey,
      OcptTakeVerdict.values.asNameMap(),
    ),
    isDeleted: OcptVersionJsonReader.readBool(json, OcptVersionJsonKeys.isDeletedKey),
  );

  /// Serialize one `take_scenes` row.
  static Map<String, dynamic> takeSceneToJson(OcptTakeSceneRow row) => {
    OcptVersionJsonKeys.idKey: row.id,
    OcptVersionJsonProductionKeys.takeIdKey: row.takeId,
    OcptVersionJsonKeys.sceneIdKey: row.sceneId,
    OcptVersionJsonKeys.isDeletedKey: row.isDeleted,
  };

  /// Parse one `take_scenes` row.
  static OcptTakeSceneRow takeSceneFromJson(Map<String, dynamic> json) => OcptTakeSceneRow(
    id: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.idKey),
    takeId: OcptVersionJsonReader.readString(json, OcptVersionJsonProductionKeys.takeIdKey),
    sceneId: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.sceneIdKey),
    isDeleted: OcptVersionJsonReader.readBool(json, OcptVersionJsonKeys.isDeletedKey),
  );

  /// Serialize one `take_tags` row.
  static Map<String, dynamic> takeTagToJson(OcptTakeTagRow row) => {
    OcptVersionJsonKeys.idKey: row.id,
    OcptVersionJsonProductionKeys.takeIdKey: row.takeId,
    OcptVersionJsonProductionKeys.phraseKeyKey: row.phraseKey,
    OcptVersionJsonKeys.labelKey: row.label,
    OcptVersionJsonProductionKeys.familyKey: row.family.name,
    OcptVersionJsonProductionKeys.roleIdKey: row.roleId,
    OcptVersionJsonProductionKeys.deviceIdKey: row.deviceId,
    OcptVersionJsonProductionKeys.inputIdKey: row.inputId,
    OcptVersionJsonProductionKeys.createdAtKey: row.createdAt.toIso8601String(),
    OcptVersionJsonKeys.sortKeyKey: row.sortKey,
    OcptVersionJsonKeys.isDeletedKey: row.isDeleted,
  };

  /// Parse one `take_tags` row.
  static OcptTakeTagRow takeTagFromJson(Map<String, dynamic> json) => OcptTakeTagRow(
    id: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.idKey),
    takeId: OcptVersionJsonReader.readString(json, OcptVersionJsonProductionKeys.takeIdKey),
    phraseKey: OcptVersionJsonReader.readString(json, OcptVersionJsonProductionKeys.phraseKeyKey),
    label: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.labelKey),
    family: OcptVersionJsonReader.readEnum(
      json,
      OcptVersionJsonProductionKeys.familyKey,
      OcptTakeTagFamily.values.asNameMap(),
    ),
    roleId: OcptVersionJsonReader.readNullableString(json, OcptVersionJsonProductionKeys.roleIdKey),
    deviceId: OcptVersionJsonReader.readNullableString(
      json,
      OcptVersionJsonProductionKeys.deviceIdKey,
    ),
    inputId: OcptVersionJsonReader.readNullableString(
      json,
      OcptVersionJsonProductionKeys.inputIdKey,
    ),
    createdAt: OcptVersionJsonReader.readDateTime(json, OcptVersionJsonProductionKeys.createdAtKey),
    sortKey: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.sortKeyKey),
    isDeleted: OcptVersionJsonReader.readBool(json, OcptVersionJsonKeys.isDeletedKey),
  );

  /// Serialize one `on_set_notes` row.
  static Map<String, dynamic> onSetNoteToJson(OcptOnSetNoteRow row) => {
    OcptVersionJsonKeys.idKey: row.id,
    OcptVersionJsonKeys.sceneIdKey: row.sceneId,
    OcptVersionJsonKeys.shotIdKey: row.shotId,
    OcptVersionJsonProductionKeys.topicKey: row.topic.name,
    OcptVersionJsonProductionKeys.roleIdKey: row.roleId,
    OcptVersionJsonProductionKeys.bodyKey: row.body,
    OcptVersionJsonProductionKeys.createdAtKey: row.createdAt.toIso8601String(),
    OcptVersionJsonKeys.sortKeyKey: row.sortKey,
    OcptVersionJsonKeys.isDeletedKey: row.isDeleted,
  };

  /// Parse one `on_set_notes` row.
  static OcptOnSetNoteRow onSetNoteFromJson(Map<String, dynamic> json) => OcptOnSetNoteRow(
    id: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.idKey),
    sceneId: OcptVersionJsonReader.readNullableString(json, OcptVersionJsonKeys.sceneIdKey),
    shotId: OcptVersionJsonReader.readNullableString(json, OcptVersionJsonKeys.shotIdKey),
    topic: OcptVersionJsonReader.readEnum(
      json,
      OcptVersionJsonProductionKeys.topicKey,
      OcptOnSetTopic.values.asNameMap(),
    ),
    roleId: OcptVersionJsonReader.readNullableString(json, OcptVersionJsonProductionKeys.roleIdKey),
    body: OcptVersionJsonReader.readString(json, OcptVersionJsonProductionKeys.bodyKey),
    createdAt: OcptVersionJsonReader.readDateTime(json, OcptVersionJsonProductionKeys.createdAtKey),
    sortKey: OcptVersionJsonReader.readString(json, OcptVersionJsonKeys.sortKeyKey),
    isDeleted: OcptVersionJsonReader.readBool(json, OcptVersionJsonKeys.isDeletedKey),
  );
}
