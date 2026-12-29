// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';

/// The words marking a task late, or due after its milestone.
class OcptProductionPill extends StatelessWidget {
  /// The words.
  final String label;

  /// The colour of the outline and the tint.
  final Color color;

  /// Class constructor
  const OcptProductionPill({super.key, required this.label, required this.color});

  /// Build the pill as a [Container].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      constraints: const BoxConstraints(maxWidth: 104),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurface),
      ),
    );
  }
}
