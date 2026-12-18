// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_round_button.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_elapsed.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_verdict_button.dart';

/// The full-height sheet of a sound-only take improvised on set: its timer, its verdict when it is
/// lines, its devices, its label and what it is attached to.
class OcptOnSetSoundOnlySheet extends StatefulWidget {
  /// The title (`Sound only 3 · Ambience`).
  final String title;

  /// The take the sheet is about.
  final OcptTake take;

  /// The instant the take started being timed at, or null.
  final DateTime? timerStartedAt;

  /// Whether the take carries a script verdict (lines only).
  final bool hasVerdict;

  /// The label to show in the field when the take is first shown.
  final String initialLabel;

  /// The line of the devices of the take.
  final Widget devicesLine;

  /// The "Attached to" line.
  final Widget attachments;

  /// The notes of the take and the button adding one.
  final Widget notes;

  /// Called to start the timer, or null.
  final VoidCallback? onTimerStartRequested;

  /// Called to stop the timer, or null.
  final VoidCallback? onTimerStopRequested;

  /// Called with the verdict pressed, or null to withhold the gesture.
  final ValueChanged<OcptTakeVerdict>? onVerdictSelected;

  /// Called to circle the take or take its circle off, or null.
  final VoidCallback? onCircledToggled;

  /// Called with the label typed, or null to withhold the field.
  final ValueChanged<String>? onLabelChanged;

  /// Called to delete the take, or null.
  final VoidCallback? onDeleteRequested;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetSoundOnlySheet({
    super.key,
    required this.title,
    required this.take,
    required this.timerStartedAt,
    required this.hasVerdict,
    required this.initialLabel,
    required this.devicesLine,
    required this.attachments,
    required this.notes,
    required this.onTimerStartRequested,
    required this.onTimerStopRequested,
    required this.onVerdictSelected,
    required this.onCircledToggled,
    required this.onLabelChanged,
    required this.onDeleteRequested,
    required this.onClosed,
  });

  /// Create the state holding the label field's controller.
  @override
  State<OcptOnSetSoundOnlySheet> createState() => _OcptOnSetSoundOnlySheetState();
}

/// The state of [OcptOnSetSoundOnlySheet]: the controller of the label field, seeded once per take.
class _OcptOnSetSoundOnlySheetState extends State<OcptOnSetSoundOnlySheet> {
  /// The controller of the label field.
  late final TextEditingController _controller = TextEditingController(text: widget.initialLabel);

  /// Build the sheet as a [Column]: the header and the scrolling body.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);
    final take = widget.take;
    final isTimed = widget.timerStartedAt != null;

    return Column(
      children: [
        OcptOnSetSheetHeader(
          title: widget.title,
          onClosed: widget.onClosed,
          actions: [
            if (widget.onDeleteRequested != null)
              PopupMenuButton<VoidCallback>(
                tooltip: tr.onSetTakeMenuTooltip,
                icon: const Icon(Icons.more_horiz),
                padding: EdgeInsets.zero,
                onSelected: (action) => action(),
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: widget.onDeleteRequested,
                    child: Text(tr.onSetDeleteTakeAction),
                  ),
                ],
              ),
          ],
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: metrics.gap,
              children: [
                SizedBox(
                  height: metrics.large,
                  child: Row(
                    spacing: metrics.gap,
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: OcptOnSetTakeElapsed(
                            startedAt: widget.timerStartedAt,
                            durationMs: take.durationMs,
                            style: theme.textTheme.titleMedium?.merge(typography.timer),
                          ),
                        ),
                      ),
                      if (isTimed && widget.onTimerStopRequested != null)
                        OcptOnSetRoundButton(
                          label: tr.onSetTimerStop,
                          onPressed: widget.onTimerStopRequested,
                          isFilled: true,
                        )
                      else if (!isTimed && widget.onTimerStartRequested != null)
                        OcptOnSetRoundButton(
                          label: tr.onSetTimerStart,
                          onPressed: widget.onTimerStartRequested,
                          isFilled: false,
                        ),
                    ],
                  ),
                ),
                if (widget.hasVerdict)
                  Row(
                    spacing: metrics.gap,
                    children: [
                      for (final verdict in const [OcptTakeVerdict.good, OcptTakeVerdict.noGood])
                        Expanded(
                          child: OcptOnSetVerdictButton(
                            verdict: verdict,
                            isOn: take.verdict == verdict,
                            onPressed: widget.onVerdictSelected == null
                                ? null
                                : () => widget.onVerdictSelected!(verdict),
                          ),
                        ),
                      OutlinedButton(
                        style: ocptOnSetCircledButtonStyle(
                          theme,
                          metrics,
                          typography,
                          isCircled: take.isCircled,
                        ),
                        onPressed: widget.onCircledToggled,
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(tr.onSetCircled, maxLines: 1, style: ocptOnSetBoldLabel),
                          ),
                        ),
                      ),
                    ],
                  ),
                widget.devicesLine,
                SizedBox(
                  height: metrics.medium,
                  child: TextField(
                    controller: _controller,
                    enabled: widget.onLabelChanged != null,
                    decoration: InputDecoration(hintText: tr.onSetSoundOnlyLabelHint),
                    onChanged: widget.onLabelChanged,
                  ),
                ),
                widget.attachments,
                widget.notes,
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Release the controller.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
