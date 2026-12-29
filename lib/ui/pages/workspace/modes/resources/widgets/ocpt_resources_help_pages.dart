// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_tab.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_help_cast_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_help_files_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_help_lists_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_help_returns_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_help_role_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_help_unavailable_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_framed.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_page.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_resources_labels.dart';

/// Tell whether the help of the resources mode may open by itself: not under a read-only preview
/// ([isReadOnly]), and not when the mode was reached by a request to reveal a record
/// ([hasRevealRequest]), which has a place to go to. The help is then left for the next opening of
/// the mode, and stays reachable from the menu.
bool ocptResourcesCanOpenHelp({required bool isReadOnly, required bool hasRevealRequest}) =>
    !isReadOnly && !hasRevealRequest;

/// Make the six pages of the help of the resources mode: the four lists, the roles that come from
/// the screenplay, choosing an actor among the candidates, the unavailabilities, the gear to give
/// back, and the photos and documents.
///
/// [context] is the context of the dialog, whose width is the one of the window: it says whether
/// the mode is laid out compactly, where the lists are in a panel closed at first, or on a phone,
/// which opens on them.
List<OcptModeHelpPage> ocptResourcesHelpPagesOf(BuildContext context) {
  final tr = Tr.of(context);
  final width = MediaQuery.sizeOf(context).width;
  final isPhone = ocptIsPhoneWidth(width);
  // A phone opens on the lists: the drawing with the button leading to them is the tablet's.
  final isCompact = ocptIsCompactWidth(width) && !isPhone;

  return [
    OcptModeHelpPage(
      drawing: OcptModeHelpFramed(child: OcptResourcesHelpListsDrawing(isCompact: isCompact)),
      title: tr.resourcesHelpListsTitle,
      body: isPhone
          ? tr.resourcesHelpListsPhoneBody
          : isCompact
          ? tr.resourcesHelpListsCompactBody
          : tr.resourcesHelpListsBody(
              ocptResourcesTabLabel(tr, OcptResourcesTab.people),
              ocptResourcesTabLabel(tr, OcptResourcesTab.roles),
              ocptResourcesTabLabel(tr, OcptResourcesTab.locations),
              ocptResourcesTabLabel(tr, OcptResourcesTab.elements),
            ),
    ),
    OcptModeHelpPage(
      drawing: const OcptModeHelpFramed(child: OcptResourcesHelpRoleDrawing()),
      title: tr.resourcesHelpRolesTitle,
      body: tr.resourcesHelpRolesBody(ocptResourcesTabLabel(tr, OcptResourcesTab.roles)),
    ),
    OcptModeHelpPage(
      drawing: const OcptModeHelpFramed(child: OcptResourcesHelpCastDrawing()),
      title: tr.resourcesHelpCastTitle,
      body: tr.resourcesHelpCastBody(
        ocptResourcesTabLabel(tr, OcptResourcesTab.people),
        tr.resourcesRoleCandidatesCardTitle,
        tr.resourcesRoleCandidateStatusRetained,
      ),
    ),
    OcptModeHelpPage(
      drawing: const OcptModeHelpFramed(child: OcptResourcesHelpUnavailableDrawing()),
      title: tr.resourcesHelpUnavailableTitle,
      body: tr.resourcesHelpUnavailableBody(tr.resourcesAddUnavailabilityAction),
    ),
    OcptModeHelpPage(
      drawing: const OcptModeHelpFramed(child: OcptResourcesHelpReturnsDrawing()),
      title: tr.resourcesHelpReturnsTitle,
      body: tr.resourcesHelpReturnsBody(
        tr.resourcesElementReturnDateLabel,
        ocptResourcesTabLabel(tr, OcptResourcesTab.elements),
      ),
    ),
    OcptModeHelpPage(
      drawing: const OcptModeHelpFramed(child: OcptResourcesHelpFilesDrawing()),
      title: tr.resourcesHelpFilesTitle,
      body: tr.resourcesHelpFilesBody(tr.documentFileDownloadAction, tr.documentFileOpenAction),
    ),
  ];
}
