// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_circled_button.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_round_button.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_verdict_button.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';

/// The verdict row of a take: the verdict rectangles and the round "circled" button.
class OcptOnSetVerdictRow extends StatelessWidget {
  /// The verdicts the row offers, in the order of its buttons.
  static const _verdicts = ocptTakeVerdictChoices;

  /// The room a verdict button takes around its word, its side paddings and its 2 px borders, with
  /// a little slack so that a word measured to the pixel is never pushed to a second line by a
  /// rounding.
  static const _buttonPadding = 2 * ocptOnSetVerdictButtonSidePadding + 4 + 4.0;

  /// The verdict the take carries.
  final OcptTakeVerdict verdict;

  /// Whether the take is circled.
  final bool isCircled;

  /// Called with the verdict pressed.
  final ValueChanged<OcptTakeVerdict> onVerdictSelected;

  /// Called to circle the take or take its circle off.
  final VoidCallback onCircledToggled;

  /// Called to open the legend, by a long press on the circled button.
  final VoidCallback onLegendRequested;

  /// Class constructor
  const OcptOnSetVerdictRow({
    super.key,
    required this.verdict,
    required this.isCircled,
    required this.onVerdictSelected,
    required this.onCircledToggled,
    required this.onLegendRequested,
  });

  /// Build the row.
  @override
  Widget build(BuildContext context) {
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);
    final tr = Tr.of(context);
    final scaler = OcptOnSetTypography.largeScalerOf(context);
    final circled = OcptOnSetCircledButton(
      isCircled: isCircled,
      onPressed: onCircledToggled,
      onLongPressed: onLegendRequested,
    );
    final circledWidth = ocptOnSetRoundDiameterOf(
      context,
      tr.onSetCircled,
      typography.smallLabel.merge(ocptOnSetBoldLabel),
    );
    final buttons = [
      for (final choice in _verdicts)
        OcptOnSetVerdictButton(
          verdict: choice,
          isOn: verdict == choice,
          onPressed: () => onVerdictSelected(choice),
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        // A word of a verdict is never broken: the room of a button is measured against its longest
        // word, and when the buttons do not fit beside the circled one, it goes under them.
        final style = typography.largeLabel.merge(ocptOnSetBoldLabel);
        var wanted = 0.0;
        for (final candidate in _verdicts) {
          var longest = 0.0;
          for (final word in ocptTakeVerdictLabel(tr, candidate).split(' ')) {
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
