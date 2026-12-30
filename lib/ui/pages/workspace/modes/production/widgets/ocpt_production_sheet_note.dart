// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart' as ocpt_theme;
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_warning_color.dart';

/// The alpha of the tint behind a note.
const double _ocptNoteTintAlpha = 0.12;

/// A remark a task's sheet makes about its dates, on a tinted background.
class OcptProductionSheetNote extends StatelessWidget {
  /// The remark.
  final String message;

  /// Whether the remark says the task is late, rather than merely warns.
  final bool isError;

  /// Class constructor
  const OcptProductionSheetNote({super.key, required this.message, required this.isError});

  /// Build the note as a [Container].
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isError ? theme.colorScheme.error : ocptWarningColor(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: _ocptNoteTintAlpha),
        borderRadius: BorderRadius.circular(ocpt_theme.ocptRadiusMedium),
      ),
      child: Text(message, style: theme.textTheme.bodySmall?.copyWith(color: color)),
    );
  }
}
