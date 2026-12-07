// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_shot.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';

/// The body of the on-set mode under the shot banner: what the crew does with the shot.
///
/// A shot has no take to show yet, so the body says so and offers the one gesture a shot has: to
/// validate it. A validated shot offers to undo its validation and to redo it; a shot viewed
/// without being the current one offers to become it. A gesture that writes is withheld, not
/// disabled, when its callback is null (the read-only preview).
class OcptOnSetBody extends StatelessWidget {
  /// The shot the body is about.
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

  /// Class constructor
  const OcptOnSetBody({
    super.key,
    required this.shot,
    required this.isConsulted,
    required this.onValidateRequested,
    required this.onUndoRequested,
    required this.onRedoRequested,
    required this.onMakeCurrentRequested,
  });

  /// Build the body as a [Column].
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);
    final isValidated = shot.status == OcptShotStatus.shot;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        spacing: OcptOnSetMetrics.of(context).gap,
        children: [
          Expanded(
            child: Center(
              child: Text(
                tr.onSetNoTake,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          if (isConsulted && onMakeCurrentRequested != null)
            _OcptOnSetLargeButton(label: tr.onSetMakeCurrent, onPressed: onMakeCurrentRequested!)
          else if (!isConsulted && !isValidated && onValidateRequested != null)
            _OcptOnSetLargeButton(label: tr.onSetValidateShot, onPressed: onValidateRequested!),
          if (!isConsulted && isValidated && onUndoRequested != null)
            OutlinedButton(onPressed: onUndoRequested, child: Text(tr.onSetUndoValidation)),
          if (!isConsulted && isValidated && onRedoRequested != null)
            OutlinedButton(onPressed: onRedoRequested, child: Text(tr.onSetRedoShot)),
        ],
      ),
    );
  }
}

/// The full-width decision button of the on-set body, [OcptOnSetMetrics.large] high.
class _OcptOnSetLargeButton extends StatelessWidget {
  /// The label of the button.
  final String label;

  /// Called when the button is pressed.
  final VoidCallback onPressed;

  /// Class constructor
  const _OcptOnSetLargeButton({required this.label, required this.onPressed});

  /// Build the button as a [FilledButton] stretched to the width of its parent.
  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      style: ocptOnSetLargeButtonStyle(OcptOnSetMetrics.of(context)),
      onPressed: onPressed,
      child: Text(label),
    ),
  );
}
