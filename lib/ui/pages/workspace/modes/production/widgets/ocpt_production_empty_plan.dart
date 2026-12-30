// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// The centre of a plan holding nothing: a sentence and the two creations.
class OcptProductionEmptyPlan extends StatelessWidget {
  /// Asks for a new task, or null to withhold its button.
  final VoidCallback? onTaskCreationRequested;

  /// Asks for a new milestone, or null to withhold its button.
  final VoidCallback? onMilestoneCreationRequested;

  /// Class constructor
  const OcptProductionEmptyPlan({
    super.key,
    required this.onTaskCreationRequested,
    required this.onMilestoneCreationRequested,
  });

  /// Build the empty plan as a centred column, which scrolls when the room is short.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tr = Tr.of(context);
    final onTask = onTaskCreationRequested;
    final onMilestone = onMilestoneCreationRequested;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.checklist_outlined, size: 56, color: theme.colorScheme.outline),
            const SizedBox(height: 16),
            Text(
              tr.productionEmptyMessage,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (onTask != null)
                  FilledButton(onPressed: onTask, child: Text(tr.productionEmptyTaskAction)),
                if (onMilestone != null)
                  OutlinedButton(
                    onPressed: onMilestone,
                    child: Text(tr.productionEmptyMilestoneAction),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
