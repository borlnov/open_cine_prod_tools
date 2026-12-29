// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// A field of the production mode's sheets that is typed into, written after a pause.
enum OcptProductionTextField {
  /// The title of a task.
  taskTitle(table: "tasks", column: "title"),

  /// The description of a task.
  taskDescription(table: "tasks", column: "description"),

  /// The name of a milestone.
  milestoneName(table: "milestones", column: "name"),

  /// The description of a milestone.
  milestoneDescription(table: "milestones", column: "description");

  /// The SQL name of the table holding the field.
  final String table;

  /// The Dart name of the column holding the field.
  final String column;

  /// Class constructor
  const OcptProductionTextField({required this.table, required this.column});
}
