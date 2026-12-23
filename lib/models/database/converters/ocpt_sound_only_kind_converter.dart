// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';

/// Convert a [OcptSoundOnlyKind] to and from the text stored in the `shots.soundOnlyKind` column.
class OcptSoundOnlyKindConverter extends TypeConverter<OcptSoundOnlyKind, String> {
  /// Class constructor
  const OcptSoundOnlyKindConverter();

  /// {@macro drift.TypeConverter.fromSql}
  @override
  OcptSoundOnlyKind fromSql(String fromDb) => OcptSoundOnlyKind.values.byName(fromDb);

  /// {@macro drift.TypeConverter.toSql}
  @override
  String toSql(OcptSoundOnlyKind value) => value.name;
}
