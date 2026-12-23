// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// The destructive action an inspector or a sheet carries at its very bottom — `Delete this person`
/// and the other three resources sheets, `Delete shot` in the shot list's inspector.
///
/// It only asks: the question itself is an `OcptConfirmDialog`, shown by the mode, so the panel
/// stays unaware of how the answer is obtained and every deletion in the app is confirmed the same
/// way. The action only ever renders when the panel may be written to, so it takes a plain non-null
/// callback rather than a nullable one.
///
/// It is a **solid, error-filled** button — the same `error`/`onError` fill `OcptConfirmDialog`
/// gives its own destructive confirm — rather than a plain text button, so the one irreversible
/// action on the panel reads as such at a glance instead of hiding among the fields above it.
class OcptDeleteAction extends StatelessWidget {
  /// The action's own label, e.g. `Delete this location`.
  final String label;

  /// Called when the action is clicked, before anything is deleted: the confirmation the caller
  /// opens is what decides.
  final VoidCallback onDeleteRequested;

  /// Class constructor
  const OcptDeleteAction({super.key, required this.label, required this.onDeleteRequested});

  /// Build the delete action as an [Align].
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Align(
      alignment: Alignment.centerRight,
      child: FilledButton(
        onPressed: onDeleteRequested,
        style: FilledButton.styleFrom(
          backgroundColor: colorScheme.error,
          foregroundColor: colorScheme.onError,
        ),
        child: Text(label),
      ),
    );
  }
}
