// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_asset_transfer_entry.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_photo_rejection.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';

/// The state of `OcptOnSetPhotosBloc`: the photo just taken or imported while its sheet is open,
/// what is typed about it, the photo the viewer shows, and what was refused.
class OcptOnSetPhotosState extends BlocStateForMixin<OcptOnSetPhotosState> {
  /// Whether the sheet saying what a new photo shows is open.
  final bool isSheetOpen;

  /// Whether the picture of the new photo is being reduced, which the sheet shows as a progress.
  final bool isProcessing;

  /// The two files of the new photo once reduced, or null while they are not ready.
  final OcptEncodedImage? draft;

  /// Whether the new photo is about the whole sequence rather than the shot shown.
  final bool isWholeSequence;

  /// The topic of the new photo.
  final OcptOnSetTopic topic;

  /// The id of the role the new photo shows, or null.
  final String? roleId;

  /// The caption typed for the new photo.
  final String caption;

  /// The id of the photo the viewer shows, or null when it is closed.
  final String? viewedPhotoId;

  /// How asking for the image of the photo the viewer shows came out when it did not bring it, or
  /// null.
  final OcptBlobStatus? viewedFailure;

  /// Whether the viewer was opened from the continuity sheet, which closing it goes back to;
  /// otherwise it goes back to the role's body.
  final bool isViewerFromContinuity;

  /// What was refused last, until the view has said it.
  final OcptOnSetPhotoRejection rejection;

  /// Whether a write failed and the view has not told the person yet.
  final bool hasWriteError;

  /// Where the files of each photo stand: on this device, on their way, waiting to be sent, or not
  /// on the relay. Empty for a project that is not shared.
  final OcptAssetTransferOverview transfers;

  /// Class constructor
  const OcptOnSetPhotosState({
    required this.isSheetOpen,
    required this.isProcessing,
    required this.draft,
    required this.isWholeSequence,
    required this.topic,
    required this.roleId,
    required this.caption,
    required this.viewedPhotoId,
    required this.rejection,
    this.isViewerFromContinuity = false,
    this.viewedFailure,
    required this.hasWriteError,
    this.transfers = OcptAssetTransferOverview.none,
  });

  /// Build the state of a bloc with nothing open.
  const OcptOnSetPhotosState.init()
    : isSheetOpen = false,
      isProcessing = false,
      draft = null,
      isWholeSequence = false,
      topic = OcptOnSetTopic.continuity,
      roleId = null,
      caption = "",
      viewedPhotoId = null,
      isViewerFromContinuity = false,
      viewedFailure = null,
      rejection = OcptOnSetPhotoRejection.none,
      hasWriteError = false,
      transfers = OcptAssetTransferOverview.none;

  /// Copy this state, replacing the given fields. A nullable field is cleared by its `force…Value`
  /// flag, since null alone means "keep".
  @override
  OcptOnSetPhotosState copyWith({
    bool? isSheetOpen,
    bool? isProcessing,
    OcptEncodedImage? draft,
    bool forceDraftValue = false,
    bool? isWholeSequence,
    OcptOnSetTopic? topic,
    String? roleId,
    bool forceRoleIdValue = false,
    String? caption,
    String? viewedPhotoId,
    bool forceViewedPhotoIdValue = false,
    bool? isViewerFromContinuity,
    OcptBlobStatus? viewedFailure,
    bool forceViewedFailureValue = false,
    OcptOnSetPhotoRejection? rejection,
    bool? hasWriteError,
    OcptAssetTransferOverview? transfers,
  }) => OcptOnSetPhotosState(
    isSheetOpen: isSheetOpen ?? this.isSheetOpen,
    isProcessing: isProcessing ?? this.isProcessing,
    draft: forceDraftValue ? draft : (draft ?? this.draft),
    isWholeSequence: isWholeSequence ?? this.isWholeSequence,
    topic: topic ?? this.topic,
    roleId: forceRoleIdValue ? roleId : (roleId ?? this.roleId),
    caption: caption ?? this.caption,
    viewedPhotoId: forceViewedPhotoIdValue ? viewedPhotoId : (viewedPhotoId ?? this.viewedPhotoId),
    isViewerFromContinuity: isViewerFromContinuity ?? this.isViewerFromContinuity,
    viewedFailure: forceViewedFailureValue ? viewedFailure : (viewedFailure ?? this.viewedFailure),
    rejection: rejection ?? this.rejection,
    hasWriteError: hasWriteError ?? this.hasWriteError,
    transfers: transfers ?? this.transfers,
  );

  /// Copy this state with the sheet of a new photo open on its defaults, its picture being
  /// reduced.
  OcptOnSetPhotosState copyToProcessing() => copyWith(
    isSheetOpen: true,
    isProcessing: true,
    forceDraftValue: true,
    isWholeSequence: false,
    topic: OcptOnSetTopic.continuity,
    forceRoleIdValue: true,
    caption: "",
  );

  /// Copy this state with the picture reduced into [draft].
  OcptOnSetPhotosState copyWithDraft({required OcptEncodedImage draft}) =>
      copyWith(isProcessing: false, draft: draft);

  /// Copy this state with the sheet of a new photo closed and what it held dropped.
  OcptOnSetPhotosState copyWithSheetClosed() =>
      copyWith(isSheetOpen: false, isProcessing: false, forceDraftValue: true);

  /// Copy this state with the new photo's scope, topic, character or caption changed.
  OcptOnSetPhotosState copyWithEdits({
    bool? isWholeSequence,
    OcptOnSetTopic? topic,
    String? roleId,
    bool isRoleCleared = false,
    String? caption,
  }) => copyWith(
    isWholeSequence: isWholeSequence,
    topic: topic,
    roleId: roleId,
    forceRoleIdValue: isRoleCleared || roleId != null,
    caption: caption,
  );

  /// Copy this state with the viewer open on [photoId], opened from the continuity sheet when
  /// [isFromContinuity] is true.
  OcptOnSetPhotosState copyWithViewing({required String photoId, required bool isFromContinuity}) =>
      copyWith(
        viewedPhotoId: photoId,
        forceViewedPhotoIdValue: true,
        forceViewedFailureValue: true,
        isViewerFromContinuity: isFromContinuity,
      );

  /// Copy this state with the image of the photo the viewer shows not brought, for [failure].
  OcptOnSetPhotosState copyWithViewedFailure({required OcptBlobStatus failure}) =>
      copyWith(viewedFailure: failure);

  /// Copy this state with the viewer closed.
  OcptOnSetPhotosState copyWithViewerClosed() => copyWith(forceViewedPhotoIdValue: true);

  /// Copy this state with a picture refused for [rejection].
  OcptOnSetPhotosState copyWithRejection({required OcptOnSetPhotoRejection rejection}) =>
      copyWith(rejection: rejection);

  /// Copy this state as one whose write failed.
  OcptOnSetPhotosState copyToWriteFailed() => copyWith(hasWriteError: true);

  /// Copy this state with the files of the photos standing as [transfers] says.
  OcptOnSetPhotosState copyWithTransfers({required OcptAssetTransferOverview transfers}) =>
      copyWith(transfers: transfers);

  /// Copy this state with the write error told.
  OcptOnSetPhotosState copyWithWriteErrorDismissed() => copyWith(hasWriteError: false);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    isSheetOpen,
    isProcessing,
    draft,
    isWholeSequence,
    topic,
    roleId,
    caption,
    viewedPhotoId,
    isViewerFromContinuity,
    viewedFailure,
    rejection,
    hasWriteError,
    transfers,
  ];
}
