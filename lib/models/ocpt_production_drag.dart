// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:equatable/equatable.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_drag_handle.dart';

/// A gesture in progress on the production's timeline: a bar, or a milestone, being dragged.
///
/// A milestone holds its one day as both the start and the deadline.
class OcptProductionDrag extends Equatable {
  /// The id of the task or of the milestone held.
  final String rowId;

  /// Whether [rowId] names a milestone.
  final bool isMilestone;

  /// The part held.
  final OcptProductionDragHandle handle;

  /// The dates the project held when the gesture began, which its write is chosen from.
  final OcptTaskDates stored;

  /// The dates the bar showed when the gesture began.
  final OcptTaskDates origin;

  /// The dates the bar shows now.
  final OcptTaskDates dates;

  /// Class constructor
  const OcptProductionDrag({
    required this.rowId,
    required this.isMilestone,
    required this.handle,
    required this.stored,
    required this.origin,
    required this.dates,
  });

  /// Copy this gesture, its bar now showing [dates].
  OcptProductionDrag copyWithDates(OcptTaskDates dates) => OcptProductionDrag(
    rowId: rowId,
    isMilestone: isMilestone,
    handle: handle,
    stored: stored,
    origin: origin,
    dates: dates,
  );

  /// List the fields that decide equality.
  @override
  List<Object?> get props => [rowId, isMilestone, handle, stored, origin, dates];
}
