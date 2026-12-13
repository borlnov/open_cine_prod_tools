// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_photo_tile.dart';

/// The strip of the photos of a shot: a thumbnail each, 96 logical pixels square, side by side in
/// one horizontal scroll. Tapping one opens it in the full-screen viewer.
///
/// A shot with no photo draws nothing.
class OcptOnSetShotPhotos extends StatelessWidget {
  /// The height of the strip, and the side of each thumbnail, in logical pixels.
  static const double height = 96;

  /// The mode's state.
  final OcptOnSetState state;

  /// The id of the shot whose photos are shown.
  final String shotId;

  /// Class constructor
  const OcptOnSetShotPhotos({super.key, required this.state, required this.shotId});

  /// Build the strip as a [BlocBuilder] over the photos bloc, which knows where the files stand.
  @override
  Widget build(BuildContext context) {
    final photos = [
      for (final photo in state.photos)
        if (photo.shotId == shotId) photo,
    ];
    if (photos.isEmpty) {
      return const SizedBox.shrink();
    }

    final bloc = context.read<OcptOnSetPhotosBloc>();
    final gap = OcptOnSetMetrics.of(context).gap;

    return BlocBuilder<OcptOnSetPhotosBloc, OcptOnSetPhotosState>(
      builder: (context, photosState) => SizedBox(
        height: height,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: photos.length,
          separatorBuilder: (context, index) => SizedBox(width: gap),
          itemBuilder: (context, index) {
            final photo = photos[index];
            final entry = photosState.transfers.entryOf(photo.id);

            return SizedBox.square(
              dimension: height,
              child: OcptOnSetPhotoTile(
                hasCaption: false,
                photo: (
                  id: photo.id,
                  caption: photo.label,
                  thumbnailPath: ocptAssetLocalPathOf(state.projectFilePath, photo.thumbnailPath),
                  transfer: entry.state,
                  deviceName: entry.deviceName,
                ),
                onTapped: (photoId) => bloc.add(OcptOnSetPhotoViewerOpenedEvent(photoId: photoId)),
              ),
            );
          },
        ),
      ),
    );
  }
}
