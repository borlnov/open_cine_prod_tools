// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_surfaces.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_take_marks_palette.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_circled_button.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_neighbour_chip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_round_button.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_shot_decision.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_elapsed.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_verdict_button.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_verdict_mark.dart';

/// The body of the on-set mode under the shot banner: the take being shot or looked at, and what
/// the crew does with the shot.
///
/// The title row names the take, shows its time and holds the round button that starts and stops
/// the timer; the verdict row judges it and circles it. A shot with no take says so and offers the
/// one gesture left, to validate the shot. A validated shot offers to undo its validation and to
/// redo it; a shot viewed without being the current one offers to become it. A gesture that writes
/// is withheld, not disabled, when its callback is null (the read-only preview).
class OcptOnSetBody extends StatelessWidget {
  /// The shot the body is about.
  final OcptShot shot;

  /// Whether the shot is viewed rather than the one being shot.
  final bool isConsulted;

  /// The take looked at, or null while the shot has none.
  final OcptTake? take;

  /// The number of the take before the one looked at, or null when there is none.
  final int? previousTakeNumber;

  /// The number of the take after the one looked at, or null when the last one is looked at.
  final int? nextTakeNumber;

  /// The instant the take looked at started being timed at, or null while it is not timed.
  final DateTime? timerStartedAt;

  /// Whether the shot has saved takes and none of them is circled, which the hint tells.
  final bool isCircleAsked;

  /// The line of the recording devices of the take, or null while there is none to show.
  final Widget? devicesLine;

  /// Called to go to the previous take.
  final VoidCallback? onPreviousRequested;

  /// Called to go to the next take.
  final VoidCallback? onNextRequested;

  /// Called to start the timer of the take, or null to withhold the gesture.
  final VoidCallback? onTimerStartRequested;

  /// Called to stop the timer of the take, or null to withhold the gesture.
  final VoidCallback? onTimerStopRequested;

  /// Called with the verdict pressed, or null to withhold the gesture.
  final ValueChanged<OcptTakeVerdict>? onVerdictSelected;

  /// Called to circle the take or take its circle off, or null to withhold the gesture.
  final VoidCallback? onCircledToggled;

  /// Called to open the legend of the marks.
  final VoidCallback onLegendRequested;

  /// Called to choose the number of the next take, or null to withhold the gesture.
  final VoidCallback? onSkipRequested;

  /// Called to delete the take, or null to withhold the gesture.
  final VoidCallback? onDeleteRequested;

  /// Called to validate the shot, or null to withhold the gesture.
  final VoidCallback? onValidateRequested;

  /// Called to take the validation back, or null to withhold the gesture.
  final VoidCallback? onUndoRequested;

  /// Called to say the shot is to be redone, or null to withhold the gesture.
  final VoidCallback? onRedoRequested;

  /// Called to make the viewed shot the current one, or null to withhold the gesture.
  final VoidCallback? onMakeCurrentRequested;

  /// The title of the take when the shot is a planned sound-only take (`Sound only 1 · take 1`), or
  /// null for an image shot.
  final String? soundOnlyTitle;

  /// The line under the title of a planned sound-only take (`Ambience · no picture`), or null.
  final String? soundOnlySubtitle;

  /// Whether the take carries a script verdict: false for the sound-only takes that have none.
  final bool hasVerdict;

  /// What the take is attached to, shown under its devices, or null.
  final Widget? attachments;

  /// The notes of the take and the button adding one, shown under what it is attached to, or null.
  final Widget? notes;

  /// Whether no shot is being shot, which makes the shot looked at filled and first to make
  /// current.
  final bool hasNoLiveShot;

  /// Class constructor
  const OcptOnSetBody({
    super.key,
    required this.shot,
    required this.isConsulted,
    required this.take,
    required this.previousTakeNumber,
    required this.nextTakeNumber,
    required this.timerStartedAt,
    required this.isCircleAsked,
    this.devicesLine,
    required this.onPreviousRequested,
    required this.onNextRequested,
    required this.onTimerStartRequested,
    required this.onTimerStopRequested,
    required this.onVerdictSelected,
    required this.onCircledToggled,
    required this.onLegendRequested,
    required this.onSkipRequested,
    required this.onDeleteRequested,
    required this.onValidateRequested,
    required this.onUndoRequested,
    required this.onRedoRequested,
    required this.onMakeCurrentRequested,
    this.soundOnlyTitle,
    this.soundOnlySubtitle,
    this.hasVerdict = true,
    this.attachments,
    this.notes,
    this.hasNoLiveShot = false,
  });

  /// Build the body as a scrolling [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final current = take;
    final isValidated = shot.status == OcptShotStatus.shot;
    final decision = OcptOnSetShotDecision(
      shot: shot,
      isConsulted: isConsulted,
      onValidateRequested: onValidateRequested,
      onUndoRequested: onUndoRequested,
      onRedoRequested: onRedoRequested,
      onMakeCurrentRequested: onMakeCurrentRequested,
      isPrimary: hasNoLiveShot,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: metrics.gap,
        children: [
          if (decision.isPrimary && decision.isOffered) decision,
          if (current == null)
            Padding(
              padding: EdgeInsets.symmetric(vertical: metrics.large),
              child: Center(
                child: Text(
                  tr.onSetNoTake,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else ...[
            _OcptOnSetTitleRow(
              take: current,
              title: soundOnlyTitle,
              previousTakeNumber: previousTakeNumber,
              nextTakeNumber: nextTakeNumber,
              timerStartedAt: timerStartedAt,
              onPreviousRequested: onPreviousRequested,
              onNextRequested: onNextRequested,
              onTimerStartRequested: nextTakeNumber == null ? onTimerStartRequested : null,
              onTimerStopRequested: onTimerStopRequested,
              onLegendRequested: onLegendRequested,
              onSkipRequested: onSkipRequested,
              onDeleteRequested: onDeleteRequested,
            ),
            if (soundOnlySubtitle != null)
              Text(
                soundOnlySubtitle!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            if (hasVerdict)
              _OcptOnSetVerdictRow(
                take: current,
                onVerdictSelected: onVerdictSelected,
                onCircledToggled: onCircledToggled,
                onLegendRequested: onLegendRequested,
              ),
            if (devicesLine != null) devicesLine!,
            if (attachments != null) attachments!,
            if (notes != null) notes!,
          ],
          SizedBox(height: metrics.gap),
          if (current != null && hasVerdict && isCircleAsked && !isValidated)
            Text(
              tr.onSetNoCircledTake,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          if (!decision.isPrimary && decision.isOffered) decision,
        ],
      ),
    );
  }
}

/// The title row of a take: the buttons going to its neighbours, its name and time, its menu and
/// the round timer button, [OcptOnSetMetrics.large] high.
class _OcptOnSetTitleRow extends StatelessWidget {
  /// The take looked at.
  final OcptTake take;

  /// The title replacing `Take 3`, or null.
  final String? title;

  /// The number of the take before, or null.
  final int? previousTakeNumber;

  /// The number of the take after, or null.
  final int? nextTakeNumber;

  /// The instant the take started being timed at, or null.
  final DateTime? timerStartedAt;

  /// Called to go to the previous take.
  final VoidCallback? onPreviousRequested;

  /// Called to go to the next take.
  final VoidCallback? onNextRequested;

  /// Called to start the timer, or null.
  final VoidCallback? onTimerStartRequested;

  /// Called to stop the timer, or null.
  final VoidCallback? onTimerStopRequested;

  /// Called to open the legend.
  final VoidCallback onLegendRequested;

  /// Called to choose the number of the next take, or null.
  final VoidCallback? onSkipRequested;

  /// Called to delete the take, or null.
  final VoidCallback? onDeleteRequested;

  /// Class constructor
  const _OcptOnSetTitleRow({
    required this.take,
    required this.title,
    required this.previousTakeNumber,
    required this.nextTakeNumber,
    required this.timerStartedAt,
    required this.onPreviousRequested,
    required this.onNextRequested,
    required this.onTimerStartRequested,
    required this.onTimerStopRequested,
    required this.onLegendRequested,
    required this.onSkipRequested,
    required this.onDeleteRequested,
  });

  /// Build the row.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);
    final isTimed = timerStartedAt != null;
    final previous = previousTakeNumber;
    final next = nextTakeNumber;

    final hasPrevious = previous != null && onPreviousRequested != null;
    final hasNext = next != null && onNextRequested != null;
    final titleText = title ?? tr.onSetTakeTitle(take.takeNumber);
    final titleStyle = theme.textTheme.headlineSmall?.merge(typography.takeTitle);
    final scaler = OcptOnSetTypography.largeScalerOf(context);

    final previousChip = hasPrevious
        ? OcptOnSetNeighbourChip(
            label: tr.onSetTakePreviousLabel(previous),
            isPrevious: true,
            tooltip: tr.onSetTakePreviousTooltip,
            onPressed: onPreviousRequested!,
          )
        : null;
    final nextChip = hasNext
        ? OcptOnSetNeighbourChip(
            label: tr.onSetTakeNextLabel(next),
            isPrevious: false,
            tooltip: tr.onSetTakeNextTooltip,
            onPressed: onNextRequested!,
          )
        : null;
    final timerButton = isTimed && onTimerStopRequested != null
        ? OcptOnSetRoundButton(
            label: tr.onSetTimerStop,
            onPressed: onTimerStopRequested,
            isRunning: true,
          )
        : (!isTimed && onTimerStartRequested != null
              ? OcptOnSetRoundButton(
                  label: tr.onSetTimerStart,
                  onPressed: onTimerStartRequested,
                  isRunning: false,
                )
              : null);
    final timerDiameter = timerButton == null
        ? 0.0
        : ocptOnSetRoundDiameterOf(
            context,
            isTimed ? tr.onSetTimerStop : tr.onSetTimerStart,
            typography.smallLabel,
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        // A name is never cut: when it does not fit between the buttons, the buttons going to the
        // neighbours move to a line of their own under it.
        final titleWidth = ocptOnSetTextWidthOf(titleText, titleStyle, scaler);
        final chipsInline =
            (hasPrevious
                ? OcptOnSetNeighbourChip.widthOf(context, tr.onSetTakePreviousLabel(previous)) +
                      metrics.gap
                : 0.0) +
            (hasNext
                ? OcptOnSetNeighbourChip.widthOf(context, tr.onSetTakeNextLabel(next)) + metrics.gap
                : 0.0);
        final fixed =
            metrics.small + metrics.gap + timerDiameter + (timerButton == null ? 0 : metrics.gap);
        final isStacked = constraints.maxWidth - fixed - chipsInline < titleWidth;
        // When even the buttons alone leave the name too little, it takes a line of its own.
        final isAlone = constraints.maxWidth - fixed < titleWidth;
        final heading = Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              titleText,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              textScaler: scaler,
              style: titleStyle,
            ),
            OcptOnSetTakeElapsed(
              startedAt: timerStartedAt,
              durationMs: take.durationMs,
              style: theme.textTheme.titleMedium?.merge(typography.timer),
            ),
          ],
        );
        final menu = PopupMenuButton<VoidCallback>(
          tooltip: tr.onSetTakeMenuTooltip,
          icon: const Icon(Icons.more_horiz),
          style: ocptOnSetSquareButtonStyle(
            theme.colorScheme,
            side: OcptOnSetMetrics.of(context).small,
          ),
          // The menu's own padding would push the icon off the centre of a button the theme
          // keeps square at the mode's small height.
          padding: EdgeInsets.zero,
          onSelected: (action) => action(),
          itemBuilder: (context) => [
            if (onSkipRequested != null)
              PopupMenuItem(value: onSkipRequested, child: Text(tr.onSetTakeSkipTo)),
            PopupMenuItem(value: onLegendRequested, child: Text(tr.onSetMarksLegend)),
            if (onDeleteRequested != null)
              PopupMenuItem(value: onDeleteRequested, child: Text(tr.onSetDeleteTake)),
          ],
        );
        if (isAlone) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: metrics.gap,
            children: [
              heading,
              Row(
                spacing: metrics.gap,
                children: [?previousChip, const Spacer(), ?nextChip, menu, ?timerButton],
              ),
            ],
          );
        }

        final head = ConstrainedBox(
          constraints: BoxConstraints(minHeight: metrics.large),
          child: Row(
            spacing: metrics.gap,
            children: [
              if (!isStacked && previousChip != null) previousChip,
              Expanded(child: heading),
              if (!isStacked && nextChip != null) nextChip,
              menu,
              ?timerButton,
            ],
          ),
        );
        if (!isStacked || (previousChip == null && nextChip == null)) {
          return head;
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: metrics.gap,
          children: [
            head,
            Row(spacing: metrics.gap, children: [?previousChip, const Spacer(), ?nextChip]),
          ],
        );
      },
    );
  }
}

/// The verdict row of a take: the verdict rectangles and the round "circled" button.
class _OcptOnSetVerdictRow extends StatelessWidget {
  /// The verdicts the row offers, in the order of its buttons.
  static const _verdicts = ocptTakeVerdictChoices;

  /// The room a verdict button takes around its word, its side paddings and its 2 px borders, with
  /// a little slack so that a word measured to the pixel is never pushed to a second line by a
  /// rounding.
  static const _buttonPadding = 2 * ocptOnSetVerdictButtonSidePadding + 4 + 4.0;

  /// The take judged.
  final OcptTake take;

  /// Called with the verdict pressed, or null to withhold the gesture.
  final ValueChanged<OcptTakeVerdict>? onVerdictSelected;

  /// Called to circle the take or take its circle off, or null to withhold the gesture.
  final VoidCallback? onCircledToggled;

  /// Called to open the legend, by a long press on the circled button.
  final VoidCallback onLegendRequested;

  /// Class constructor
  const _OcptOnSetVerdictRow({
    required this.take,
    required this.onVerdictSelected,
    required this.onCircledToggled,
    required this.onLegendRequested,
  });

  /// Build the row.
  @override
  Widget build(BuildContext context) {
    final metrics = OcptOnSetMetrics.of(context);
    final select = onVerdictSelected;
    if (select == null || onCircledToggled == null) {
      return _OcptOnSetReadOnlyMarks(take: take);
    }

    final typography = OcptOnSetTypography.of(context);
    final tr = Tr.of(context);
    final scaler = OcptOnSetTypography.largeScalerOf(context);
    final circled = OcptOnSetCircledButton(
      isCircled: take.isCircled,
      onPressed: onCircledToggled,
      onLongPressed: onLegendRequested,
    );
    final circledWidth = ocptOnSetRoundDiameterOf(
      context,
      tr.onSetCircled,
      typography.smallLabel.merge(ocptOnSetBoldLabel),
    );
    final buttons = [
      for (final verdict in _verdicts)
        OcptOnSetVerdictButton(
          verdict: verdict,
          isOn: take.verdict == verdict,
          onPressed: () => select(verdict),
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        // A word of a verdict is never broken: the room of a button is measured against its longest
        // word, and when the buttons do not fit beside the circled one, it goes under them.
        final style = typography.largeLabel.merge(ocptOnSetBoldLabel);
        var wanted = 0.0;
        for (final verdict in _verdicts) {
          var longest = 0.0;
          for (final word in ocptTakeVerdictLabel(tr, verdict).split(' ')) {
            longest = math.max(longest, ocptOnSetTextWidthOf(word, style, scaler));
          }
          wanted = math.max(wanted, longest + _buttonPadding);
        }
        final verdictsWidth = _verdicts.length * wanted + (_verdicts.length - 1) * metrics.gap;
        final isBeside = verdictsWidth + metrics.gap + circledWidth <= constraints.maxWidth;
        final isStacked = verdictsWidth > constraints.maxWidth;
        final verdicts = [
          for (final button in buttons)
            if (isStacked) button else Expanded(child: button),
        ];
        if (isBeside) {
          return Row(spacing: metrics.gap, children: [...verdicts, circled]);
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: metrics.gap,
          children: [
            if (isStacked) ...verdicts else Row(spacing: metrics.gap, children: verdicts),
            Align(alignment: Alignment.centerRight, child: circled),
          ],
        );
      },
    );
  }
}

/// The marks of a take that nothing may change: its verdict as a rectangle carrying the word, and
/// the gold ring when it is circled, [OcptOnSetMetrics.large] high like the row they stand in for.
class _OcptOnSetReadOnlyMarks extends StatelessWidget {
  /// The take shown.
  final OcptTake take;

  /// Class constructor
  const _OcptOnSetReadOnlyMarks({required this.take});

  /// Build the marks as a [Row].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);

    return SizedBox(
      height: metrics.large,
      child: Row(
        spacing: metrics.gap,
        children: [
          if (take.verdict != OcptTakeVerdict.undecided) OcptVerdictMark(verdict: take.verdict),
          if (take.isCircled)
            SizedBox.square(
              dimension: metrics.large,
              child: DecoratedBox(
                decoration: const ShapeDecoration(
                  shape: CircleBorder(
                    side: BorderSide(color: Color(ocptCircledGoldColor), width: 4),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Center(
                    child: Text(
                      tr.onSetCircled,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
