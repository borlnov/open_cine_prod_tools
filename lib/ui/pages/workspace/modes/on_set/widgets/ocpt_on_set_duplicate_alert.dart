// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_new_shot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_shot_code.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_check_reason.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_show_notice.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

/// The banner warning, at the top of the body, that another device added a shot to the sequence
/// this device just added one to: a sentence and two buttons, one keeping both shots and one
/// deleting this device's own.
///
/// An alert and never a merge: nothing says the two gestures aimed at one shot.
class OcptOnSetDuplicateBanner extends StatelessWidget {
  /// The sentence of the banner.
  final String message;

  /// Called to keep both shots.
  final VoidCallback onKeepBothRequested;

  /// Called to ask for the deletion of this device's own shot, or null to withhold the button.
  final VoidCallback? onDeleteMineRequested;

  /// Class constructor
  const OcptOnSetDuplicateBanner({
    super.key,
    required this.message,
    required this.onKeepBothRequested,
    required this.onDeleteMineRequested,
  });

  /// Build the banner as an amber [Container].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final color = ocptWarningColor(context);
    final style = ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context));

    return Container(
      margin: EdgeInsets.fromLTRB(12, metrics.gap, 12, 0),
      padding: EdgeInsets.all(metrics.gap),
      decoration: BoxDecoration(
        color: color.withValues(alpha: ocptSelectedStateAlpha),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: metrics.gap,
        children: [
          Row(
            spacing: 8,
            children: [
              Icon(Icons.warning_amber_rounded, color: color),
              Expanded(
                child: Text(message, style: theme.textTheme.bodyMedium?.copyWith(color: color)),
              ),
            ],
          ),
          Row(
            spacing: metrics.gap,
            children: [
              Expanded(
                child: OutlinedButton(
                  style: style,
                  onPressed: onKeepBothRequested,
                  child: Text(tr.onSetDuplicateKeepBoth, maxLines: 1),
                ),
              ),
              if (onDeleteMineRequested != null)
                Expanded(
                  child: OutlinedButton(
                    style: style,
                    onPressed: onDeleteMineRequested,
                    child: Text(tr.onSetDuplicateDeleteMine, maxLines: 1),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The host of [OcptOnSetDuplicateBanner]: it decides, from the new shot view and the shot lists,
/// whether a shot of another device came right after this device's own, and asks
/// `OcptConfirmDialog` before this device's shot is deleted.
class OcptOnSetDuplicateAlert extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetDuplicateAlert({super.key, required this.state});

  /// Build the alert as a [BlocBuilder] over the new shot view: the banner, or nothing.
  @override
  Widget build(BuildContext context) => BlocBuilder<OcptOnSetNewShotBloc, OcptOnSetNewShotState>(
    builder: (context, newShotState) {
      final plan = state.plan;
      final found = plan == null
          ? null
          : ocptOnSetArrivalAfterOwn(
              arrivals: newShotState.arrivals,
              creations: newShotState.ownCreations,
              sceneIdOf: (shotId) => plan.shotsById[shotId]?.sceneId,
              isOwnLive: (shotId) =>
                  plan.shotsById[shotId]?.checkReason == OcptShotCheckReason.addedOnSet,
              isArrivalLive: plan.shotsById.containsKey,
              dismissedShotIds: newShotState.dismissedShotIds,
            );
      final other = found == null ? null : plan?.shotsById[found.arrival.shotId];
      final own = found == null ? null : plan?.shotsById[found.ownShotId];
      if (found == null || other == null || own == null) {
        return const SizedBox.shrink();
      }

      final tr = Tr.of(context);
      final bloc = context.read<OcptOnSetNewShotBloc>();
      final name = newShotState.deviceNames[found.arrival.deviceId] ?? tr.onSetAnotherDevice;

      return OcptOnSetDuplicateBanner(
        message: tr.onSetDuplicateBanner(
          name,
          ocptShotSceneNumberOf(other),
          ocptShotCodeLabelOf(tr, other),
        ),
        onKeepBothRequested: () =>
            bloc.add(OcptOnSetNewShotDuplicateKeptEvent(shotId: found.arrival.shotId)),
        onDeleteMineRequested: state.isReadOnly
            ? null
            : () => _requestDeletion(context, own.id, ocptShotCodeLabelOf(tr, own), name, other.id),
      );
    },
  );

  /// Ask `OcptConfirmDialog` whether the shot this device added really is to be deleted, then tell
  /// the new shot bloc. A shot that already has takes is never deleted: a notice says why instead.
  Future<void> _requestDeletion(
    BuildContext context,
    String ownShotId,
    String ownCode,
    String name,
    String keptShotId,
  ) async {
    final tr = Tr.of(context);
    final bloc = context.read<OcptOnSetNewShotBloc>();
    final takeCount = state.takesOf(ownShotId).length;
    if (takeCount > 0) {
      ocptShowNotice(context, tr.shotListDeleteRefusedNotice(takeCount, ownCode), isError: true);
      return;
    }

    final confirmed = await OcptConfirmDialog.show(
      context,
      title: tr.onSetDuplicateDeleteTitle(ownCode),
      message: tr.onSetDuplicateDeleteMessage(name),
      cancelLabel: tr.onSetCancelAction,
      confirmLabel: tr.onSetDuplicateDeleteConfirm,
    );
    if (confirmed != true) {
      return;
    }

    bloc.add(OcptOnSetNewShotOwnDeletedEvent(ownShotId: ownShotId, keptShotId: keptShotId));
  }
}
