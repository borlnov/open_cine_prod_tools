// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';

/// Build the entries of the menu the `New` control opens: a task, or a milestone.
List<Widget> ocptProductionNewMenuEntries(
  Tr tr, {
  required VoidCallback onTaskCreationRequested,
  required VoidCallback onMilestoneCreationRequested,
}) => [
  MenuItemButton(
    leadingIcon: const Icon(Icons.task_alt, size: 16),
    onPressed: onTaskCreationRequested,
    child: Text(tr.productionNewTaskAction),
  ),
  MenuItemButton(
    leadingIcon: const Icon(Icons.diamond_outlined, size: 16),
    onPressed: onMilestoneCreationRequested,
    child: Text(tr.productionNewMilestoneAction),
  ),
];
