// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_card_state.dart';
import 'package:open_cine_prod_tools/models/ocpt_media_load.dart';
import 'package:open_cine_prod_tools/types/ocpt_media_card_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_list_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_card_labels.dart';

/// The short sheet holding the record of one card: the reel it was last on and what its state asks
/// for, then who offloaded it, the history of its reels, and the ways to rename or delete it.
///
/// Every callback that writes is nullable and withheld when it does not apply to the state of the
/// card (a reel offloaded already has no `Offloaded` button).
class OcptOnSetCardRecordSheet extends StatelessWidget {
  /// Where the card stands.
  final OcptMediaCardState state;

  /// Whether the card rings the alert while still in its device, which the sheet then says as the
  /// list does.
  final bool isAlerting;

  /// The reels the card held, the latest first.
  final List<OcptMediaLoad> reels;

  /// The number of live lines on a reel, by the reel's id.
  final Map<String, int> lineCountByReelId;

  /// The label of the day a reel was opened on, `D1`, or empty when it has none.
  final String Function(OcptMediaLoad reel) dayLabelOf;

  /// The date of the day followed, or null.
  final DateTime? currentDate;

  /// The date of each shooting day, by the day's id.
  final Map<String, DateTime> dayDates;

  /// Who offloaded the latest reel, as the field shows it.
  final String offloadedBy;

  /// How many devices of the kind of the card the project has.
  final int deviceCount;

  /// Called to note the latest reel offloaded.
  final VoidCallback? onOffloaded;

  /// Called to note one more copy of the latest reel.
  final VoidCallback? onCopyAdded;

  /// Called to put the card in a device.
  final VoidCallback? onPutInDevice;

  /// Called to change the card of the device the card is in.
  final VoidCallback? onChangeRequested;

  /// Called with who offloaded the reel, as it is typed.
  final ValueChanged<String>? onOffloadedByChanged;

  /// Called when who offloaded the reel was submitted or left, to write it.
  final VoidCallback? onOffloadedByFlushed;

  /// Called to take back the last thing noted about the latest reel.
  final VoidCallback? onUndoRequested;

  /// Called to rename the card.
  final VoidCallback? onRenameRequested;

  /// Called to delete the card, which only a card that never held a reel offers.
  final VoidCallback? onDeleteRequested;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetCardRecordSheet({
    super.key,
    required this.state,
    required this.reels,
    required this.lineCountByReelId,
    required this.dayLabelOf,
    required this.currentDate,
    required this.dayDates,
    required this.offloadedBy,
    required this.deviceCount,
    this.isAlerting = false,
    required this.onOffloaded,
    required this.onCopyAdded,
    required this.onPutInDevice,
    required this.onChangeRequested,
    required this.onOffloadedByChanged,
    required this.onOffloadedByFlushed,
    required this.onUndoRequested,
    required this.onRenameRequested,
    required this.onDeleteRequested,
    required this.onClosed,
  });

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);
    final largeStyle = ocptOnSetLargeButtonStyle(metrics, typography);
    final grey = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final latest = state.reel;
    final isRecorder = state.card.kind == OcptRecordingDeviceKind.soundRecorder;
    final isLatestOffloaded = latest != null && latest.offloadedAt != null;

    return Column(
      children: [
        OcptOnSetSheetHeader(title: state.card.label, onClosed: onClosed),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            children: [
              Text(
                ocptOnSetCardStateLineOf(
                  tr,
                  state,
                  currentDate: currentDate,
                  dayDates: dayDates,
                  isAlerting: isAlerting,
                ),
                style: theme.textTheme.titleMedium,
              ),
              if (latest == null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(tr.onSetCardsRecordNeverUsed, style: grey),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(_reelLine(tr, latest, isRecorder), style: grey),
                ),
              SizedBox(height: metrics.gap),
              ..._actions(context, tr, largeStyle, grey),
              if (isLatestOffloaded && onOffloadedByChanged != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _OcptOnSetOffloadedByField(
                    key: ValueKey(latest.id),
                    initialText: offloadedBy,
                    onChanged: onOffloadedByChanged!,
                    onFlushed: onOffloadedByFlushed,
                  ),
                ),
              if (isLatestOffloaded && onUndoRequested != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: OutlinedButton(
                    onPressed: onUndoRequested,
                    child: Text(tr.onSetCardsUndoLast),
                  ),
                ),
              if (reels.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 4),
                  child: Text(tr.onSetCardsHistoryTitle, style: theme.textTheme.titleMedium),
                ),
                for (final reel in reels)
                  OcptOnSetListRow(
                    sideMargin: 0,
                    onTap: null,
                    title: Text(
                      toBeginningOfSentenceCase(
                        ocptOnSetReelPlaceOf(tr, state.card.kind, reel.label),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      _historyLine(tr, reel, isRecorder),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              if (onRenameRequested != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: OutlinedButton(
                    onPressed: onRenameRequested,
                    child: Text(tr.onSetCardsRename),
                  ),
                ),
              if (onDeleteRequested != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: OutlinedButton(
                    onPressed: onDeleteRequested,
                    child: Text(tr.onSetCardsDelete),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// Get the buttons the state of the card asks for, one large button each.
  List<Widget> _actions(BuildContext context, Tr tr, ButtonStyle largeStyle, TextStyle? grey) {
    final isRecorder = state.card.kind == OcptRecordingDeviceKind.soundRecorder;
    _OcptOnSetCardActionButton filled(String label, VoidCallback? onPressed) =>
        _OcptOnSetCardActionButton(
          label: label,
          style: largeStyle,
          isFilled: true,
          onPressed: onPressed,
        );
    _OcptOnSetCardActionButton outlined(String label, VoidCallback? onPressed) =>
        _OcptOnSetCardActionButton(
          label: label,
          style: largeStyle,
          isFilled: false,
          onPressed: onPressed,
        );

    switch (state.status) {
      case OcptMediaCardStatus.toOffload:
        return [if (onOffloaded != null) filled(tr.onSetCardsActionOffloaded, onOffloaded)];
      case OcptMediaCardStatus.singleCopy:
        return [if (onCopyAdded != null) filled(tr.onSetCardsActionAddCopy, onCopyAdded)];
      case OcptMediaCardStatus.inDevice:
        return [
          if (onChangeRequested != null) filled(tr.onSetCardsActionChange, onChangeRequested),
          if (onOffloaded != null) outlined(tr.onSetCardsActionOffloaded, onOffloaded),
        ];
      case OcptMediaCardStatus.reusable:
        if (onPutInDevice == null) {
          return const [];
        }
        if (deviceCount == 0) {
          return [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                isRecorder ? tr.onSetCardsNoRecorder : tr.onSetCardsNoCamera,
                style: grey,
              ),
            ),
          ];
        }

        return [
          filled(
            isRecorder ? tr.onSetCardsActionPutInRecorder : tr.onSetCardsActionPutInCamera,
            onPutInDevice,
          ),
        ];
    }
  }

  /// Get the line of the latest reel: its name, its day and what it holds.
  String _reelLine(Tr tr, OcptMediaLoad reel, bool isRecorder) {
    final place = toBeginningOfSentenceCase(ocptOnSetReelPlaceOf(tr, state.card.kind, reel.label));
    final count = _countOf(tr, reel, isRecorder);
    final day = dayLabelOf(reel);

    return day.isEmpty ? '$place · $count' : tr.onSetCardsRecordReel(place, day, count);
  }

  /// Get the line of a reel of the history: its day, what it holds and how it ended.
  String _historyLine(Tr tr, OcptMediaLoad reel, bool isRecorder) {
    final count = _countOf(tr, reel, isRecorder);
    final ended = reel.offloadedAt == null
        ? tr.onSetCardsHistoryNotOffloaded
        : tr.onSetCardsHistoryCopies(reel.backupCount);
    final day = dayLabelOf(reel);

    return day.isEmpty ? '$count · $ended' : tr.onSetCardsHistoryRow(day, count, ended);
  }

  /// Get how many clips, or files for a recorder, [reel] holds.
  String _countOf(Tr tr, OcptMediaLoad reel, bool isRecorder) {
    final count = lineCountByReelId[reel.id] ?? 0;

    return isRecorder ? tr.onSetCardsFileCount(count) : tr.onSetCardsClipCount(count);
  }
}

/// The field holding who offloaded the latest reel: typed freely, written when the typing pauses,
/// is submitted or is left.
class _OcptOnSetOffloadedByField extends StatefulWidget {
  /// The text the field starts on.
  final String initialText;

  /// Called with the text as it is typed.
  final ValueChanged<String> onChanged;

  /// Called when the text was submitted or the field left, to write it now.
  final VoidCallback? onFlushed;

  /// Class constructor
  const _OcptOnSetOffloadedByField({
    super.key,
    required this.initialText,
    required this.onChanged,
    required this.onFlushed,
  });

  /// Create the state owning the controller and the focus node.
  @override
  State<_OcptOnSetOffloadedByField> createState() => _OcptOnSetOffloadedByFieldState();
}

/// The state of [_OcptOnSetOffloadedByField].
class _OcptOnSetOffloadedByFieldState extends State<_OcptOnSetOffloadedByField> {
  /// The controller of the field.
  late final TextEditingController _controller = TextEditingController(text: widget.initialText);

  /// The focus node, to write when the field is left.
  final FocusNode _focusNode = FocusNode();

  /// Write when the field loses the focus.
  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) {
        widget.onFlushed?.call();
      }
    });
  }

  /// Build the field.
  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    focusNode: _focusNode,
    decoration: InputDecoration(labelText: Tr.of(context).onSetCardsOffloadedBy),
    onChanged: widget.onChanged,
    onSubmitted: (_) => widget.onFlushed?.call(),
  );

  /// Release the controller and the focus node.
  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }
}

/// A large action button of the record of a card, with the space under it.
class _OcptOnSetCardActionButton extends StatelessWidget {
  /// The words of the button.
  final String label;

  /// The large style of the on-set buttons.
  final ButtonStyle style;

  /// Whether the button is the filled, accent one.
  final bool isFilled;

  /// Called when the button is pressed.
  final VoidCallback? onPressed;

  /// Class constructor
  const _OcptOnSetCardActionButton({
    required this.label,
    required this.style,
    required this.isFilled,
    required this.onPressed,
  });

  /// Build the button with the space under it.
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: isFilled
        ? FilledButton(style: style, onPressed: onPressed, child: Text(label))
        : OutlinedButton(style: style, onPressed: onPressed, child: Text(label)),
  );
}
