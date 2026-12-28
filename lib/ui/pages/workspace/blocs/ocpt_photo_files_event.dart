// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';

/// The events of `OcptPhotoFilesBloc`.
sealed class OcptPhotoFilesEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptPhotoFilesEvent();
}

/// Tell that files of photos arrived on this device.
final class OcptPhotoFilesArrivedEvent extends OcptPhotoFilesEvent {
  /// Class constructor
  const OcptPhotoFilesArrivedEvent();
}

/// Request the image of one photo.
final class OcptPhotoImageRequestedEvent extends OcptPhotoFilesEvent {
  /// The id of the asset.
  final String assetId;

  /// Class constructor
  const OcptPhotoImageRequestedEvent({required this.assetId});
}
