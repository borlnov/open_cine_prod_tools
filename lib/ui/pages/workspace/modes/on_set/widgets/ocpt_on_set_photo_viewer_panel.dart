// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_asset_transfer_entry.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_transfer_state.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_photo_viewer.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_sheet_scope.dart';

/// Get what the viewer shows while only the thumbnail of a continuity photo is on this device, as
/// [transfer] says, or null when the image is to be drawn: the thumbnail at [thumbnailPath],
/// blurred, under a ring while the image is downloaded, or under the sentence saying the relay does
/// not hold it. [failure], how asking for the image came out when it did not bring it, is said in
/// the place of the ring while nothing downloads it.
OcptPhotoViewerWaiting? ocptOnSetPhotoWaitingOf(
  Tr tr,
  OcptAssetTransferEntry transfer, {
  required String thumbnailPath,
  OcptBlobStatus? failure,
}) {
  if (transfer.isImageElsewhere) {
    return (
      thumbnailPath: thumbnailPath,
      message: tr.photoViewerNotOnDevice,
      isInProgress: false,
      isBlurred: false,
    );
  }
  if (transfer.state != OcptAssetTransferState.thumbnailOnly) {
    return null;
  }

  final said = switch (transfer.isImageDownloading ? null : failure) {
    OcptBlobStatus.unreachable || OcptBlobStatus.rejected => tr.photoViewerUnreachable,
    OcptBlobStatus.notWritten => tr.fileNotWrittenOnDevice,
    _ => null,
  };
  if (said != null && !transfer.isImageNotOnRelay) {
    return (thumbnailPath: thumbnailPath, message: said, isInProgress: false, isBlurred: false);
  }

  return (
    thumbnailPath: thumbnailPath,
    message: transfer.isImageNotOnRelay ? tr.onSetPhotoImageNotOnRelay : tr.onSetPhotoDownloading,
    isInProgress: !transfer.isImageNotOnRelay,
    isBlurred: true,
  );
}

/// The viewer of the photo the photos bloc shows, wired to the mode.
///
/// Deleting a photo is irreversible for the crew, so the question is asked here, through
/// `OcptConfirmDialog`, before the bloc is told: the viewer itself only asks. Under a read-only
/// preview the delete button is withheld.
class OcptOnSetPhotoViewerPanel extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetPhotoViewerPanel({super.key, required this.state});

  /// Build the viewer of the photo the photos bloc shows.
  @override
  Widget build(BuildContext context) => BlocBuilder<OcptOnSetPhotosBloc, OcptOnSetPhotosState>(
    builder: (context, photosState) {
      final photoId = photosState.viewedPhotoId;
      final matching = state.photos.where((photo) => photo.id == photoId);
      if (matching.isEmpty) {
        return const SizedBox.shrink();
      }

      final photo = matching.first;
      final bloc = context.read<OcptOnSetPhotosBloc>();
      void close() => bloc.add(const OcptOnSetPhotoViewerClosedEvent());
      OcptSheetScope.maybeOf(context)?.register(close);

      return OcptPhotoViewer(
        key: ValueKey(photo.id),
        imagePath: ocptAssetLocalPathOf(state.projectFilePath, photo.path),
        caption: photo.label,
        waiting: ocptOnSetPhotoWaitingOf(
          Tr.of(context),
          photosState.transfers.entryOf(photo.id),
          thumbnailPath: ocptAssetLocalPathOf(state.projectFilePath, photo.thumbnailPath),
          failure: photosState.viewedFailure,
        ),
        onClosed: close,
        onDeleteRequested: state.isReadOnly
            ? null
            : () => _requestDeletion(context, photo.id, bloc),
      );
    },
  );

  /// Ask `OcptConfirmDialog` whether the photo [photoId] really is to be deleted, then tell the
  /// photos bloc.
  Future<void> _requestDeletion(
    BuildContext context,
    String photoId,
    OcptOnSetPhotosBloc bloc,
  ) async {
    final tr = Tr.of(context);
    final confirmed = await OcptConfirmDialog.show(
      context,
      title: tr.onSetDeletePhotoTitle,
      message: tr.onSetDeletePhotoMessage,
      cancelLabel: tr.onSetCancelAction,
      confirmLabel: tr.onSetDeleteNoteAction,
    );
    if (confirmed != true) {
      return;
    }

    bloc.add(OcptOnSetPhotoRemovedEvent(photoId: photoId));
  }
}
