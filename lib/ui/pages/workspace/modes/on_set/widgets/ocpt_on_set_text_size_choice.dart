// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';

/// The choice of the size of the text of the on-set mode: one button per size, the chosen one lit.
///
/// The three buttons share a line while the longest word of their labels fits in each; when one
/// does not (the largest text size on a narrow phone), they stack in a column, one under the other,
/// so that a word is never cut in the middle. The day sheet and the help of the mode draw the same
/// choice.
class OcptOnSetTextSizeChoice extends StatelessWidget {
  /// The side padding of a button, in logical pixels.
  static const double _buttonSidePadding = 8;

  /// The room a button takes around its word: its side paddings, its borders and a little slack so
  /// that a word measured to the pixel is not pushed to a second line by a rounding.
  static const double _buttonPadding = 2 * _buttonSidePadding + 2 + 4;

  /// The size chosen.
  final OcptOnSetTextSize textSize;

  /// Called with the size pressed.
  final ValueChanged<OcptOnSetTextSize> onSelected;

  /// Class constructor
  const OcptOnSetTextSizeChoice({super.key, required this.textSize, required this.onSelected});

  /// Build the buttons as a [Row], or as a [Column] when a word of a label does not fit its button.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);
    final typography = OcptOnSetTypography.of(context);
    final scheme = Theme.of(context).colorScheme;
    final scaler = MediaQuery.textScalerOf(context);
    final labelStyle = typography.smallLabel.merge(ocptOnSetBoldLabel);
    final style = ocptOnSetSmallLabelStyle(typography)
        .copyWith(padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)));

    _OcptOnSetTextSizeButton button(OcptOnSetTextSize size) => _OcptOnSetTextSizeButton(
      style: size == textSize ? ocptOnSetSelectedButtonStyle(scheme).merge(style) : style,
      onPressed: () => onSelected(size),
      label: _labelOf(tr, size),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        var wanted = 0.0;
        for (final size in OcptOnSetTextSize.values) {
          for (final word in _labelOf(tr, size).split(' ')) {
            wanted = math.max(wanted, ocptOnSetTextWidthOf(word, labelStyle, scaler));
          }
        }
        final sizes = OcptOnSetTextSize.values;
        final rowWidth =
            sizes.length * (wanted + _buttonPadding) + (sizes.length - 1) * metrics.gap;
        if (rowWidth <= constraints.maxWidth) {
          return Row(
            spacing: metrics.gap,
            children: [for (final size in sizes) Expanded(child: button(size))],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: metrics.gap,
          children: [for (final size in sizes) button(size)],
        );
      },
    );
  }

  /// Get the label of [size].
  String _labelOf(Tr tr, OcptOnSetTextSize size) => switch (size) {
    OcptOnSetTextSize.normal => tr.onSetTextSizeNormal,
    OcptOnSetTextSize.large => tr.onSetTextSizeLarge,
    OcptOnSetTextSize.extraLarge => tr.onSetTextSizeExtraLarge,
  };
}

/// One button of [OcptOnSetTextSizeChoice]: the label of a size, centred.
class _OcptOnSetTextSizeButton extends StatelessWidget {
  /// The style of the button.
  final ButtonStyle style;

  /// Called when the button is pressed.
  final VoidCallback onPressed;

  /// The label of the size.
  final String label;

  /// Class constructor
  const _OcptOnSetTextSizeButton({
    required this.style,
    required this.onPressed,
    required this.label,
  });

  /// Build the button.
  @override
  Widget build(BuildContext context) => OutlinedButton(
    style: style,
    onPressed: onPressed,
    child: Text(label, textAlign: TextAlign.center),
  );
}
