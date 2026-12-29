// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';

/// One milestone, a date that holds the project, as the production mode reads it.
class OcptMilestone extends Equatable {
  /// The id of the milestone.
  final String id;

  /// The name of the milestone, as typed.
  final String name;

  /// The calendar day the milestone falls on.
  final DateTime date;

  /// What the milestone is about.
  final String description;

  /// Class constructor
  const OcptMilestone({
    required this.id,
    required this.name,
    required this.date,
    required this.description,
  });

  /// Build an [OcptMilestone] from its stored [row].
  factory OcptMilestone.fromRow(OcptMilestoneRow row) =>
      OcptMilestone(id: row.id, name: row.name, date: row.date, description: row.description);

  /// Get a string representation of the object, useful for debugging and logging.
  @override
  String toString() => "OcptMilestone(id: $id, date: $date)";

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [id, name, date, description];
}
