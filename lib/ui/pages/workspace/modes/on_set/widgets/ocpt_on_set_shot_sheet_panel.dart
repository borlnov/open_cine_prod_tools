// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_new_shot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_storyboard_aspect_ratio.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_sheet_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_sheet_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_sheet_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_sheet.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';

/// The sheet of the shot the shot sheet view has open: it reads the shot among the shot lists and
/// hands every edit to the view's bloc.
class OcptOnSetShotSheetPanel extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetShotSheetPanel({super.key, required this.state});

  /// Build the panel as a [BlocBuilder] over the shot sheet view.
  @override
  Widget build(BuildContext context) =>
      BlocBuilder<OcptOnSetShotSheetBloc, OcptOnSetShotSheetState>(
        builder: (context, sheetState) {
          final shotId = sheetState.openedShotId;
          final shot = shotId == null ? null : state.plan?.shotsById[shotId];
          if (shot == null) {
            return const SizedBox.shrink();
          }

          final tr = Tr.of(context);
          final bloc = context.read<OcptOnSetShotSheetBloc>();
          final isReadOnly = state.isReadOnly;

          return OcptOnSetShotSheet(
            key: ValueKey(shot.id),
            shot: shot,
            title: tr.shotListInspectorHeaderTitle(ocptShotCodeLabelOf(tr, shot)),
            characters: ocptOnSetKnownCharacters(state.shotLists),
            storyboardPanel: state.storyboardPanelsByShotId[shot.id]?.firstOrNull,
            storyboardAspectRatio: ocptAspectRatioOf(shot.recordingFormat),
            onFieldChanged: isReadOnly
                ? null
                : (field, value) => bloc.add(
                    OcptOnSetShotSheetFieldChangedEvent(
                      shotId: shot.id,
                      field: field,
                      value: value,
                    ),
                  ),
            onMosToggled: isReadOnly
                ? null
                : () => bloc.add(OcptOnSetShotSheetMosToggledEvent(shotId: shot.id)),
            onCharacterToggled: isReadOnly
                ? null
                : (roleId) => bloc.add(
                    OcptOnSetShotSheetCharacterToggledEvent(shotId: shot.id, roleId: roleId),
                  ),
            onKindChanged: isReadOnly
                ? null
                : (kind) =>
                      bloc.add(OcptOnSetShotSheetKindChangedEvent(shotId: shot.id, kind: kind)),
            onCompleted: isReadOnly
                ? null
                : () => bloc.add(OcptOnSetShotSheetCompletedEvent(shotId: shot.id)),
            onClosed: () => bloc.add(const OcptOnSetShotSheetClosedEvent()),
          );
        },
      );
}
