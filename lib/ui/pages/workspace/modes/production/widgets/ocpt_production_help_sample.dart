// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

/// The day the drawings of the production help are set on.
final DateTime ocptProductionHelpToday = DateTime(2026, 9, 14);

/// Make the sample milestone of the drawings, as the text of [tr] names it.
OcptMilestone ocptProductionHelpMilestone(Tr tr) => OcptMilestone(
  id: "help-milestone",
  name: tr.productionHelpSampleMilestone,
  date: DateTime(2026, 9, 28),
  description: "",
);

/// Make a sample task of the drawings, of [title] and [status], due [deadline].
OcptTask ocptProductionHelpTask({
  required String title,
  required OcptTaskStatus status,
  required DateTime deadline,
}) => OcptTask(
  id: "help-${status.name}",
  title: title,
  description: "",
  startDate: ocptProductionHelpToday,
  deadline: deadline,
  status: status,
  milestoneId: "help-milestone",
  assigneeIds: const [],
);
