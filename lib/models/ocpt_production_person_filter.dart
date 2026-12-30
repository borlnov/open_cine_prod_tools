// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';

/// Which tasks the production mode shows, by who takes them on.
sealed class OcptProductionPersonFilter extends Equatable {
  /// Class constructor
  const OcptProductionPersonFilter();

  /// Tell whether [task] is shown under this filter.
  bool matches(OcptTask task);

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [];
}

/// Every task, whoever takes it on.
class OcptProductionEveryoneFilter extends OcptProductionPersonFilter {
  /// Class constructor
  const OcptProductionEveryoneFilter();

  /// Tell whether [task] is shown: always.
  @override
  bool matches(OcptTask task) => true;
}

/// The tasks nobody takes on.
class OcptProductionUnassignedFilter extends OcptProductionPersonFilter {
  /// Class constructor
  const OcptProductionUnassignedFilter();

  /// Tell whether nobody takes [task] on.
  @override
  bool matches(OcptTask task) => task.assigneeIds.isEmpty;
}

/// The tasks one person takes on.
class OcptProductionAssigneeFilter extends OcptProductionPersonFilter {
  /// The id of the person.
  final String personId;

  /// Class constructor
  const OcptProductionAssigneeFilter(this.personId);

  /// Tell whether the person takes [task] on.
  @override
  bool matches(OcptTask task) => task.assigneeIds.contains(personId);

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [personId];
}
