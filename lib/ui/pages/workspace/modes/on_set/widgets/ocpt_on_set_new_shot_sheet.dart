// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_list_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_footer.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_header.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The sheet adding a shot during the shoot: the code the shot will get, the sequence it joins,
/// whether it takes over the current shot, and the one or two ways to add it.
///
/// Every callback that writes is null under a read-only preview, and the matching control is then
/// withheld.
class OcptOnSetNewShotSheet extends StatelessWidget {
  /// The code the new shot will get, such as `2/5`.
  final String code;

  /// The amber line warning that another device just added a shot to the sequence, or null.
  final String? warning;

  /// The line naming the sequence the shot joins.
  final String sequenceLabel;

  /// Called to pick another sequence, or null to withhold the line's gesture.
  final VoidCallback? onSequencesRequested;

  /// The text of the take-over line, or null when there is no current shot to take over.
  final String? takeOverLabel;

  /// Whether the take-over line is ticked.
  final bool isTakeOver;

  /// Called to tick or untick the take-over line, or null to withhold it.
  final VoidCallback? onTakeOverToggled;

  /// Called to add the shot after the current one and leave the current shot as it is, or null.
  final VoidCallback? onForLaterRequested;

  /// Called to add the shot after the current one and make it the current shot, or null to leave
  /// the button out: only the roles that designate the shot being shot have it.
  final VoidCallback? onNowRequested;

  /// Called when the sheet is closed.
  final VoidCallback onClosed;

  /// Class constructor
  const OcptOnSetNewShotSheet({
    super.key,
    required this.code,
    required this.warning,
    required this.sequenceLabel,
    required this.onSequencesRequested,
    required this.takeOverLabel,
    required this.isTakeOver,
    required this.onTakeOverToggled,
    required this.onForLaterRequested,
    required this.onNowRequested,
    required this.onClosed,
  });

  /// Build the sheet as a [Column]: the header, the body and the footer holding the two buttons.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);
    final warningColor = ocptWarningColor(context);
    final takeOver = takeOverLabel;
    final style = ocptOnSetLargeButtonStyle(metrics, typography);

    return Column(
      children: [
        OcptOnSetSheetHeader(title: tr.onSetNewShotTitle, onClosed: onClosed),
        Expanded(
          child: ListView(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: metrics.gap),
            children: [
              Padding(
                padding: EdgeInsets.symmetric(vertical: metrics.gap),
                child: Text(
                  code,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.displayMedium?.merge(typography.shotCode),
                ),
              ),
              if (warning != null)
                Padding(
                  padding: EdgeInsets.only(bottom: metrics.gap),
                  child: Row(
                    spacing: 8,
                    children: [
                      Icon(Icons.warning_amber_rounded, color: warningColor),
                      Expanded(
                        child: Text(
                          warning!,
                          style: theme.textTheme.bodyMedium?.copyWith(color: warningColor),
                        ),
                      ),
                    ],
                  ),
                ),
              OcptOnSetListRow(
                sideMargin: 0,
                title: Text(sequenceLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: const Icon(Icons.chevron_right),
                onTap: onSequencesRequested,
              ),
              if (takeOver != null)
                OcptOnSetListRow(
                  sideMargin: 0,
                  leading: Checkbox(
                    value: isTakeOver,
                    onChanged: onTakeOverToggled == null ? null : (_) => onTakeOverToggled!(),
                  ),
                  title: Text(takeOver, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: onTakeOverToggled,
                ),
            ],
          ),
        ),
        OcptOnSetSheetFooter(
          child: Row(
            spacing: metrics.gap,
            children: [
              Expanded(
                // Alone in the footer, it is the one thing to press and takes the filled look.
                child: onNowRequested == null
                    ? FilledButton(
                        style: style,
                        onPressed: onForLaterRequested,
                        child: Text(tr.onSetNewShotForLater, maxLines: 1),
                      )
                    : OutlinedButton(
                        style: style,
                        onPressed: onForLaterRequested,
                        child: Text(tr.onSetNewShotForLater, maxLines: 1),
                      ),
              ),
              if (onNowRequested != null)
                Expanded(
                  child: FilledButton(
                    style: style,
                    onPressed: onNowRequested,
                    child: Text(tr.onSetNewShotNow, maxLines: 1),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
