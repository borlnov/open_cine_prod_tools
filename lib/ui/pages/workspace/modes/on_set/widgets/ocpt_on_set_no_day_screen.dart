// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_metrics.dart';
import 'package:open_cine_prod_tools/constants/ocpt_on_set_typography.dart';
import 'package:open_cine_prod_tools/constants/ocpt_theme.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// The screen of the on-set mode while the project has no shooting day: no shot can be designated
/// without one, so it only sends to the schedule, where days are planned.
class OcptOnSetNoDayScreen extends StatelessWidget {
  /// Called when the button is pressed.
  final VoidCallback onOpenScheduleRequested;

  /// Class constructor
  const OcptOnSetNoDayScreen({super.key, required this.onOpenScheduleRequested});

  /// Build the screen as a [Column] centred in its parent.
  @override
  Widget build(BuildContext context) {
    final tr = Tr.of(context);
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 16,
        children: [
          Icon(Icons.event_busy_outlined, size: 48, color: theme.colorScheme.onSurfaceVariant),
          Text(tr.onSetNoDayTitle, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: ocptOnSetLargeButtonStyle(
                OcptOnSetMetrics.of(context),
                OcptOnSetTypography.of(context),
              ),
              onPressed: onOpenScheduleRequested,
              child: Text(tr.onSetOpenSchedule),
            ),
          ),
        ],
      ),
    );
  }
}
