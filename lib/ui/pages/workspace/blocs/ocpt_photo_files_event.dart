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

/// Tell that a photo is being read full screen, to be told when it is no longer there.
final class OcptPhotoViewedEvent extends OcptPhotoFilesEvent {
  /// The id of the asset.
  final String assetId;

  /// What stands for the viewer reading it, which its closing names again.
  final Object viewer;

  /// Class constructor
  const OcptPhotoViewedEvent({required this.assetId, required this.viewer});
}

/// Tell that the viewer of a photo closed, which ends the watch on it.
final class OcptPhotoViewClosedEvent extends OcptPhotoFilesEvent {
  /// What stands for the viewer which closed.
  final Object viewer;

  /// Class constructor
  const OcptPhotoViewClosedEvent({required this.viewer});
}

/// Tell that a photo being read is no longer in the project.
final class OcptPhotoRemovedEvent extends OcptPhotoFilesEvent {
  /// The id of the asset.
  final String assetId;

  /// Class constructor
  const OcptPhotoRemovedEvent({required this.assetId});
}

/// Request the image of one photo.
final class OcptPhotoImageRequestedEvent extends OcptPhotoFilesEvent {
  /// The id of the asset.
  final String assetId;

  /// Class constructor
  const OcptPhotoImageRequestedEvent({required this.assetId});
}
