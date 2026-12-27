// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_page.dart';
import 'package:open_cine_prod_tools/models/ocpt_storyboard_panel.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_storyboard_aspect_ratio.dart';

/// Get the panels of [shots] as the pages of a storyboard read in full, in the order of the shots
/// then of their panels in [panelsByShotId]. A panel without image gives no page, yet counts in the
/// rank and the total of the others.
List<OcptStoryboardPage> ocptStoryboardPagesOf({
  required List<OcptShot> shots,
  required Map<String, List<OcptStoryboardPanel>> panelsByShotId,
}) => [
  for (final shot in shots)
    for (final (index, panel) in (panelsByShotId[shot.id] ?? const []).indexed)
      if (panel.imagePath != null)
        OcptStoryboardPage(
          shotId: shot.id,
          shotCode: shot.code,
          rank: index + 1,
          total: panelsByShotId[shot.id]!.length,
          aspectRatio: ocptAspectRatioOf(shot.recordingFormat),
          panel: panel,
        ),
];
