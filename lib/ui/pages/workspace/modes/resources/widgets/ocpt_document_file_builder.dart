// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_file_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_document_files_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_document_files_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_document_files_state.dart';

/// What the file of a document is, and what may be asked of it.
typedef OcptDocumentFile = ({
  OcptDocumentFileState? state,
  bool hasOpenFailed,
  VoidCallback? onDownload,
  void Function(Rect? sharePositionOrigin)? onOpen,
});

/// The link between the [OcptDocumentFilesBloc] of a mode and a widget showing one [asset]: it
/// hands [builder] where the file stands, and rebuilds it when that moves. Where no such bloc is
/// provided, nothing is known and nothing may be asked.
class OcptDocumentFileBuilder extends StatelessWidget {
  /// The document shown.
  final OcptAssetRef asset;

  /// Build the widget showing the document.
  final Widget Function(BuildContext context, OcptDocumentFile file) builder;

  /// Class constructor
  const OcptDocumentFileBuilder({super.key, required this.asset, required this.builder});

  /// Build the document file builder as a [BlocBuilder].
  @override
  Widget build(BuildContext context) {
    final bloc = context.read<OcptDocumentFilesBloc?>();
    if (bloc == null) {
      return builder(context, (state: null, hasOpenFailed: false, onDownload: null, onOpen: null));
    }

    return BlocBuilder<OcptDocumentFilesBloc, OcptDocumentFilesState>(
      bloc: bloc,
      builder: (context, state) => builder(context, (
        state: state.fileStateOf(asset.id),
        hasOpenFailed: state.failedOpenIds.contains(asset.id),
        onDownload: () => bloc.add(OcptDocumentFileDownloadRequestedEvent(assetId: asset.id)),
        onOpen: (origin) =>
            bloc.add(OcptDocumentFileOpenRequestedEvent(asset: asset, sharePositionOrigin: origin)),
      )),
    );
  }
}
