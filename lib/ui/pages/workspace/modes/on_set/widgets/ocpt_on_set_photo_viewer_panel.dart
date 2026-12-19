// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_photo_viewer.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_frame.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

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
      OcptOnSetSheetScope.maybeOf(context)?.register(close);

      return OcptOnSetPhotoViewer(
        key: ValueKey(photo.id),
        imagePath: ocptAssetLocalPathOf(state.projectFilePath, photo.path),
        caption: photo.label,
        thumbnailPath: ocptAssetLocalPathOf(state.projectFilePath, photo.thumbnailPath),
        transfer: photosState.transfers.entryOf(photo.id),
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
