// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:intl/intl.dart' show DateFormat;
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_resources_labels.dart';

/// Get the day [day] in words of [locale], short, with its year when it is not that of [today].
String ocptProductionDayLabel(String locale, DateTime day, {required DateTime today}) =>
    (day.year == today.year ? DateFormat.MMMd(locale) : DateFormat.yMMMd(locale)).format(day);

/// Get the word of the task status [status].
String ocptTaskStatusLabel(Tr tr, OcptTaskStatus status) => switch (status) {
  OcptTaskStatus.toDo => tr.productionTaskStatusToDo,
  OcptTaskStatus.inProgress => tr.productionTaskStatusInProgress,
  OcptTaskStatus.done => tr.productionTaskStatusDone,
};

/// Get the title of [task], or what stands for it when it has none.
String ocptTaskTitleLabel(Tr tr, OcptTask task) =>
    task.title.isEmpty ? tr.productionUnnamedTask : task.title;

/// Get the name of [milestone], or what stands for it when it has none.
String ocptMilestoneNameLabel(Tr tr, OcptMilestone milestone) =>
    milestone.name.isEmpty ? tr.productionUnnamedMilestone : milestone.name;

/// Get the name of [person], or what stands for it when they have none.
String ocptProductionPersonLabel(Tr tr, OcptPerson person) =>
    person.displayName.isEmpty ? tr.resourcesUnnamedPerson : person.displayName;

/// Get the positions of [person], joined, or an empty string when they hold none.
String ocptProductionPersonPositions(Tr tr, OcptPerson person) => person.positions
    .map(
      (position) => position.positionId.isEmpty
          ? position.customLabel
          : ocptCrewPositionLabel(tr, position.positionId),
    )
    .where((label) => label.isNotEmpty)
    .join(", ");
