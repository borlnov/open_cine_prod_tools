// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_sheet_frame.dart';

/// The short sheet asking, once a corrected number is left, whether the takes that follow it on the
/// same reel move by the same gap.
///
/// It has no way out but its two answers, so that the question is never left pending.
class OcptOnSetShiftSheet extends StatelessWidget {
  /// How many later takes the shift would move.
  final int laterCount;

  /// Called with whether the later takes are shifted.
  final ValueChanged<bool> onAnswered;

  /// Class constructor
  const OcptOnSetShiftSheet({super.key, required this.laterCount, required this.onAnswered});

  /// Build the sheet as a [Column]: the question, its explanation, the two buttons.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final style = ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context));
    // Nothing but the two answers leaves the question: no scrim, drag or back closes the sheet.
    OcptOnSetSheetScope.maybeOf(context)?.lock();

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: metrics.gap,
        children: [
          Text(
            tr.onSetShiftQuestion(laterCount),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
          Text(
            tr.onSetShiftExplanation,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          SizedBox(height: metrics.gap),
          FilledButton(
            style: style,
            onPressed: () => onAnswered(true),
            child: Text(tr.onSetShiftAction),
          ),
          OutlinedButton(
            style: style,
            onPressed: () => onAnswered(false),
            child: Text(tr.onSetShiftOnlyThisAction),
          ),
        ],
      ),
    );
  }
}
