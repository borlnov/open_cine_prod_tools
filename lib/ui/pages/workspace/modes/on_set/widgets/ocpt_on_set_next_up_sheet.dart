// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_day_minute.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_day.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_schedule_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The sheet listing what the day still holds, in the order the schedule runs it.
///
/// A shot line is a row to tap to look at the shot, a planned sound-only take shows a microphone
/// instead of the size of the shot, and what is not a shot (a meal, a move) is a grey line that
/// only gives its hour.
class OcptOnSetNextUpSheet extends StatelessWidget {
  /// The lines of the day.
  final List<OcptOnSetLine> lines;

  /// The id of the shot being shot, or null while there is none.
  final String? liveShotId;

  /// Called with the id of the shot to look at when a shot line is tapped.
  final ValueChanged<String> onShotSelected;

  /// Called to open the sheet adding a shot, or null to withhold the line (a read-only preview, a
  /// day with no sequence to add to).
  final VoidCallback? onNewShotRequested;

  /// Called when the sheet is closed, or null for a sheet that is a column of the mode and never
  /// closes.
  final VoidCallback? onClosed;

  /// Class constructor
  const OcptOnSetNextUpSheet({
    super.key,
    required this.lines,
    required this.liveShotId,
    required this.onShotSelected,
    required this.onClosed,
    this.onNewShotRequested,
  });

  /// Build the sheet as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);

    return Column(
      children: [
        OcptOnSetSheetHeader(title: tr.onSetNextUpTitle, onClosed: onClosed),
        Expanded(
          child: lines.isEmpty
              ? Center(child: Text(tr.onSetNextUpEmpty))
              : ListView.builder(
                  itemCount: lines.length,
                  itemBuilder: (context, index) => _OcptOnSetNextUpRow(
                    line: lines[index],
                    isLive:
                        lines[index] is OcptOnSetShotLine &&
                        (lines[index] as OcptOnSetShotLine).shot.id == liveShotId,
                    onShotSelected: onShotSelected,
                  ),
                ),
        ),
        if (onNewShotRequested != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.add),
                label: Text(tr.onSetNewShotOpen),
                onPressed: onNewShotRequested,
              ),
            ),
          ),
      ],
    );
  }
}

/// One line of [OcptOnSetNextUpSheet], [OcptOnSetMetrics.medium] high.
class _OcptOnSetNextUpRow extends StatelessWidget {
  /// The line to show.
  final OcptOnSetLine line;

  /// Whether the line is the shot being shot.
  final bool isLive;

  /// Called with the id of the shot to look at when a shot line is tapped.
  final ValueChanged<String> onShotSelected;

  /// Class constructor
  const _OcptOnSetNextUpRow({
    required this.line,
    required this.isLive,
    required this.onShotSelected,
  });

  /// Build the row as a [ListTile] inside a [SizedBox] of one control height.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final typography = OcptOnSetTypography.of(context);
    final hourStyle = typography.listFigure.copyWith(color: theme.textTheme.titleSmall?.color);
    final startMinute = line.startMinute;
    final hour = startMinute == null ? "" : ocptFormatDayMinute(startMinute);
    final current = line;

    if (current is OcptOnSetShotLine) {
      final shot = current.shot;

      return SizedBox(
        height: OcptOnSetMetrics.of(context).medium,
        child: ListTile(
          selected: isLive,
          leading: SizedBox(width: 56, child: Text(hour, style: hourStyle)),
          title: Text.rich(
            TextSpan(
              children: [
                if (shot.isSoundOnly)
                  const WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(
                      padding: EdgeInsets.only(right: 4),
                      child: Icon(Icons.mic_none, size: 18),
                    ),
                  ),
                if (shot.needsCheck)
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Icon(Icons.circle, size: 12, color: ocptWarningColor(context)),
                    ),
                  ),
                TextSpan(text: ocptShotCodeLabelOf(tr, shot), style: typography.listCode),
                if (shot.isSoundOnly && ocptShotSummaryOf(tr, shot).isNotEmpty)
                  TextSpan(
                    text: " · ${ocptShotSummaryOf(tr, shot)}",
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  )
                else if (!shot.isSoundOnly && shot.shotSize.isNotEmpty)
                  TextSpan(
                    text: " · ${shot.shotSize}",
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: shot.status == OcptShotStatus.shot ? Text(tr.onSetStatusValidated) : null,
          onTap: () => onShotSelected(shot.id),
        ),
      );
    }

    final other = current as OcptOnSetOtherLine;
    final label = other.label.isEmpty ? ocptShootingBlockKindLabel(tr, other.kind) : other.label;

    return SizedBox(
      height: OcptOnSetMetrics.of(context).medium,
      child: ListTile(
        enabled: false,
        leading: SizedBox(width: 56, child: Text(hour, style: hourStyle)),
        title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        leadingAndTrailingTextStyle: theme.textTheme.bodyMedium,
      ),
    );
  }
}
