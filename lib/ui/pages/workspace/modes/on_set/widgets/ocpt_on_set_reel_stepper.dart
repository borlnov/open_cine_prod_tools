// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_trailing_number.dart';

/// The label of a reel in large type with a stepper on each side to correct it, then a grey line
/// saying what the reel does with its first file: the part the sheet opening a new reel and the
/// sheet changing a card share.
///
/// A recorder has no stepper, since its folders are named after the day. The label is the parent's
/// to keep: the stepper reports the corrected one through [onChanged].
class OcptOnSetReelStepper extends StatelessWidget {
  /// The label of the reel as it stands.
  final String label;

  /// The grey line under the label.
  final String note;

  /// Whether the label is stepped: a camera's reel is, a recorder's folder is not.
  final bool hasStepper;

  /// Called with the label once a stepper moved it.
  final ValueChanged<String> onChanged;

  /// Class constructor
  const OcptOnSetReelStepper({
    super.key,
    required this.label,
    required this.note,
    required this.hasStepper,
    required this.onChanged,
  });

  /// Build the stepper and its line as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);
    final squareStyle = ocptOnSetLargeButtonStyle(metrics, typography).copyWith(
      maximumSize: WidgetStatePropertyAll(Size.square(metrics.large)),
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: metrics.large,
          child: Row(
            spacing: metrics.gap,
            children: [
              if (hasStepper)
                Tooltip(
                  message: tr.onSetNewReelLessTooltip,
                  child: OutlinedButton(
                    style: squareStyle,
                    onPressed: () => onChanged(ocptShiftTrailingNumber(label, -1)),
                    child: const Icon(Icons.remove),
                  ),
                ),
              Expanded(
                child: Center(
                  child: Text(
                    label,
                    style: theme.textTheme.headlineSmall?.merge(typography.takeTitle),
                  ),
                ),
              ),
              if (hasStepper)
                Tooltip(
                  message: tr.onSetNewReelMoreTooltip,
                  child: OutlinedButton(
                    style: squareStyle,
                    onPressed: () => onChanged(ocptShiftTrailingNumber(label, 1)),
                    child: const Icon(Icons.add),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(height: metrics.gap),
        Text(
          note,
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
