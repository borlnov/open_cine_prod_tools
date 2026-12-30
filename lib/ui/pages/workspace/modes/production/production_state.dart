// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_person.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_person_filter.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_plan.dart';
import 'package:open_cine_prod_tools/models/ocpt_production_selection.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_notice.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_report.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_target.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_version.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_working_copy_state.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_task_dates.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_selection_cause.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_zoom.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_version_notice_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mixin_ocpt_mode_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mixin_ocpt_project_package_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mixin_ocpt_project_versions_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock.dart';

/// The state of `OcptProductionBloc`: the plan and what is read with it, the day it is, the shared
/// selection and the chrome of the mode.
class OcptProductionState extends BlocStateForMixin<OcptProductionState>
    with
        MixinOcptProjectVersionsState<OcptProductionState>,
        MixinOcptProjectPackageState<OcptProductionState>,
        MixinOcptModeState<OcptProductionState> {
  /// Whether the first read of the project is still running.
  final bool isLoading;

  /// The name of the project currently open.
  @override
  final String title;

  /// The milestones and tasks.
  final OcptProductionPlan plan;

  /// Every live person of the project's address book.
  final List<OcptPerson> people;

  /// The shooting days of the schedule.
  final List<OcptShootingDay> shootingDays;

  /// The calendar day it is, which lateness is computed against.
  final DateTime today;

  /// The central view shown.
  final OcptProductionView view;

  /// How wide a day of the timeline is.
  final double dayWidth;

  /// Whose tasks are shown.
  final OcptProductionPersonFilter filter;

  /// How many times bringing the timeline back to today was asked for.
  final int todayRequestEpoch;

  /// The task or milestone selected, or null.
  final OcptProductionSelection? selection;

  /// What moved the selection the last time [selectionEpoch] advanced.
  final OcptProductionSelectionCause selectionCause;

  /// Whether a write failed and the person has not been told yet.
  final bool hasWriteError;

  /// {@macro open_cine_prod_tools.MixinOcptModeState.reloadEpoch}
  @override
  final int reloadEpoch;

  /// {@macro open_cine_prod_tools.MixinOcptModeState.selectionEpoch}
  @override
  final int selectionEpoch;

  /// The right dock's active tab, or null while the dock is closed.
  final OcptProductionRightDockTab? rightDockTab;

  /// The tab the toolbar's right-dock toggle reopens a closed dock on.
  final OcptProductionRightDockTab lastRightDockTab;

  /// The right dock's width, as a fraction of the mode's content row width.
  final double rightDockFraction;

  /// {@macro open_cine_prod_tools.MixinOcptProjectVersionsState.projectVersions}
  @override
  final List<OcptProjectVersion> projectVersions;

  /// {@macro open_cine_prod_tools.MixinOcptProjectVersionsState.previewedVersionId}
  @override
  final String? previewedVersionId;

  /// {@macro open_cine_prod_tools.MixinOcptProjectVersionsState.workingCopy}
  @override
  final OcptProjectWorkingCopyState? workingCopy;

  /// {@macro open_cine_prod_tools.MixinOcptProjectVersionsState.versionPendingDeletionId}
  @override
  final String? versionPendingDeletionId;

  /// {@macro open_cine_prod_tools.MixinOcptProjectVersionsState.versionPendingRestoreId}
  @override
  final String? versionPendingRestoreId;

  /// {@macro open_cine_prod_tools.MixinOcptProjectVersionsState.versionPendingRenameId}
  @override
  final String? versionPendingRenameId;

  /// {@macro open_cine_prod_tools.MixinOcptProjectVersionsState.projectVersionNotice}
  @override
  final OcptProjectVersionNoticeKind? projectVersionNotice;

  /// {@macro open_cine_prod_tools.MixinOcptProjectPackageState.projectPackagePendingExport}
  @override
  final OcptProjectPackagePreflight? projectPackagePendingExport;

  /// {@macro open_cine_prod_tools.MixinOcptProjectPackageState.projectPackageNotice}
  @override
  final OcptProjectPackageNotice? projectPackageNotice;

  /// {@macro open_cine_prod_tools.MixinOcptProjectPackageState.projectPackagePendingExportTarget}
  @override
  final OcptProjectPackageTarget? projectPackagePendingExportTarget;

  /// Get how many tasks are finished.
  int get doneCount => plan.tasks.where((task) => task.status == OcptTaskStatus.done).length;

  /// Get how many tasks are late on [today].
  int get lateCount => plan.tasks.where((task) => ocptTaskIsLate(task, today)).length;

  /// Get the first milestone that is not passed on [today], or null.
  OcptMilestone? get nextMilestone =>
      plan.milestones.where((milestone) => ocptDaysBetween(today, milestone.date) >= 0).firstOrNull;

  /// Get the people who take a task on, by name.
  List<OcptPerson> get assignees {
    final ids = {for (final task in plan.tasks) ...task.assigneeIds};
    return [
      for (final person in people)
        if (ids.contains(person.id)) person,
    ]..sort((a, b) => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()));
  }

  /// Get the selected task, or null when no task is selected.
  OcptTask? get selectedTask {
    final selection = this.selection;
    return selection is OcptProductionTaskSelection
        ? plan.tasks.where((task) => task.id == selection.id).firstOrNull
        : null;
  }

  /// Get the selected milestone, or null when no milestone is selected.
  OcptMilestone? get selectedMilestone {
    final selection = this.selection;
    return selection is OcptProductionMilestoneSelection
        ? plan.milestones.where((milestone) => milestone.id == selection.id).firstOrNull
        : null;
  }

  /// Class constructor
  const OcptProductionState({
    required this.isLoading,
    required this.title,
    required this.plan,
    required this.people,
    required this.shootingDays,
    required this.today,
    required this.view,
    required this.dayWidth,
    required this.filter,
    required this.todayRequestEpoch,
    required this.selection,
    required this.selectionCause,
    required this.hasWriteError,
    required this.reloadEpoch,
    required this.selectionEpoch,
    required this.rightDockTab,
    required this.lastRightDockTab,
    required this.rightDockFraction,
    required this.projectVersions,
    required this.previewedVersionId,
    required this.workingCopy,
    required this.versionPendingDeletionId,
    required this.versionPendingRestoreId,
    required this.versionPendingRenameId,
    required this.projectVersionNotice,
    required this.projectPackagePendingExport,
    required this.projectPackageNotice,
    required this.projectPackagePendingExportTarget,
  });

  /// Create the state of a mode that has read nothing yet, on [today].
  const OcptProductionState.init({required this.today})
    : isLoading = true,
      title = "",
      plan = const OcptProductionPlan(milestones: [], tasks: []),
      people = const [],
      shootingDays = const [],
      view = OcptProductionView.timeline,
      dayWidth = ocptProductionWeeksDayWidth,
      filter = const OcptProductionEveryoneFilter(),
      todayRequestEpoch = 0,
      selection = null,
      selectionCause = OcptProductionSelectionCause.none,
      hasWriteError = false,
      reloadEpoch = 0,
      selectionEpoch = 0,
      rightDockTab = null,
      lastRightDockTab = OcptProductionRightDockTab.inspector,
      rightDockFraction = OcptWorkspaceDock.rightDefaultFraction,
      projectVersions = const [],
      previewedVersionId = null,
      workingCopy = null,
      versionPendingDeletionId = null,
      versionPendingRestoreId = null,
      versionPendingRenameId = null,
      projectVersionNotice = null,
      projectPackagePendingExport = null,
      projectPackageNotice = null,
      projectPackagePendingExportTarget = null;

  /// {@macro act_flutter_utility.BlocStateForMixin.copyWith}
  ///
  /// [selection] and [rightDockTab] go back to null through their force flag. [reloadEpoch] moves
  /// by itself whenever a copy replaces the plan, the people or the shooting days.
  @override
  OcptProductionState copyWith({
    bool? isLoading,
    String? title,
    OcptProductionPlan? plan,
    List<OcptPerson>? people,
    List<OcptShootingDay>? shootingDays,
    DateTime? today,
    OcptProductionView? view,
    double? dayWidth,
    OcptProductionPersonFilter? filter,
    int? todayRequestEpoch,
    OcptProductionSelection? selection,
    bool forceSelectionValue = false,
    OcptProductionSelectionCause? selectionCause,
    int? selectionEpoch,
    bool? hasWriteError,
    OcptProductionRightDockTab? rightDockTab,
    bool forceRightDockTabValue = false,
    OcptProductionRightDockTab? lastRightDockTab,
    double? rightDockFraction,
    List<OcptProjectVersion>? projectVersions,
    String? previewedVersionId,
    bool forcePreviewedVersionIdValue = false,
    OcptProjectWorkingCopyState? workingCopy,
    bool forceWorkingCopyValue = false,
    String? versionPendingDeletionId,
    bool forceVersionPendingDeletionIdValue = false,
    String? versionPendingRestoreId,
    bool forceVersionPendingRestoreIdValue = false,
    String? versionPendingRenameId,
    bool forceVersionPendingRenameIdValue = false,
    OcptProjectVersionNoticeKind? projectVersionNotice,
    bool forceProjectVersionNoticeValue = false,
    OcptProjectPackagePreflight? projectPackagePendingExport,
    bool forceProjectPackagePendingExportValue = false,
    OcptProjectPackageNotice? projectPackageNotice,
    bool forceProjectPackageNoticeValue = false,
    OcptProjectPackageTarget? projectPackagePendingExportTarget,
    bool forceProjectPackagePendingExportTargetValue = false,
  }) => OcptProductionState(
    isLoading: isLoading ?? this.isLoading,
    title: title ?? this.title,
    plan: plan ?? this.plan,
    people: people ?? this.people,
    shootingDays: shootingDays ?? this.shootingDays,
    today: today ?? this.today,
    view: view ?? this.view,
    dayWidth: dayWidth ?? this.dayWidth,
    filter: filter ?? this.filter,
    todayRequestEpoch: todayRequestEpoch ?? this.todayRequestEpoch,
    selection: selection ?? (forceSelectionValue ? null : this.selection),
    selectionCause: selectionCause ?? this.selectionCause,
    hasWriteError: hasWriteError ?? this.hasWriteError,
    reloadEpoch: plan != null || people != null || shootingDays != null
        ? reloadEpoch + 1
        : reloadEpoch,
    selectionEpoch: selectionEpoch ?? this.selectionEpoch,
    rightDockTab: rightDockTab ?? (forceRightDockTabValue ? null : this.rightDockTab),
    lastRightDockTab: lastRightDockTab ?? this.lastRightDockTab,
    rightDockFraction: rightDockFraction ?? this.rightDockFraction,
    projectVersions: projectVersions ?? this.projectVersions,
    previewedVersionId:
        previewedVersionId ?? (forcePreviewedVersionIdValue ? null : this.previewedVersionId),
    workingCopy: workingCopy ?? (forceWorkingCopyValue ? null : this.workingCopy),
    versionPendingDeletionId:
        versionPendingDeletionId ??
        (forceVersionPendingDeletionIdValue ? null : this.versionPendingDeletionId),
    versionPendingRestoreId:
        versionPendingRestoreId ??
        (forceVersionPendingRestoreIdValue ? null : this.versionPendingRestoreId),
    versionPendingRenameId:
        versionPendingRenameId ??
        (forceVersionPendingRenameIdValue ? null : this.versionPendingRenameId),
    projectVersionNotice:
        projectVersionNotice ?? (forceProjectVersionNoticeValue ? null : this.projectVersionNotice),
    projectPackagePendingExport:
        projectPackagePendingExport ??
        (forceProjectPackagePendingExportValue ? null : this.projectPackagePendingExport),
    projectPackageNotice:
        projectPackageNotice ?? (forceProjectPackageNoticeValue ? null : this.projectPackageNotice),
    projectPackagePendingExportTarget:
        projectPackagePendingExportTarget ??
        (forceProjectPackagePendingExportTargetValue
            ? null
            : this.projectPackagePendingExportTarget),
  );

  /// Copy this state with what was just read, a null part being one that was not: [today] read
  /// again, the filter back to everyone when [isFilterStale], and the selection dropped, as a move
  /// of the data and not of the person, when [isSelectionGone].
  OcptProductionState copyWithDataRead({
    required OcptProductionPlan? plan,
    required List<OcptPerson>? people,
    required List<OcptShootingDay>? shootingDays,
    required DateTime today,
    required bool isFilterStale,
    required bool isSelectionGone,
  }) => copyWith(
    plan: plan,
    people: people,
    shootingDays: shootingDays,
    today: today,
    filter: isFilterStale ? const OcptProductionEveryoneFilter() : null,
    forceSelectionValue: isSelectionGone,
    selectionCause: isSelectionGone ? OcptProductionSelectionCause.reconciled : null,
    selectionEpoch: isSelectionGone ? selectionEpoch + 1 : null,
  );

  /// Copy this state with the persisted chrome read, the first read over.
  OcptProductionState copyWithChromeLoaded({
    required double rightDockFraction,
    required OcptProductionRightDockTab lastRightDockTab,
    required OcptProductionView view,
    required double dayWidth,
  }) => copyWith(
    isLoading: false,
    rightDockFraction: rightDockFraction,
    lastRightDockTab: lastRightDockTab,
    view: view,
    dayWidth: dayWidth,
  );

  /// Copy this state with the chrome and what names the project read, [previewedVersionId] being
  /// null outside a preview.
  OcptProductionState copyWithProjectLoaded({
    required String title,
    required String? previewedVersionId,
    required double rightDockFraction,
    required OcptProductionRightDockTab lastRightDockTab,
    required OcptProductionView view,
    required double dayWidth,
  }) => copyWith(
    isLoading: false,
    title: title,
    previewedVersionId: previewedVersionId,
    forcePreviewedVersionIdValue: previewedVersionId == null,
    rightDockFraction: rightDockFraction,
    lastRightDockTab: lastRightDockTab,
    view: view,
    dayWidth: dayWidth,
  );

  /// Copy this state with nothing selected.
  OcptProductionState copyWithSelectionCleared() => copyWith(
    forceSelectionValue: true,
    selectionCause: OcptProductionSelectionCause.reconciled,
    selectionEpoch: selectionEpoch + 1,
  );

  /// Copy this state with [selection] selected because of [cause], the dock open on its sheet, and
  /// the filter back to everyone when it [isHiddenByFilter].
  OcptProductionState copyWithInspected({
    required OcptProductionSelection selection,
    required OcptProductionSelectionCause cause,
    required bool isHiddenByFilter,
  }) => copyWith(
    selection: selection,
    selectionCause: cause,
    selectionEpoch: selectionEpoch + 1,
    filter: isHiddenByFilter ? const OcptProductionEveryoneFilter() : null,
    rightDockTab: OcptProductionRightDockTab.inspector,
    lastRightDockTab: OcptProductionRightDockTab.inspector,
  );

  /// Copy this state with a write error to tell.
  OcptProductionState copyWithWriteError() => copyWith(hasWriteError: true);

  /// Copy this state with the write error told.
  OcptProductionState copyWithWriteErrorDismissed() => copyWith(hasWriteError: false);

  /// Copy this state on the day [today].
  OcptProductionState copyWithDayChanged({required DateTime today}) => copyWith(today: today);

  /// Copy this state with one more request to bring the timeline back to [today].
  OcptProductionState copyWithTodayRequested({required DateTime today}) =>
      copyWith(today: today, todayRequestEpoch: todayRequestEpoch + 1);

  /// Copy this state with the dock open on [tab], which it will reopen on.
  OcptProductionState copyWithRightDockTab({required OcptProductionRightDockTab tab}) =>
      copyWith(rightDockTab: tab, lastRightDockTab: tab);

  /// Copy this state with the dock closed.
  OcptProductionState copyWithRightDockClosed() => copyWith(forceRightDockTabValue: true);

  /// Copy this state with the dock open again on its last tab.
  OcptProductionState copyWithRightDockReopened() => copyWith(rightDockTab: lastRightDockTab);

  /// Copy this state with the dock [fraction] wide.
  OcptProductionState copyWithRightDockFraction({required double fraction}) =>
      copyWith(rightDockFraction: fraction);

  /// Copy this state with [view] as the central view.
  OcptProductionState copyWithView({required OcptProductionView view}) => copyWith(view: view);

  /// Copy this state with a day of the timeline [dayWidth] wide.
  OcptProductionState copyWithDayWidth({required double dayWidth}) => copyWith(dayWidth: dayWidth);

  /// Copy this state showing the tasks [filter] keeps.
  OcptProductionState copyWithFilter({required OcptProductionPersonFilter filter}) =>
      copyWith(filter: filter);

  /// Copy this state with [title] as the name of the project, and everything else untouched.
  @override
  OcptProductionState copyWithTitle({required String title}) => copyWith(title: title);

  /// {@macro open_cine_prod_tools.MixinOcptProjectVersionsState.copyProjectVersionsState}
  @override
  OcptProductionState copyProjectVersionsState({
    List<OcptProjectVersion>? projectVersions,
    String? previewedVersionId,
    bool forcePreviewedVersionIdValue = false,
    OcptProjectWorkingCopyState? workingCopy,
    bool forceWorkingCopyValue = false,
    String? versionPendingDeletionId,
    bool forceVersionPendingDeletionIdValue = false,
    String? versionPendingRestoreId,
    bool forceVersionPendingRestoreIdValue = false,
    String? versionPendingRenameId,
    bool forceVersionPendingRenameIdValue = false,
    OcptProjectVersionNoticeKind? projectVersionNotice,
    bool forceProjectVersionNoticeValue = false,
  }) => copyWith(
    projectVersions: projectVersions,
    previewedVersionId: previewedVersionId,
    forcePreviewedVersionIdValue: forcePreviewedVersionIdValue,
    workingCopy: workingCopy,
    forceWorkingCopyValue: forceWorkingCopyValue,
    versionPendingDeletionId: versionPendingDeletionId,
    forceVersionPendingDeletionIdValue: forceVersionPendingDeletionIdValue,
    versionPendingRestoreId: versionPendingRestoreId,
    forceVersionPendingRestoreIdValue: forceVersionPendingRestoreIdValue,
    versionPendingRenameId: versionPendingRenameId,
    forceVersionPendingRenameIdValue: forceVersionPendingRenameIdValue,
    projectVersionNotice: projectVersionNotice,
    forceProjectVersionNoticeValue: forceProjectVersionNoticeValue,
  );

  /// {@macro open_cine_prod_tools.MixinOcptProjectPackageState.copyProjectPackageState}
  @override
  OcptProductionState copyProjectPackageState({
    OcptProjectPackagePreflight? projectPackagePendingExport,
    bool forceProjectPackagePendingExportValue = false,
    OcptProjectPackageNotice? projectPackageNotice,
    bool forceProjectPackageNoticeValue = false,
    OcptProjectPackageTarget? projectPackagePendingExportTarget,
    bool forceProjectPackagePendingExportTargetValue = false,
  }) => copyWith(
    projectPackagePendingExport: projectPackagePendingExport,
    forceProjectPackagePendingExportValue: forceProjectPackagePendingExportValue,
    projectPackageNotice: projectPackageNotice,
    forceProjectPackageNoticeValue: forceProjectPackageNoticeValue,
    projectPackagePendingExportTarget: projectPackagePendingExportTarget,
    forceProjectPackagePendingExportTargetValue: forceProjectPackagePendingExportTargetValue,
  );

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    isLoading,
    title,
    plan,
    people,
    shootingDays,
    today,
    view,
    dayWidth,
    filter,
    todayRequestEpoch,
    selection,
    selectionCause,
    hasWriteError,
    reloadEpoch,
    selectionEpoch,
    rightDockTab,
    lastRightDockTab,
    rightDockFraction,
  ];
}
