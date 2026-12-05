// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/widgets/ocpt_editor_preview_layout.dart';

/// Get where the margin bar of a conflicting passage stands, in logical pixels from the left edge
/// of the document: in the page's left margin, about twelve pixels left of the column the scene
/// numbers take (when [areSceneNumbersVisible]), which itself is left of the action text. All of
/// it scales with the [zoom] factor, and with the compact layout scale of the fluid surface
/// ([isCompactFluid]); the bar never goes left of the edge.
double ocptConflictBarLeft({
  required OcptPageSetup pageSetup,
  required double zoom,
  required bool areSceneNumbersVisible,
  required bool isCompactFluid,
}) {
  final layout = OcptEditorPreviewLayout(metrics: pageSetup.toMetrics(), zoom: zoom);
  final scale = isCompactFluid ? OcptEditorPreviewLayout.compactLayoutScale : 1.0;
  final numberColumn = areSceneNumbersVisible ? layout.glyphWidth * 4 : 0.0;
  final left = layout.indentOf(layout.metrics.action) * scale - numberColumn - 12 * zoom;

  return left < 0 ? 0 : left;
}
