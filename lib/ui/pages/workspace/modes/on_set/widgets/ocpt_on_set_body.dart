// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_take_marks_palette.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_elapsed.dart';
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

  /// Whether one of the shot's takes is circled.
  final bool hasCircledTake;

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

  /// Class constructor
  const OcptOnSetBody({
    super.key,
    required this.shot,
    required this.isConsulted,
    required this.take,
    required this.previousTakeNumber,
    required this.nextTakeNumber,
    required this.timerStartedAt,
    required this.hasCircledTake,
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
  });

  /// Build the body as a scrolling [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final current = take;
    final isValidated = shot.status == OcptShotStatus.shot;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: metrics.gap,
        children: [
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
            _OcptOnSetVerdictRow(
              take: current,
              onVerdictSelected: onVerdictSelected,
              onCircledToggled: onCircledToggled,
              onLegendRequested: onLegendRequested,
            ),
          ],
          SizedBox(height: metrics.gap),
          if (current != null && !hasCircledTake && !isValidated)
            Text(
              tr.onSetNoCircledTake,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          if (isConsulted && onMakeCurrentRequested != null)
            _OcptOnSetLargeButton(label: tr.onSetMakeCurrent, onPressed: onMakeCurrentRequested!)
          else if (!isConsulted && !isValidated && onValidateRequested != null)
            _OcptOnSetLargeButton(label: tr.onSetValidateShot, onPressed: onValidateRequested!),
          if (!isConsulted && isValidated && onUndoRequested != null)
            OutlinedButton(onPressed: onUndoRequested, child: Text(tr.onSetUndoValidation)),
          if (!isConsulted && isValidated && onRedoRequested != null)
            OutlinedButton(onPressed: onRedoRequested, child: Text(tr.onSetRedoShot)),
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

    return SizedBox(
      height: metrics.large,
      child: Row(
        spacing: metrics.gap,
        children: [
          if (previous != null && onPreviousRequested != null)
            Tooltip(
              message: tr.onSetTakePreviousTooltip,
              child: TextButton(
                style: ocptOnSetSmallButtonStyle(metrics, typography),
                onPressed: onPreviousRequested,
                child: Text(tr.onSetTakePreviousLabel(previous)),
              ),
            ),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    tr.onSetTakeTitle(take.takeNumber),
                    maxLines: 1,
                    style: theme.textTheme.headlineSmall?.merge(typography.takeTitle),
                  ),
                  OcptOnSetTakeElapsed(
                    startedAt: timerStartedAt,
                    durationMs: take.durationMs,
                    style: theme.textTheme.titleMedium?.merge(typography.timer),
                  ),
                ],
              ),
            ),
          ),
          if (next != null && onNextRequested != null)
            Tooltip(
              message: tr.onSetTakeNextTooltip,
              child: TextButton(
                style: ocptOnSetSmallButtonStyle(metrics, typography),
                onPressed: onNextRequested,
                child: Text(tr.onSetTakeNextLabel(next)),
              ),
            ),
          PopupMenuButton<VoidCallback>(
            tooltip: tr.onSetTakeMenuTooltip,
            onSelected: (action) => action(),
            itemBuilder: (context) => [
              if (onSkipRequested != null)
                PopupMenuItem(value: onSkipRequested, child: Text(tr.onSetTakeSkipTo)),
              PopupMenuItem(value: onLegendRequested, child: Text(tr.onSetMarksLegend)),
              if (onDeleteRequested != null)
                PopupMenuItem(value: onDeleteRequested, child: Text(tr.onSetDeleteTake)),
            ],
          ),
          if (isTimed && onTimerStopRequested != null)
            _OcptOnSetRoundButton(
              label: tr.onSetTimerStop,
              onPressed: onTimerStopRequested,
              isFilled: true,
            )
          else if (!isTimed && onTimerStartRequested != null)
            _OcptOnSetRoundButton(
              label: tr.onSetTimerStart,
              onPressed: onTimerStartRequested,
              isFilled: false,
            ),
        ],
      ),
    );
  }
}

/// The verdict row of a take: the two verdict rectangles and the round "circled" button.
class _OcptOnSetVerdictRow extends StatelessWidget {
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
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final select = onVerdictSelected;
    if (select == null || onCircledToggled == null) {
      return _OcptOnSetReadOnlyMarks(take: take);
    }

    return Row(
      spacing: metrics.gap,
      children: [
        for (final verdict in const [OcptTakeVerdict.good, OcptTakeVerdict.noGood])
          Expanded(
            child: _OcptOnSetVerdictButton(
              verdict: verdict,
              isOn: take.verdict == verdict,
              onPressed: () => select(verdict),
            ),
          ),
        OutlinedButton(
          style: ocptOnSetCircledButtonStyle(
            theme,
            metrics,
            OcptOnSetTypography.of(context),
            isCircled: take.isCircled,
          ),
          onPressed: onCircledToggled,
          onLongPress: onLegendRequested,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(tr.onSetCircled, maxLines: 1, style: ocptOnSetBoldLabel),
            ),
          ),
        ),
      ],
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
          OcptVerdictMark(verdict: take.verdict),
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
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(tr.onSetCircled, maxLines: 1, style: theme.textTheme.labelLarge),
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

/// One verdict rectangle: filled with the colour of its verdict while it is the take's, an outline
/// otherwise, and always carrying the word.
class _OcptOnSetVerdictButton extends StatelessWidget {
  /// The verdict the button gives.
  final OcptTakeVerdict verdict;

  /// Whether the take carries this verdict.
  final bool isOn;

  /// Called when the button is pressed, or null to withhold the gesture.
  final VoidCallback? onPressed;

  /// Class constructor
  const _OcptOnSetVerdictButton({
    required this.verdict,
    required this.isOn,
    required this.onPressed,
  });

  /// Build the button.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final label = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(ocptTakeVerdictLabel(tr, verdict), maxLines: 1, style: ocptOnSetBoldLabel),
    );

    final style = ocptOnSetVerdictButtonStyle(
      theme,
      metrics,
      OcptOnSetTypography.of(context),
      verdict,
      isLit: isOn,
    );

    return isOn
        ? FilledButton(style: style, onPressed: onPressed, child: label)
        : OutlinedButton(style: style, onPressed: onPressed, child: label);
  }
}

/// The round timer button, [OcptOnSetMetrics.large] across, drawn as a stop while the timer runs.
class _OcptOnSetRoundButton extends StatelessWidget {
  /// The word inside the circle.
  final String label;

  /// Called when the button is pressed.
  final VoidCallback? onPressed;

  /// Whether the button is filled.
  final bool isFilled;

  /// Class constructor
  const _OcptOnSetRoundButton({
    required this.label,
    required this.onPressed,
    required this.isFilled,
  });

  /// Build the button.
  @override
  Widget build(BuildContext context) {
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);
    final style = isFilled
        ? ocptOnSetTimerStopButtonStyle(Theme.of(context), metrics, typography)
        : ocptOnSetRoundButtonStyle(metrics, typography);
    final child = Padding(
      padding: const EdgeInsets.all(4),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label, maxLines: 1, style: ocptOnSetBoldLabel),
      ),
    );

    return isFilled
        ? FilledButton(style: style, onPressed: onPressed, child: child)
        : OutlinedButton(style: style, onPressed: onPressed, child: child);
  }
}

/// The full-width decision button of the on-set body, [OcptOnSetMetrics.large] high.
class _OcptOnSetLargeButton extends StatelessWidget {
  /// The label of the button.
  final String label;

  /// Called when the button is pressed.
  final VoidCallback onPressed;

  /// Class constructor
  const _OcptOnSetLargeButton({required this.label, required this.onPressed});

  /// Build the button as a [FilledButton] stretched to the width of its parent.
  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      style: ocptOnSetLargeButtonStyle(
        OcptOnSetMetrics.of(context),
        OcptOnSetTypography.of(context),
      ),
      onPressed: onPressed,
      child: Text(label),
    ),
  );
}
