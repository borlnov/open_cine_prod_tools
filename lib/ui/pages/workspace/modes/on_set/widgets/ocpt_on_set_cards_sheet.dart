// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card_state.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_list_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_footer.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_card_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The sheet listing the physical cards of one kind of device: a segment to switch between the
/// pictures and the sounds, one row per card saying where it stands, and the button declaring a
/// card.
///
/// A row that asks for something wears a triangle, red when its reel is to be offloaded and amber
/// when it has a single copy; nothing is ever marked green. Read only (the alert's list, the
/// production body, a preview), no row opens and nothing is added.
class OcptOnSetCardsSheet extends StatelessWidget {
  /// The kind of device whose cards are listed.
  final OcptRecordingDeviceKind segment;

  /// The cards of [segment], in the order the list shows them.
  final List<OcptMediaCardState> states;

  /// The date of the day followed, to say which day a reel is from, or null.
  final DateTime? currentDate;

  /// The date of each shooting day, by the day's id.
  final Map<String, DateTime> dayDates;

  /// The ids of the cards still in their device that are to be offloaded all the same.
  final Set<String> alertingCardIds;

  /// The line saying a card just left its device before it was offloaded, or null.
  final String? departureText;

  /// Called with the kind of the segment chosen.
  final ValueChanged<OcptRecordingDeviceKind> onSegmentSelected;

  /// Called with the id of the card to open, or null to withhold it.
  final ValueChanged<String>? onCardOpened;

  /// Called to declare a card, or null to withhold the button.
  final VoidCallback? onAddRequested;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetCardsSheet({
    super.key,
    required this.segment,
    required this.states,
    required this.currentDate,
    required this.dayDates,
    required this.departureText,
    this.alertingCardIds = const {},
    required this.onSegmentSelected,
    required this.onCardOpened,
    required this.onAddRequested,
    required this.onClosed,
  });

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    // The cards to offload come first, with the ones still in their device that ring the alert,
    // then the single copies: what asks for something stays above what does not.
    final shown = [...states.where(_isToOffload), ...states.where((state) => !_isToOffload(state))];
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);
    final departureText = this.departureText;

    return Column(
      children: [
        OcptOnSetSheetHeader(title: tr.onSetCardsTitle, onClosed: onClosed),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            spacing: metrics.gap,
            children: [
              for (final kind in OcptRecordingDeviceKind.values)
                Expanded(
                  child: OutlinedButton(
                    style: kind == segment ? ocptOnSetSelectedButtonStyle(theme.colorScheme) : null,
                    onPressed: () => onSegmentSelected(kind),
                    child: Text(
                      kind == OcptRecordingDeviceKind.camera
                          ? tr.onSetCardsSegmentPicture
                          : tr.onSetCardsSegmentSound,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (departureText != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              departureText,
              style: theme.textTheme.bodyMedium?.copyWith(color: ocptWarningColor(context)),
            ),
          ),
        Expanded(
          child: states.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    tr.onSetCardsEmpty,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, index) {
                    final state = shown[index];
                    final open = onCardOpened;

                    return OcptOnSetListRow(
                      leading: switch (state.status) {
                        OcptMediaCardStatus.toOffload => Icon(
                          Icons.warning_amber_rounded,
                          color: theme.colorScheme.error,
                        ),
                        OcptMediaCardStatus.singleCopy => Icon(
                          Icons.warning_amber_rounded,
                          color: ocptWarningColor(context),
                        ),
                        OcptMediaCardStatus.inDevice when alertingCardIds.contains(state.card.id) =>
                          Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error),
                        OcptMediaCardStatus.inDevice || OcptMediaCardStatus.reusable => null,
                      },
                      title: Text(
                        state.card.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: typography.mediumLabel,
                      ),
                      subtitle: Text(
                        ocptOnSetCardStateLineOf(
                          tr,
                          state,
                          currentDate: currentDate,
                          dayDates: dayDates,
                          isAlerting: alertingCardIds.contains(state.card.id),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: open == null ? null : const Icon(Icons.chevron_right),
                      onTap: open == null ? null : () => open(state.card.id),
                    );
                  },
                ),
        ),
        if (onAddRequested != null)
          OcptOnSetSheetFooter(
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: ocptOnSetLargeButtonStyle(metrics, typography),
                onPressed: onAddRequested,
                child: Text(tr.onSetCardsAdd),
              ),
            ),
          ),
      ],
    );
  }

  /// Tell whether the card of [state] is to be offloaded, or rings the alert of the offload.
  bool _isToOffload(OcptMediaCardState state) =>
      state.status == OcptMediaCardStatus.toOffload || alertingCardIds.contains(state.card.id);
}
