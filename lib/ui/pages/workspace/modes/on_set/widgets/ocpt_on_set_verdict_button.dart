// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';

/// One verdict rectangle: filled with the colour of its verdict while it is the take's, an outline
/// otherwise, and always carrying the word.
class OcptOnSetVerdictButton extends StatelessWidget {
  /// The verdict the button gives.
  final OcptTakeVerdict verdict;

  /// Whether the take carries this verdict.
  final bool isOn;

  /// Called when the button is pressed, or null to withhold the gesture.
  final VoidCallback? onPressed;

  /// Class constructor
  const OcptOnSetVerdictButton({
    super.key,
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
    final label = Text(
      ocptTakeVerdictLabel(tr, verdict),
      maxLines: 2,
      textAlign: TextAlign.center,
      overflow: TextOverflow.ellipsis,
      textScaler: OcptOnSetTypography.largeScalerOf(context),
      style: ocptOnSetBoldLabel,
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
