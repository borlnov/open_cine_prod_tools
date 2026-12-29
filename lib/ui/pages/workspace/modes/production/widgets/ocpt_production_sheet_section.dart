// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// A part of a sheet of the production mode: its label, set as a field's, over its content.
class OcptProductionSheetSection extends StatelessWidget {
  /// The label, upper-cased for display.
  final String label;

  /// The content under the label.
  final Widget child;

  /// Class constructor
  const OcptProductionSheetSection({super.key, required this.label, required this.child});

  /// Build the section as a [Column].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label.toUpperCase(),
          style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        child,
      ],
    );
  }
}
