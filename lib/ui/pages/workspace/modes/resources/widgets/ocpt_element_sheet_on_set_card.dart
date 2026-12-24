// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_camera_body_use.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_sheet_card.dart';

/// The separator of the labels of one line of the card.
const String _labelSeparator = ", ";

/// "On set": what a camera body has done during the shoot, read out from what the on-set mode
/// recorded. There is nothing to change here.
class OcptElementSheetOnSetCard extends StatelessWidget {
  /// What the element has done as the body of a camera.
  final OcptCameraBodyUse use;

  /// Class constructor
  const OcptElementSheetOnSetCard({super.key, required this.use});

  /// Build the card as an [OcptResourcesSheetCard].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);

    return OcptResourcesSheetCard(
      title: tr.resourcesElementOnSetCardTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (use.cameraLabels.isNotEmpty)
            Text(
              tr.resourcesElementInService(use.cameraLabels.join(_labelSeparator)),
              style: theme.textTheme.bodySmall,
            ),
          if (use.reelLabels.isNotEmpty)
            Text(
              tr.resourcesElementReels(use.reelLabels.join(_labelSeparator)),
              style: theme.textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}
