// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';

/// Convert a [OcptRecordingDeviceKind] to and from the text stored in the
/// `recording_devices.kind` column.
class OcptRecordingDeviceKindConverter extends TypeConverter<OcptRecordingDeviceKind, String> {
  /// Class constructor
  const OcptRecordingDeviceKindConverter();

  /// {@macro drift.TypeConverter.fromSql}
  @override
  OcptRecordingDeviceKind fromSql(String fromDb) => OcptRecordingDeviceKind.values.byName(fromDb);

  /// {@macro drift.TypeConverter.toSql}
  @override
  String toSql(OcptRecordingDeviceKind value) => value.name;
}
