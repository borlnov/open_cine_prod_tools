// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_tab.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_help_cast_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_help_lists_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_help_role_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_help_unavailable_drawing.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_fixed_text.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_page.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_resources_labels.dart';

/// Tell whether the help of the resources mode may open by itself: not under a read-only preview
/// ([isReadOnly]), and not when the mode was reached by a request to reveal a record
/// ([hasRevealRequest]), which has a place to go to. The help is then left for the next opening of
/// the mode, and stays reachable from the menu.
bool ocptResourcesCanOpenHelp({required bool isReadOnly, required bool hasRevealRequest}) =>
    !isReadOnly && !hasRevealRequest;

/// The drawing of a page: [child] at a fixed text size, away from the frame's edges.
class _Framed extends StatelessWidget {
  /// The drawing.
  final Widget child;

  /// Class constructor
  const _Framed({required this.child});

  /// Build the drawing under a text scaler that does not scale, with an inner margin.
  @override
  Widget build(BuildContext context) => OcptModeHelpFixedText(
    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), child: child),
  );
}

/// Make the four pages of the help of the resources mode: the four lists, the roles that come from
/// the screenplay, choosing an actor among the candidates, and the unavailabilities.
///
/// [context] is the context of the dialog. [isCompact] tells whether the mode is laid out
/// compactly, where the lists are in a panel closed at first.
List<OcptModeHelpPage> ocptResourcesHelpPagesOf(BuildContext context, {required bool isCompact}) {
  final tr = Tr.of(context);

  return [
    OcptModeHelpPage(
      drawing: _Framed(child: OcptResourcesHelpListsDrawing(isCompact: isCompact)),
      title: tr.resourcesHelpListsTitle,
      body: isCompact
          ? tr.resourcesHelpListsCompactBody
          : tr.resourcesHelpListsBody(
              ocptResourcesTabLabel(tr, OcptResourcesTab.people),
              ocptResourcesTabLabel(tr, OcptResourcesTab.roles),
              ocptResourcesTabLabel(tr, OcptResourcesTab.locations),
              ocptResourcesTabLabel(tr, OcptResourcesTab.elements),
            ),
    ),
    OcptModeHelpPage(
      drawing: const _Framed(child: OcptResourcesHelpRoleDrawing()),
      title: tr.resourcesHelpRolesTitle,
      body: tr.resourcesHelpRolesBody(ocptResourcesTabLabel(tr, OcptResourcesTab.roles)),
    ),
    OcptModeHelpPage(
      drawing: const _Framed(child: OcptResourcesHelpCastDrawing()),
      title: tr.resourcesHelpCastTitle,
      body: tr.resourcesHelpCastBody(
        tr.resourcesRoleCandidatesCardTitle,
        tr.resourcesRoleCandidateStatusRetained,
      ),
    ),
    OcptModeHelpPage(
      drawing: const _Framed(child: OcptResourcesHelpUnavailableDrawing()),
      title: tr.resourcesHelpUnavailableTitle,
      body: tr.resourcesHelpUnavailableBody(tr.resourcesAddUnavailabilityAction),
    ),
  ];
}
