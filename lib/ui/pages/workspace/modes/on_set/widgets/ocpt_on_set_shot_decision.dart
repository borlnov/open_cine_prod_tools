// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';

/// What the crew decides about the shot as a whole, under the take: validate it, take its
/// validation back, redo it, or make the shot looked at the current one.
///
/// A shot viewed without being the current one offers to become it; the current one that is not
/// validated offers to be validated; a validated one offers to undo its validation and to redo it.
/// A decision that writes is withheld, not disabled, when its callback is null (the read-only
/// preview); [isOffered] tells whether any of them is left to show.
class OcptOnSetShotDecision extends StatelessWidget {
  /// The shot the decision is about.
  final OcptShot shot;

  /// Whether the shot is viewed rather than the one being shot.
  final bool isConsulted;

  /// Called to validate the shot, or null to withhold the gesture.
  final VoidCallback? onValidateRequested;

  /// Called to take the validation back, or null to withhold the gesture.
  final VoidCallback? onUndoRequested;

  /// Called to say the shot is to be redone, or null to withhold the gesture.
  final VoidCallback? onRedoRequested;

  /// Called to make the viewed shot the current one, or null to withhold the gesture.
  final VoidCallback? onMakeCurrentRequested;

  /// Whether the decision is the main thing to do on the screen: no shot is being shot, so making
  /// the viewed shot the current one is drawn filled, and its body puts it first.
  final bool isPrimary;

  /// Tell whether the decision has something to show.
  bool get isOffered => isConsulted
      ? onMakeCurrentRequested != null
      : (!_isValidated && onValidateRequested != null) ||
            (_isValidated && (onUndoRequested != null || onRedoRequested != null));

  /// Tell whether the shot is validated.
  bool get _isValidated => shot.status == OcptShotStatus.shot;

  /// Class constructor
  const OcptOnSetShotDecision({
    super.key,
    required this.shot,
    required this.isConsulted,
    required this.onValidateRequested,
    required this.onUndoRequested,
    required this.onRedoRequested,
    required this.onMakeCurrentRequested,
    this.isPrimary = false,
  });

  /// Build the decisions as a [Column] of buttons.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final metrics = OcptOnSetMetrics.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: metrics.gap,
      children: [
        if (isConsulted && onMakeCurrentRequested != null)
          _OcptOnSetLargeButton(
            label: tr.onSetMakeCurrent,
            onPressed: onMakeCurrentRequested!,
            isFilled: isPrimary,
          )
        else if (!isConsulted && !_isValidated && onValidateRequested != null)
          _OcptOnSetLargeButton(
            label: shot.isSoundOnly ? tr.onSetSoundOnlyValidate : tr.onSetValidateShot,
            onPressed: onValidateRequested!,
          ),
        if (!isConsulted && _isValidated && onUndoRequested != null)
          OutlinedButton(onPressed: onUndoRequested, child: Text(tr.onSetUndoValidation)),
        if (!isConsulted && _isValidated && onRedoRequested != null)
          OutlinedButton(onPressed: onRedoRequested, child: Text(tr.onSetRedoShot)),
      ],
    );
  }
}

/// The full-width decision button, [OcptOnSetMetrics.large] high: an outline in the accent, so that
/// the one filled button of the screen stays the central gesture.
class _OcptOnSetLargeButton extends StatelessWidget {
  /// The label of the button.
  final String label;

  /// Called when the button is pressed.
  final VoidCallback onPressed;

  /// Whether the button is the one filled button of the screen.
  final bool isFilled;

  /// Class constructor
  const _OcptOnSetLargeButton({
    required this.label,
    required this.onPressed,
    this.isFilled = false,
  });

  /// Build the button as an [OutlinedButton], or a [FilledButton] when it is the main one,
  /// stretched to the width of its parent.
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (isFilled) {
      return SizedBox(
        width: double.infinity,
        child: FilledButton(
          style: ocptOnSetLargeButtonStyle(
            OcptOnSetMetrics.of(context),
            OcptOnSetTypography.of(context),
          ),
          onPressed: onPressed,
          child: Text(label, textAlign: TextAlign.center),
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        style:
            ocptOnSetLargeButtonStyle(
              OcptOnSetMetrics.of(context),
              OcptOnSetTypography.of(context),
            ).copyWith(
              backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
              foregroundColor: WidgetStatePropertyAll(scheme.primary),
              side: WidgetStatePropertyAll(BorderSide(color: scheme.primary, width: 2)),
            ),
        onPressed: onPressed,
        child: Text(label, textAlign: TextAlign.center),
      ),
    );
  }
}
