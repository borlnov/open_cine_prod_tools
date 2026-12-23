// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_on_set_photo_pick.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_photo_source.dart';

/// What gives the on-set mode the picture of a photo: the seam between the mode and the platform
/// plugins, so that nothing under test reaches a real plugin channel.
abstract class OcptOnSetPhotoPicker {
  /// Class constructor
  const OcptOnSetPhotoPicker();

  /// Ask the platform for a picture from [source], and answer what it gave.
  Future<OcptOnSetPhotoPick> pick(OcptOnSetPhotoSource source);
}
