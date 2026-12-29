// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';

/// Get the word of the task status [status].
String ocptTaskStatusLabel(Tr tr, OcptTaskStatus status) => switch (status) {
  OcptTaskStatus.toDo => tr.productionTaskStatusToDo,
  OcptTaskStatus.inProgress => tr.productionTaskStatusInProgress,
  OcptTaskStatus.done => tr.productionTaskStatusDone,
};
