// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_take_marks_palette.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/widgets/ocpt_on_set_round_button.dart';

/// The round "circled" button of a take, [OcptOnSetMetrics.large] across: a grey outline and the
/// word while the take is not circled, a thick gold ring while it is.
///
/// With no [onPressed] (the read-only preview) it is a mark to read: the gold ring of a circled
/// take, and nothing for one that is not.
class OcptOnSetCircledButton extends StatelessWidget {
  /// Whether the take is circled.
  final bool isCircled;

  /// Called to circle the take or take its circle off, or null to withhold the gesture.
  final VoidCallback? onPressed;

  /// Called by a long press, to open the legend of the marks, or null for none.
  final VoidCallback? onLongPressed;

  /// Class constructor
  const OcptOnSetCircledButton({
    super.key,
    required this.isCircled,
    required this.onPressed,
    this.onLongPressed,
  });

  /// Build the button as an [OutlinedButton] around the word.
  @override
  Widget build(BuildContext context) {
    final typography = OcptOnSetTypography.of(context);
    final word = Tr.of(context).onSetCircled;
    final label = Text(word, maxLines: 1, softWrap: false, style: ocptOnSetBoldLabel);
    final diameter = ocptOnSetRoundDiameterOf(
      context,
      word,
      typography.smallLabel.merge(ocptOnSetBoldLabel),
    );
    final press = onPressed;
    if (press == null) {
      return isCircled
          ? SizedBox.square(
              dimension: diameter,
              child: DecoratedBox(
                decoration: const ShapeDecoration(
                  shape: CircleBorder(
                    side: BorderSide(color: Color(ocptCircledGoldColor), width: 4),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Center(child: label),
                ),
              ),
            )
          : const SizedBox.shrink();
    }

    return OutlinedButton(
      style:
          ocptOnSetCircledButtonStyle(
            Theme.of(context),
            OcptOnSetMetrics.of(context),
            typography,
            isCircled: isCircled,
          ).copyWith(
            minimumSize: WidgetStatePropertyAll(Size.square(diameter)),
            maximumSize: WidgetStatePropertyAll(Size.square(diameter)),
          ),
      onPressed: press,
      onLongPress: onLongPressed,
      child: Padding(padding: const EdgeInsets.all(4), child: label),
    );
  }
}
