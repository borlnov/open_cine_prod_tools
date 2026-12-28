// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_photo_files_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_photo_files_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_photo_files_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_photo_files_builder.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_photo_viewer.dart';

/// A photo of a person, a location or an element read full screen.
///
/// When the image is not on this device yet, it asks for it, that one alone, and shows the
/// thumbnail meanwhile, with a sentence saying why when the image does not come. It only reads:
/// the photo is replaced or removed from its sheet. It closes when the photo leaves the project
/// while it is read, here or from another device.
class OcptPhotoViewerDialog extends StatefulWidget {
  /// The photo shown.
  final OcptAssetRef photo;

  /// What the viewer titles it with.
  final String caption;

  /// Class constructor
  const OcptPhotoViewerDialog({super.key, required this.photo, required this.caption});

  /// Create the state of the dialog, which asks for the image once.
  @override
  State<OcptPhotoViewerDialog> createState() => _OcptPhotoViewerDialogState();

  /// Show [photo] full screen under [caption].
  static Future<void> show(
    BuildContext context, {
    required OcptAssetRef photo,
    required String caption,
  }) {
    final bloc = context.read<OcptPhotoFilesBloc?>();
    final dialog = OcptPhotoViewerDialog(photo: photo, caption: caption);

    return showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog.fullscreen(
        child: SafeArea(
          child: bloc == null ? dialog : BlocProvider.value(value: bloc, child: dialog),
        ),
      ),
    );
  }
}

/// The state of [OcptPhotoViewerDialog].
class _OcptPhotoViewerDialogState extends State<OcptPhotoViewerDialog> {
  /// The bloc told that the photo is read, or null without one.
  OcptPhotoFilesBloc? _bloc;

  /// What stands for this viewer in the watch on its photo.
  final Object _viewer = Object();

  /// Ask for the image when the app owns it and it is not here.
  @override
  void initState() {
    super.initState();
    final photo = widget.photo;
    final bloc = context.read<OcptPhotoFilesBloc?>();
    _bloc = bloc;
    bloc?.add(OcptPhotoViewedEvent(assetId: photo.id, viewer: _viewer));
    if (ocptIsOwnedAssetPath(photo.path) && !File(photo.localPath).existsSync()) {
      bloc?.add(OcptPhotoImageRequestedEvent(assetId: photo.id));
    }
  }

  /// Build the viewer on where the files stand.
  @override
  Widget build(BuildContext context) {
    final viewer = OcptPhotoFilesBuilder(
      builder: (context, files) => OcptPhotoViewer(
        imagePath: widget.photo.localPath,
        caption: widget.caption,
        waiting: _waitingOf(context, files),
        onClosed: _close,
      ),
    );
    final bloc = context.read<OcptPhotoFilesBloc?>();

    return bloc == null
        ? viewer
        : BlocListener<OcptPhotoFilesBloc, OcptPhotoFilesState>(
            bloc: bloc,
            listenWhen: (previous, current) =>
                !previous.removedIds.contains(widget.photo.id) &&
                current.removedIds.contains(widget.photo.id),
            listener: (context, files) => _close(),
            child: viewer,
          );
  }

  /// Close the viewer, and nothing else: its route may be closing already, or lie under another.
  void _close() {
    if (ModalRoute.of(context)?.isCurrent ?? false) {
      globalGetIt().get<OcptRouterManager>().pop();
    }
  }

  /// Get what is shown while the image is not on this device, or null when it is, or when there
  /// is no thumbnail to show and nothing that could bring the photo.
  OcptPhotoViewerWaiting? _waitingOf(BuildContext context, OcptPhotoFilesState files) {
    final photo = widget.photo;
    final thumbnailPath = photo.thumbnailLocalPath;
    if (File(photo.localPath).existsSync() || thumbnailPath.isEmpty) {
      return null;
    }

    final tr = Tr.of(context);
    final failure = files.failures[photo.id];
    final isInProgress =
        files.requestedIds.contains(photo.id) ||
        (failure == null && context.read<OcptPhotoFilesBloc?>() != null);
    // With nothing of the photo here, it is only told missing when nothing could bring it.
    final canBeBrought = isInProgress || (failure != null && failure != OcptBlobStatus.unsupported);
    if (!canBeBrought && !File(thumbnailPath).existsSync()) {
      return null;
    }
    final message = isInProgress
        ? tr.onSetPhotoDownloading
        : switch (failure) {
            OcptBlobStatus.unknownBlob => tr.onSetPhotoImageNotOnRelay,
            OcptBlobStatus.unreachable || OcptBlobStatus.rejected => tr.photoViewerUnreachable,
            OcptBlobStatus.notWritten => tr.fileNotWrittenOnDevice,
            _ => tr.photoViewerNotOnDevice,
          };

    return (
      thumbnailPath: thumbnailPath,
      message: message,
      isInProgress: isInProgress,
      isBlurred: isInProgress,
    );
  }

  /// End the watch on the photo.
  @override
  void dispose() {
    final bloc = _bloc;
    if (bloc != null && !bloc.isClosed) {
      bloc.add(OcptPhotoViewClosedEvent(viewer: _viewer));
    }
    super.dispose();
  }
}
