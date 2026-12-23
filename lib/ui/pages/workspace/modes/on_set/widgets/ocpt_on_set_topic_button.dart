// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';

/// A topic of a note or a photo: a button [OcptOnSetMetrics.large] high, half the width of the
/// sheet.
class OcptOnSetTopicButton extends StatelessWidget {
  /// The topic.
  final OcptOnSetTopic topic;

  /// Whether it is the topic of the note.
  final bool isSelected;

  /// Called when the button is pressed.
  final VoidCallback onPressed;

  /// Class constructor
  const OcptOnSetTopicButton({
    super.key,
    required this.topic,
    required this.isSelected,
    required this.onPressed,
  });

  /// Build the button, half the width of the sheet less the space between two.
  @override
  Widget build(BuildContext context) {
    final metrics = OcptOnSetMetrics.of(context);
    final theme = Theme.of(context);
    final label = Text(
      ocptOnSetTopicLabel(Tr.of(context), topic),
      maxLines: 2,
      textAlign: TextAlign.center,
    );
    final width = (MediaQuery.sizeOf(context).width.clamp(0, 480) - 24 - metrics.gap) / 2;

    return SizedBox(
      width: width,
      height: metrics.large,
      child: isSelected
          ? FilledButton(
              style: ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context)),
              onPressed: onPressed,
              child: label,
            )
          : OutlinedButton(
              style: ocptOnSetLargeButtonStyle(
                metrics,
                OcptOnSetTypography.of(context),
              ).copyWith(foregroundColor: WidgetStatePropertyAll(theme.colorScheme.onSurface)),
              onPressed: onPressed,
              child: label,
            ),
    );
  }
}
