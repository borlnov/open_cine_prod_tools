// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_drag.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_timeline_place.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';

/// The state of `OcptProductionTimelineBloc`: the folded groups, the gesture in progress, the
/// dates written and not read back yet, and where the view was left.
class OcptProductionTimelineState extends BlocStateForMixin<OcptProductionTimelineState> {
  /// The ids of the folded milestones, null naming the group of the tasks that have none.
  final Set<String?> collapsedMilestoneIds;

  /// The gesture in progress, or null.
  final OcptProductionDrag? drag;

  /// The dates dropped and not read back yet, by the id of their task or milestone.
  final Map<String, OcptTaskDates> heldDates;

  /// The ids of [heldDates] whose write landed but could not be read back.
  final Set<String> unreadRowIds;

  /// Where the view was when it last left the tree, or null when it never did.
  final OcptProductionTimelinePlace? place;

  /// The last move of the selection that needs no answer from a view, because one answered it or
  /// it was made while the board was shown.
  final int answeredSelectionEpoch;

  /// Class constructor
  const OcptProductionTimelineState({
    required this.collapsedMilestoneIds,
    required this.drag,
    required this.heldDates,
    required this.unreadRowIds,
    required this.place,
    required this.answeredSelectionEpoch,
  });

  /// Build the state of a bloc that holds nothing.
  const OcptProductionTimelineState.init()
    : collapsedMilestoneIds = const {},
      drag = null,
      heldDates = const {},
      unreadRowIds = const {},
      place = null,
      answeredSelectionEpoch = 0;

  /// Get the dates the row [rowId] shows while they differ from the plan's: those of the gesture,
  /// otherwise those dropped, or null.
  OcptTaskDates? previewOf(String rowId) => drag?.rowId == rowId ? drag?.dates : heldDates[rowId];

  /// {@macro act_flutter_utility.BlocStateForMixin.copyWith}
  ///
  /// [drag] goes back to null through [forceDragValue].
  @override
  OcptProductionTimelineState copyWith({
    Set<String?>? collapsedMilestoneIds,
    OcptProductionDrag? drag,
    bool forceDragValue = false,
    Map<String, OcptTaskDates>? heldDates,
    Set<String>? unreadRowIds,
    OcptProductionTimelinePlace? place,
    int? answeredSelectionEpoch,
  }) => OcptProductionTimelineState(
    collapsedMilestoneIds: collapsedMilestoneIds ?? this.collapsedMilestoneIds,
    drag: drag ?? (forceDragValue ? null : this.drag),
    heldDates: heldDates ?? this.heldDates,
    unreadRowIds: unreadRowIds ?? this.unreadRowIds,
    place: place ?? this.place,
    answeredSelectionEpoch: answeredSelectionEpoch ?? this.answeredSelectionEpoch,
  );

  /// Copy this state with the view left at [place], having answered the moves of the selection up
  /// to [epoch].
  OcptProductionTimelineState copyWithPlaceLeft({
    required OcptProductionTimelinePlace place,
    required int epoch,
  }) => copyWith(place: place, answeredSelectionEpoch: math.max(epoch, answeredSelectionEpoch));

  /// Copy this state with the group of [milestoneId] folded when it was not, and unfolded when it
  /// was.
  OcptProductionTimelineState copyWithFoldToggled({required String? milestoneId}) => copyWith(
    collapsedMilestoneIds: collapsedMilestoneIds.contains(milestoneId)
        ? ({...collapsedMilestoneIds}..remove(milestoneId))
        : {...collapsedMilestoneIds, milestoneId},
  );

  /// Copy this state holding [drag].
  OcptProductionTimelineState copyWithDrag({required OcptProductionDrag drag}) =>
      copyWith(drag: drag);

  /// Copy this state with no gesture.
  OcptProductionTimelineState copyWithoutDrag() => copyWith(forceDragValue: true);

  /// Copy this state with [dates] written for [rowId] and awaited, the gesture over.
  OcptProductionTimelineState copyWithDropped({
    required String rowId,
    required OcptTaskDates dates,
  }) => copyWith(
    forceDragValue: true,
    heldDates: {...heldDates, rowId: dates},
    unreadRowIds: {...unreadRowIds}..remove(rowId),
  );

  /// Copy this state no longer holding the dates of [rowId], which the plan shows or refused.
  OcptProductionTimelineState copyWithReleased({required String rowId}) => copyWith(
    heldDates: {...heldDates}..remove(rowId),
    unreadRowIds: {...unreadRowIds}..remove(rowId),
  );

  /// Copy this state keeping the dates of [rowId], written but not read back.
  OcptProductionTimelineState copyWithUnread({required String rowId}) =>
      copyWith(unreadRowIds: {...unreadRowIds, rowId});

  /// Copy this state with what the plan read again, or a move of the selection, leaves of it:
  /// [drag] and [heldDates] as given, and the folded groups [collapsedMilestoneIds].
  OcptProductionTimelineState copyWithModeChange({
    required OcptProductionDrag? drag,
    required Map<String, OcptTaskDates> heldDates,
    required Set<String> unreadRowIds,
    required Set<String?> collapsedMilestoneIds,
    required int answeredSelectionEpoch,
  }) => copyWith(
    drag: drag,
    forceDragValue: drag == null,
    heldDates: heldDates,
    unreadRowIds: unreadRowIds,
    collapsedMilestoneIds: collapsedMilestoneIds,
    answeredSelectionEpoch: answeredSelectionEpoch,
  );

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    collapsedMilestoneIds,
    drag,
    heldDates,
    unreadRowIds,
    place,
    answeredSelectionEpoch,
  ];
}
