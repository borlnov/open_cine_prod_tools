// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_photo_pick_status.dart';

/// What asking the platform for the picture of an on-set photo gave back.
class OcptOnSetPhotoPick extends Equatable {
  /// How the request ended.
  final OcptOnSetPhotoPickStatus status;

  /// The bytes of the picture, set only when [status] is `picked`.
  final Uint8List? bytes;

  /// Whether the platform already reduced the picture to the size and the quality of an on-set
  /// photo, as the phone's picker does at capture.
  final bool isAlreadyReduced;

  /// Class constructor
  const OcptOnSetPhotoPick({required this.status, this.bytes, this.isAlreadyReduced = false});

  /// Build the answer of a person who backed out.
  const OcptOnSetPhotoPick.cancelled()
    : status = OcptOnSetPhotoPickStatus.cancelled,
      bytes = null,
      isAlreadyReduced = false;

  /// Build the answer of a platform that could not give a picture.
  const OcptOnSetPhotoPick.failed()
    : status = OcptOnSetPhotoPickStatus.failed,
      bytes = null,
      isAlreadyReduced = false;

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [status, bytes, isAlreadyReduced];
}
