// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_role_sheet_header.dart';

/// The drawing of the help page on the roles: the header of the sheet of a role that comes from the
/// screenplay, whose name is written and not typed.
class OcptResourcesHelpRoleDrawing extends StatelessWidget {
  /// Class constructor
  const OcptResourcesHelpRoleDrawing({super.key});

  /// Build the header of a sample role.
  @override
  Widget build(BuildContext context) => OcptRoleSheetHeader(
    role: OcptRole(
      id: "help-role",
      name: Tr.of(context).resourcesHelpSampleRole,
      personId: null,
      kind: OcptRoleKind.speaking,
      isFromScreenplay: true,
      orphanedName: null,
      castingNotes: "",
      number: 1,
      episodeIds: const [],
    ),
    castMember: null,
    fieldValueOf: (_) => "",
    onFieldChanged: null,
    onKindChanged: null,
    onPersonSheetOpenRequested: (_) {},
  );
}
