// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_asset_ref.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_file_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_asset_file_line.dart';

/// The drawing of the help page on photos and documents: a release still to download and a permit
/// that can be opened.
class OcptResourcesHelpFilesDrawing extends StatelessWidget {
  /// Class constructor
  const OcptResourcesHelpFilesDrawing({super.key});

  /// Build the two document lines.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        OcptAssetFileLine(
          asset: _sample(id: "help-release", label: tr.resourcesHelpSampleRelease),
          onRemoved: null,
          fileState: OcptDocumentFileState.elsewhere,
          onDownload: () {},
        ),
        const SizedBox(height: 8),
        OcptAssetFileLine(
          asset: _sample(id: "help-permit", label: tr.resourcesHelpSamplePermit),
          onRemoved: null,
          fileState: OcptDocumentFileState.onDevice,
          onOpen: (_) {},
        ),
      ],
    );
  }

  /// Get a document of the drawing, which names a file of the project.
  OcptAssetRef _sample({required String id, required String label}) => OcptAssetRef(
    id: id,
    kind: OcptAssetKind.document,
    path: "assets/$id/sample.pdf",
    localPath: "assets/$id/sample.pdf",
    label: label,
    addedAt: DateTime(2026, 3, 12),
    personId: null,
    locationId: null,
    elementId: null,
    validFrom: null,
    validUntil: null,
  );
}
