// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_alert_level.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_cards_summary_level.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_cards_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_role_parts.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_card_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The row of the body of a role that notes its own cards (the director of photography, the
/// sound), under the devices: an icon and one phrase saying what the cards of its kind ask of the
/// crew, opening their list. While the crew does not track its cards the row is a dashed one
/// saying so, which opens the option (and nothing at all under a read-only preview).
class OcptOnSetCardsRoleRow extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// The kind of device the role notes the cards of.
  final OcptRecordingDeviceKind kind;

  /// Class constructor
  const OcptOnSetCardsRoleRow({super.key, required this.state, required this.kind});

  /// Build the row of the state of the cards, or the dashed row offering to track them.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    if (!state.tracksMediaOffload) {
      // The option writes: a read-only preview has no row to offer it.
      if (state.isReadOnly) {
        return const SizedBox.shrink();
      }

      return OcptOnSetRoleRow(
        label: tr.onSetCardsOptionOff,
        isDashed: true,
        onPressed: () => context.read<OcptOnSetBloc>().add(
          const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.cardTracking),
        ),
      );
    }

    final summary = state.cardsSummaryOf(kind);
    final theme = Theme.of(context);
    final color = switch (summary.level) {
      OcptMediaCardsSummaryLevel.toOffload => theme.colorScheme.error,
      OcptMediaCardsSummaryLevel.singleCopy => ocptWarningColor(context),
      _ => null,
    };

    return OcptOnSetRoleRow(
      label: ocptOnSetCardsSummaryTextOf(tr, summary),
      leading: color == null ? null : Icon(Icons.warning_amber_rounded, color: color),
      borderColor: color,
      onPressed: () =>
          context.read<OcptOnSetCardsBloc>().add(OcptOnSetCardsOpenedEvent(kind: kind)),
    );
  }
}

/// The alert row of the production body: how many reels are to be offloaded, over every kind of
/// device, opening the list read only. Nothing shows when the cards are not tracked or none is to
/// be offloaded.
class OcptOnSetCardsProductionRow extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetCardsProductionRow({super.key, required this.state});

  /// Build the row, or nothing when there is nothing to offload.
  @override
  Widget build(BuildContext context) {
    final count = state.toOffloadCount();
    if (!state.tracksMediaOffload || count == 0) {
      return const SizedBox.shrink();
    }

    final kind = state.toOffloadCount(kind: OcptRecordingDeviceKind.camera) > 0
        ? OcptRecordingDeviceKind.camera
        : OcptRecordingDeviceKind.soundRecorder;

    return OcptOnSetRoleRow(
      label: Tr.of(context).onSetCardsProductionRow(count),
      onPressed: () => context.read<OcptOnSetCardsBloc>().add(
        OcptOnSetCardsOpenedEvent(kind: kind, isReadOnly: true),
      ),
    );
  }
}

/// The alert about the offload of the cards, first row of the body of the script supervisor and of
/// the director: a triangle and one sentence, red for a card of a day before and amber for the
/// cards to offload before leaving, opening the list read only. Nothing shows when there is no
/// alert.
class OcptOnSetCardAlertRow extends StatelessWidget {
  /// The mode's state.
  final OcptOnSetState state;

  /// Class constructor
  const OcptOnSetCardAlertRow({super.key, required this.state});

  /// Build the row, or nothing when there is no alert.
  @override
  Widget build(BuildContext context) {
    final alert = state.mediaCardAlert;
    if (alert == null) {
      return const SizedBox.shrink();
    }

    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final color = alert.level == OcptMediaCardAlertLevel.earlierDay
        ? Theme.of(context).colorScheme.error
        : ocptWarningColor(context);
    final text = ocptOnSetCardAlertTextOf(
      tr,
      alert,
      currentDate: state.followedDate,
      dayDates: state.dayDates,
    );
    final kind =
        state.media.deviceOf(alert.reels.first.deviceId)?.kind ?? OcptRecordingDeviceKind.camera;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: SizedBox(
        height: metrics.medium,
        child: OutlinedButton(
          onPressed: () => context.read<OcptOnSetCardsBloc>().add(
            OcptOnSetCardsOpenedEvent(kind: kind, isReadOnly: true),
          ),
          child: Row(
            spacing: metrics.gap,
            children: [
              Icon(Icons.warning_amber_rounded, color: color),
              Expanded(child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis)),
              const Icon(Icons.chevron_right, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
