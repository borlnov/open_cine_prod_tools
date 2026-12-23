// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_surfaces.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_dashed_border.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_neighbour_chip.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_take_elapsed.dart';

/// Get the title of [take] as the body of a role says it: `Take 4`, or `Sound only 1 · take 2` for
/// a take of a planned sound-only shot.
String ocptOnSetRoleTakeTitle(Tr tr, OcptShot shot, OcptTake take) => shot.isSoundOnly
    ? tr.onSetSoundOnlyTakeTitle(tr.onSetSoundOnlyTitle(take.takeNumber), take.takeNumber)
    : tr.onSetTakeTitle(take.takeNumber);

/// The scrolling column of the body of a role: the same margins and the same gap between blocks as
/// the body of the script supervisor, one vertical scroll.
class OcptOnSetRoleColumn extends StatelessWidget {
  /// The blocks of the body, from top to bottom.
  final List<Widget> children;

  /// Class constructor
  const OcptOnSetRoleColumn({super.key, required this.children});

  /// Build the blocks as a scrolling [Column].
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: OcptOnSetMetrics.of(context).gap,
      children: children,
    ),
  );
}

/// The title of the take a role looks at, with its time when [hasTime] and the button coming back
/// to the take that follows when a take before the last one is looked at.
class OcptOnSetRoleTitle extends StatelessWidget {
  /// The title.
  final String title;

  /// Whether the large title and the time of the take are shown, rather than a plain heading.
  final bool hasTime;

  /// The instant the take started being timed at, or null while it is not timed.
  final DateTime? timerStartedAt;

  /// How long the take ran, in milliseconds, or null while it was not timed.
  final int? durationMs;

  /// The number of the take that follows the one looked at, or null when the last one is.
  final int? nextTakeNumber;

  /// Called to go to the take that follows, or null to withhold the button.
  final VoidCallback? onNextRequested;

  /// Class constructor
  const OcptOnSetRoleTitle({
    super.key,
    required this.title,
    this.hasTime = false,
    this.timerStartedAt,
    this.durationMs,
    required this.nextTakeNumber,
    required this.onNextRequested,
  });

  /// Build the title as a [Row].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);
    final next = nextTakeNumber;
    final style = hasTime
        ? theme.textTheme.headlineSmall?.merge(typography.takeTitle)
        : theme.textTheme.titleMedium;

    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: hasTime ? metrics.large : metrics.small),
      child: Row(
        spacing: metrics.gap,
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textScaler: hasTime ? OcptOnSetTypography.largeScalerOf(context) : null,
              style: style,
            ),
          ),
          if (hasTime)
            OcptOnSetTakeElapsed(
              startedAt: timerStartedAt,
              durationMs: durationMs,
              style: theme.textTheme.titleMedium?.merge(typography.timer),
            ),
          if (next != null && onNextRequested != null)
            OcptOnSetNeighbourChip(
              label: tr.onSetTakeNextLabel(next),
              isPrevious: false,
              tooltip: tr.onSetTakeNextTooltip,
              onPressed: onNextRequested!,
            ),
        ],
      ),
    );
  }
}

/// The line saying the shot has no take yet, in grey, in the place of what judges a take.
class OcptOnSetRoleNoTake extends StatelessWidget {
  /// Class constructor
  const OcptOnSetRoleNoTake({super.key});

  /// Build the line, centred.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: EdgeInsets.symmetric(vertical: OcptOnSetMetrics.of(context).large),
      child: Center(
        child: Text(
          Tr.of(context).onSetNoTake,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

/// A row of the body of a role that opens something: one secondary button,
/// [OcptOnSetMetrics.medium] high, its words at the start.
///
/// A [leading] icon may open it, and a [borderColor] outlines it in a state's colour; a row that
/// is [isDashed] has a dashed outline over no fill, the look of what is offered and not there yet.
class OcptOnSetRoleRow extends StatelessWidget {
  /// The words of the row.
  final String label;

  /// Called when the row is pressed.
  final VoidCallback onPressed;

  /// What comes before the words, or null.
  final Widget? leading;

  /// The colour of the outline, or null for the theme's.
  final Color? borderColor;

  /// Whether the outline is dashed and the row has no fill.
  final bool isDashed;

  /// Class constructor
  const OcptOnSetRoleRow({
    super.key,
    required this.label,
    required this.onPressed,
    this.leading,
    this.borderColor,
    this.isDashed = false,
  });

  /// Build the row as an [OutlinedButton].
  @override
  Widget build(BuildContext context) {
    final metrics = OcptOnSetMetrics.of(context);
    final color = borderColor;
    final outline = Theme.of(context).colorScheme.outline;
    final button = OutlinedButton(
      onPressed: onPressed,
      style: isDashed
          ? OutlinedButton.styleFrom(side: BorderSide.none, backgroundColor: Colors.transparent)
          : (color == null ? null : OutlinedButton.styleFrom(side: BorderSide(color: color))),
      child: Row(
        spacing: metrics.gap,
        children: [
          ?leading,
          Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
          const Icon(Icons.chevron_right, size: 20),
        ],
      ),
    );

    return isDashed
        ? OcptOnSetDashedBorder(
            radius: ocptOnSetControlRadiusFor(metrics.medium),
            color: outline,
            child: button,
          )
        : button;
  }
}
