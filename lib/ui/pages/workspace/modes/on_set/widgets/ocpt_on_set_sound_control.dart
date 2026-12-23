// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// The two-position control saying whether a take has sound: `With sound` and `Without sound`, one
/// large button each, the position that holds being the filled one.
///
/// A shot planned without sound opens the take on `Without sound`, with a grey line under the
/// control saying so. Under a read-only preview [onChanged] is null and the control only shows.
class OcptOnSetSoundControl extends StatelessWidget {
  /// Whether the take has sound.
  final bool hasSound;

  /// Whether the shot of the take is planned without sound in the shot list.
  final bool isPlannedWithoutSound;

  /// Called with the position pressed when it is not the one that holds, or null to withhold the
  /// gesture.
  final ValueChanged<bool>? onChanged;

  /// Class constructor
  const OcptOnSetSoundControl({
    super.key,
    required this.hasSound,
    required this.isPlannedWithoutSound,
    required this.onChanged,
  });

  /// Build the control as a [Column]: the two positions, then the grey line when it applies.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final metrics = OcptOnSetMetrics.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: metrics.gap,
      children: [
        Row(
          spacing: metrics.gap,
          children: [
            Expanded(
              child: _OcptOnSetSoundPosition(
                label: tr.onSetSoundWith,
                isOn: hasSound,
                onPressed: _pressOf(true),
              ),
            ),
            Expanded(
              child: _OcptOnSetSoundPosition(
                label: tr.onSetSoundWithout,
                isOn: !hasSound,
                onPressed: _pressOf(false),
              ),
            ),
          ],
        ),
        if (isPlannedWithoutSound)
          Text(
            tr.onSetSoundPlanned,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
      ],
    );
  }

  /// Get what pressing the position [position] does: nothing when it holds already, and no gesture
  /// at all when the control is withheld.
  VoidCallback? _pressOf(bool position) {
    final callback = onChanged;
    if (callback == null) {
      return null;
    }

    return hasSound == position ? () {} : () => callback(position);
  }
}

/// One position of the sound control: filled when it is the one that holds.
class _OcptOnSetSoundPosition extends StatelessWidget {
  /// The word of the position.
  final String label;

  /// Whether the position is the one that holds.
  final bool isOn;

  /// Called when the position is pressed, or null when the gesture is withheld.
  final VoidCallback? onPressed;

  /// Class constructor
  const _OcptOnSetSoundPosition({required this.label, required this.isOn, required this.onPressed});

  /// Build the position as a large button.
  @override
  Widget build(BuildContext context) {
    final metrics = OcptOnSetMetrics.of(context);
    final style = ocptOnSetLargeButtonStyle(metrics, OcptOnSetTypography.of(context));
    final text = Text(
      label,
      maxLines: 2,
      textAlign: TextAlign.center,
      overflow: TextOverflow.ellipsis,
      style: ocptOnSetBoldLabel,
    );

    return isOn
        ? FilledButton(style: style, onPressed: onPressed, child: text)
        : OutlinedButton(style: style, onPressed: onPressed, child: text);
  }
}
