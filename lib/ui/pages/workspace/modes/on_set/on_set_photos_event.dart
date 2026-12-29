// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_photo_source.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';

/// The events of `OcptOnSetPhotosBloc`: what is done to the continuity photos.
sealed class OcptOnSetPhotosEvent extends BlocEventForMixin {
  /// Class constructor
  const OcptOnSetPhotosEvent();
}

/// Start a photo: a phone first asks where the picture comes from, a desktop opens its file
/// chooser at once.
class OcptOnSetPhotoRequestedEvent extends OcptOnSetPhotosEvent {
  /// Class constructor
  const OcptOnSetPhotoRequestedEvent();
}

/// Give up choosing where the picture comes from.
class OcptOnSetPhotoSourceClosedEvent extends OcptOnSetPhotosEvent {
  /// Class constructor
  const OcptOnSetPhotoSourceClosedEvent();
}

/// Ask the platform for a picture from [source], then open the sheet saying what it shows.
class OcptOnSetPhotoSourceChosenEvent extends OcptOnSetPhotosEvent {
  /// Where the picture comes from.
  final OcptOnSetPhotoSource source;

  /// Class constructor
  const OcptOnSetPhotoSourceChosenEvent({required this.source});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, source];
}

/// Say whether the new photo is about the whole sequence ([isWholeSequence]) or the shot shown.
class OcptOnSetPhotoScopeChangedEvent extends OcptOnSetPhotosEvent {
  /// Whether the photo is about the whole sequence.
  final bool isWholeSequence;

  /// Class constructor
  const OcptOnSetPhotoScopeChangedEvent({required this.isWholeSequence});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, isWholeSequence];
}

/// Choose the topic of the new photo.
class OcptOnSetPhotoTopicChangedEvent extends OcptOnSetPhotosEvent {
  /// The topic chosen.
  final OcptOnSetTopic topic;

  /// Class constructor
  const OcptOnSetPhotoTopicChangedEvent({required this.topic});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, topic];
}

/// Choose the character the new photo shows, or none when [roleId] is null.
class OcptOnSetPhotoRoleChangedEvent extends OcptOnSetPhotosEvent {
  /// The id of the role chosen, or null.
  final String? roleId;

  /// Class constructor
  const OcptOnSetPhotoRoleChangedEvent({required this.roleId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, roleId];
}

/// Keep the caption typed for the new photo.
class OcptOnSetPhotoCaptionChangedEvent extends OcptOnSetPhotosEvent {
  /// The caption typed.
  final String caption;

  /// Class constructor
  const OcptOnSetPhotoCaptionChangedEvent({required this.caption});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, caption];
}

/// Write the new photo as it stands in its sheet, then go back to the continuity view.
class OcptOnSetPhotoSavedEvent extends OcptOnSetPhotosEvent {
  /// Class constructor
  const OcptOnSetPhotoSavedEvent();
}

/// Close the sheet of the new photo without keeping it.
class OcptOnSetPhotoSheetClosedEvent extends OcptOnSetPhotosEvent {
  /// Class constructor
  const OcptOnSetPhotoSheetClosedEvent();
}

/// Open the viewer on the photo [photoId].
class OcptOnSetPhotoViewerOpenedEvent extends OcptOnSetPhotosEvent {
  /// The id of the photo.
  final String photoId;

  /// Class constructor
  const OcptOnSetPhotoViewerOpenedEvent({required this.photoId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, photoId];
}

/// Close the viewer and go back to the continuity view.
class OcptOnSetPhotoViewerClosedEvent extends OcptOnSetPhotosEvent {
  /// Class constructor
  const OcptOnSetPhotoViewerClosedEvent();
}

/// Take the photo [photoId] off, once the person confirmed.
class OcptOnSetPhotoRemovedEvent extends OcptOnSetPhotosEvent {
  /// The id of the photo.
  final String photoId;

  /// Class constructor
  const OcptOnSetPhotoRemovedEvent({required this.photoId});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, photoId];
}

/// Tell that what was refused was shown.
class OcptOnSetPhotoRejectionDismissedEvent extends OcptOnSetPhotosEvent {
  /// Class constructor
  const OcptOnSetPhotoRejectionDismissedEvent();
}

/// Tell that the write error was shown.
class OcptOnSetPhotosWriteErrorDismissedEvent extends OcptOnSetPhotosEvent {
  /// Class constructor
  const OcptOnSetPhotosWriteErrorDismissedEvent();
}

/// Keep how asking for the image of a photo came out.
class OcptOnSetPhotoImageAnsweredEvent extends OcptOnSetPhotosEvent {
  /// The id of the photo asked for.
  final String photoId;

  /// What the request answered.
  final OcptBlobStatus status;

  /// Class constructor
  const OcptOnSetPhotoImageAnsweredEvent({required this.photoId, required this.status});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, photoId, status];
}

/// Read again where the files of the photos stand, because a file arrived, was sent or failed, the
/// photos changed, or the sync session started or stopped.
class OcptOnSetPhotoTransfersChangedEvent extends OcptOnSetPhotosEvent {
  /// Class constructor
  const OcptOnSetPhotoTransfersChangedEvent();
}
