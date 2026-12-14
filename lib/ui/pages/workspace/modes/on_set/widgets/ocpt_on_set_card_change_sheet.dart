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
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_reel_stepper.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_card_labels.dart';

/// The full-height sheet changing the card of a device: the question, the cards it can take with
/// why each can or cannot, a folded row holding the others, the choice to declare a new card or to
/// follow none, then the reel the device shoots on from now.
///
/// A card whose reel is not backed up twice asks, once chosen, whether it was formatted or went
/// back in with its files; a card put back with its files carries on its own reel, so the stepper
/// of the new one is hidden. The choice of a card that is not safe to reuse is confirmed by the
/// caller before it reaches [onCardChosen].
class OcptOnSetCardChangeSheet extends StatefulWidget {
  /// The short name of the device.
  final String deviceLabel;

  /// The kind of the device.
  final OcptRecordingDeviceKind kind;

  /// The cards the device can take, each with the reason it can.
  final List<OcptMediaCardState> reusable;

  /// The other cards of the kind, shown with the reason they are not offered first.
  final List<OcptMediaCardState> others;

  /// The id of the card chosen, or null.
  final String? chosenCardId;

  /// Whether no card at all was chosen.
  final bool isNoCardChosen;

  /// Whether the card chosen went back in not formatted.
  final bool isNotFormatted;

  /// Whether the folded row of the other cards is unfolded.
  final bool isOthersOpen;

  /// The label of the reel proposed for the device from now.
  final String proposedReelLabel;

  /// The number the first file of the reel carries.
  final String firstClipNumber;

  /// The date of the day followed, or null.
  final DateTime? currentDate;

  /// The date of each shooting day, by the day's id.
  final Map<String, DateTime> dayDates;

  /// Called with the card the person picked.
  final ValueChanged<OcptMediaCardState> onCardChosen;

  /// Called when no card is chosen.
  final VoidCallback onNoCardChosen;

  /// Called with whether the card went back in not formatted.
  final ValueChanged<bool> onNotFormattedSet;

  /// Called to unfold or fold the other cards.
  final VoidCallback onOthersToggled;

  /// Called to declare a new card.
  final VoidCallback onNewCardRequested;

  /// Called with the label of the reel the device shoots on.
  final ValueChanged<String> onConfirmed;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetCardChangeSheet({
    super.key,
    required this.deviceLabel,
    required this.kind,
    required this.reusable,
    required this.others,
    required this.chosenCardId,
    required this.isNoCardChosen,
    required this.isNotFormatted,
    required this.isOthersOpen,
    required this.proposedReelLabel,
    required this.firstClipNumber,
    required this.currentDate,
    required this.dayDates,
    required this.onCardChosen,
    required this.onNoCardChosen,
    required this.onNotFormattedSet,
    required this.onOthersToggled,
    required this.onNewCardRequested,
    required this.onConfirmed,
    required this.onClosed,
  });

  /// Create the state holding the label of the reel.
  @override
  State<OcptOnSetCardChangeSheet> createState() => _OcptOnSetCardChangeSheetState();
}

/// The state of [OcptOnSetCardChangeSheet]: the label of the reel being corrected.
class _OcptOnSetCardChangeSheetState extends State<OcptOnSetCardChangeSheet> {
  /// The label of the reel the device shoots on, once corrected, or null while it is the proposed
  /// one.
  String? _label;

  /// Get the card chosen among the ones listed, or null.
  OcptMediaCardState? get _chosen {
    final id = widget.chosenCardId;

    return [...widget.reusable, ...widget.others].where((state) => state.card.id == id).firstOrNull;
  }

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);
    final isRecorder = widget.kind == OcptRecordingDeviceKind.soundRecorder;
    final chosen = _chosen;
    final needsFormatChoice =
        chosen != null &&
        (chosen.status == OcptMediaCardStatus.toOffload ||
            chosen.status == OcptMediaCardStatus.singleCopy);
    final deviceName = isRecorder ? widget.deviceLabel : tr.onSetCameraName(widget.deviceLabel);
    final isChosen = chosen != null || widget.isNoCardChosen;
    final hidesStepper = needsFormatChoice && widget.isNotFormatted;
    final reel = chosen?.reel;

    return Column(
      children: [
        OcptOnSetSheetHeader(
          title: tr.onSetCardsChangeTitle(deviceName),
          onClosed: widget.onClosed,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(0, 0, 0, 16),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  isRecorder
                      ? tr.onSetCardsChangeQuestionRecorder(widget.deviceLabel)
                      : tr.onSetCardsChangeQuestionCamera(widget.deviceLabel),
                  style: theme.textTheme.titleMedium,
                ),
              ),
              for (final state in widget.reusable)
                _OcptOnSetCardChoiceRow(
                  state: state,
                  isChoosable: true,
                  isSelected: state.card.id == widget.chosenCardId,
                  currentDate: widget.currentDate,
                  dayDates: widget.dayDates,
                  onChosen: widget.onCardChosen,
                ),
              if (widget.others.isNotEmpty)
                SizedBox(
                  height: metrics.medium,
                  child: ListTile(
                    title: Text(tr.onSetCardsOthers(widget.others.length)),
                    trailing: Icon(widget.isOthersOpen ? Icons.expand_less : Icons.expand_more),
                    onTap: widget.onOthersToggled,
                  ),
                ),
              if (widget.isOthersOpen)
                for (final state in widget.others)
                  _OcptOnSetCardChoiceRow(
                    state: state,
                    isChoosable: state.status != OcptMediaCardStatus.inDevice,
                    isSelected: state.card.id == widget.chosenCardId,
                    currentDate: widget.currentDate,
                    dayDates: widget.dayDates,
                    onChosen: widget.onCardChosen,
                  ),
              SizedBox(
                height: metrics.medium,
                child: ListTile(
                  leading: const Icon(Icons.add),
                  title: Text(tr.onSetCardsNewCard),
                  onTap: widget.onNewCardRequested,
                ),
              ),
              SizedBox(
                height: metrics.medium,
                child: ListTile(
                  leading: Icon(
                    widget.isNoCardChosen
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                  ),
                  title: Text(tr.onSetCardsNoCard),
                  selected: widget.isNoCardChosen,
                  onTap: widget.onNoCardChosen,
                ),
              ),
              if (needsFormatChoice && reel != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Row(
                    spacing: metrics.gap,
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: widget.isNotFormatted
                              ? null
                              : ocptOnSetSelectedButtonStyle(theme.colorScheme),
                          onPressed: () => widget.onNotFormattedSet(false),
                          child: Text(tr.onSetCardsFormatted),
                        ),
                      ),
                      Expanded(
                        child: OutlinedButton(
                          style: widget.isNotFormatted
                              ? ocptOnSetSelectedButtonStyle(theme.colorScheme)
                              : null,
                          onPressed: () => widget.onNotFormattedSet(true),
                          child: Text(
                            tr.onSetCardsNotFormatted(
                              ocptOnSetReelPlaceOf(tr, widget.kind, reel.label),
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (isChosen && !hidesStepper)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: OcptOnSetReelStepper(
                    label: _label ?? widget.proposedReelLabel,
                    hasStepper: !isRecorder,
                    note: isRecorder
                        ? tr.onSetNewFolderNote
                        : tr.onSetNewReelFirstClip(widget.firstClipNumber),
                    onChanged: (label) => setState(() => _label = label),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: ocptOnSetLargeButtonStyle(metrics, typography),
              onPressed: isChosen
                  ? () => widget.onConfirmed(_label ?? widget.proposedReelLabel)
                  : null,
              child: Text(tr.onSetCardsChanged),
            ),
          ),
        ),
      ],
    );
  }
}

/// The row of a card in the change of card: a radio mark, the card and why it can or cannot be
/// chosen. A card that cannot be chosen (it is in a device) is shown and withheld.
class _OcptOnSetCardChoiceRow extends StatelessWidget {
  /// Where the card stands.
  final OcptMediaCardState state;

  /// Whether the card can be chosen.
  final bool isChoosable;

  /// Whether the card is the one chosen.
  final bool isSelected;

  /// The date of the day followed, or null.
  final DateTime? currentDate;

  /// The date of each shooting day, by the day's id.
  final Map<String, DateTime> dayDates;

  /// Called with the card the person picked.
  final ValueChanged<OcptMediaCardState> onChosen;

  /// Class constructor
  const _OcptOnSetCardChoiceRow({
    required this.state,
    required this.isChoosable,
    required this.isSelected,
    required this.currentDate,
    required this.dayDates,
    required this.onChosen,
  });

  /// Build the row as a [ListTile] one control high.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final reason = state.status == OcptMediaCardStatus.reusable
        ? ocptOnSetCardReasonOf(tr, state)
        : ocptOnSetCardStateLineOf(tr, state, currentDate: currentDate, dayDates: dayDates);

    return SizedBox(
      height: OcptOnSetMetrics.of(context).medium,
      child: ListTile(
        leading: Icon(isSelected ? Icons.radio_button_checked : Icons.radio_button_unchecked),
        title: Text(
          tr.onSetCardsChoiceLine(state.card.label, reason),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        selected: isSelected,
        enabled: isChoosable,
        onTap: isChoosable ? () => onChosen(state) : null,
      ),
    );
  }
}
