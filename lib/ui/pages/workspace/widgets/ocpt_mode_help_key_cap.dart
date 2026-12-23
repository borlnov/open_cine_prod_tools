// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// A key of the keyboard as the drawings of the help of a mode show it: its name in a small raised
/// box, on a theme-coloured surface so that it reads on the dialog and on a white sheet alike.
///
/// It is a picture of a key and answers nothing; the dialog draws every drawing without any
/// gesture reaching it.
class OcptModeHelpKeyCap extends StatelessWidget {
  /// The name written on the key.
  final String label;

  /// Class constructor
  const OcptModeHelpKeyCap({super.key, required this.label});

  /// Build the key as a bordered box around its name.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(5),
        boxShadow: [BoxShadow(color: scheme.outline, offset: const Offset(0, 1.5))],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Text(
          label,
          maxLines: 1,
          style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurface),
        ),
      ),
    );
  }
}
