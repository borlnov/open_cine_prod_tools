// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_asset_file_line.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_document_file_builder.dart';

/// The [OcptAssetFileLine] of a saved document, with where its file stands and the controls
/// downloading and opening it, which the mode's document files bloc answers.
class OcptDocumentFileLine extends StatelessWidget {
  /// The document.
  final OcptAssetRef asset;

  /// Called when the remove control is clicked, or null while the sheet may not be written to.
  final VoidCallback? onRemoved;

  /// Class constructor
  const OcptDocumentFileLine({super.key, required this.asset, required this.onRemoved});

  /// Build the document file line as an [OcptDocumentFileBuilder].
  @override
  Widget build(BuildContext context) => OcptDocumentFileBuilder(
    asset: asset,
    builder: (context, file) => OcptAssetFileLine(
      asset: asset,
      onRemoved: onRemoved,
      fileState: file.state,
      hasOpenFailed: file.hasOpenFailed,
      onDownload: file.onDownload,
      onOpen: file.onOpen,
    ),
  );
}
