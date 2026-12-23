// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_central_gesture.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';

/// What the shot area says while no shot is being shot on the day: so, and the two ways out.
///
/// The one that shoots the first shot left (the filled button, `Shoot 2/1`) is offered to the roles
/// that designate the shot being shot, and only while a shot is left to shoot and the mode is not
/// a read-only preview; the other opens what the day still holds, which the wide layout already
/// shows in its left column, so it is absent there.
class OcptOnSetNoCurrentShot extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Whether the area is the centre of the wide layout, which holds the list of the day itself.
  final bool isWide;

  /// Class constructor
  const OcptOnSetNoCurrentShot({super.key, required this.state, required this.isWide});

  /// Build the title and the buttons, centred.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final toShoot = state.isReadOnly || !ocptOnSetRoleDesignates(state.role)
        ? null
        : state.firstShotToShoot;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: metrics.gap,
              children: [
                Padding(
                  // Room between the title and the first button, which would otherwise touch it.
                  padding: const EdgeInsets.only(bottom: 20),
                  child: Text(
                    tr.onSetNoCurrentShot,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                if (toShoot != null)
                  FilledButton(
                    key: const ValueKey('on-set-shoot-first-left'),
                    style: ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context)),
                    onPressed: () => context.read<OcptOnSetShotBloc>().add(
                      OcptOnSetShotDesignatedEvent(shotId: toShoot.id),
                    ),
                    child: Text(
                      tr.onSetShootGesture(ocptShotCodeLabelOf(tr, toShoot)),
                      textAlign: TextAlign.center,
                    ),
                  ),
                if (!isWide)
                  OutlinedButton(
                    key: const ValueKey('on-set-pick-another-shot'),
                    style: ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context)),
                    onPressed: () => context.read<OcptOnSetBloc>().add(
                      const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.nextUp),
                    ),
                    child: Text(tr.onSetPickAnotherShot, textAlign: TextAlign.center),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
