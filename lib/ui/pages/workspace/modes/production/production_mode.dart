// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_milestone.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_version_notice_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_route.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_project_versions_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_board_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_inspector_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_timeline_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_centre.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_read_only_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_right_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_status_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock_layout_controller.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_shell.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_event.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_project_version_notice_message.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_show_notice.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

/// The production mode: the milestones that hold the project and the tasks left before each, on a
/// timeline or a board, with the sheet of the selection and the versions in the right dock.
///
/// It has no left dock and no episode selector: one plan serves the whole project.
class OcptProductionMode extends StatelessWidget {
  /// Asks what time it is, or null for the wall clock of the device.
  final DateTime Function()? now;

  /// Create the production mode.
  const OcptProductionMode({super.key, this.now});

  /// Build the production mode as a [MultiBlocProvider].
  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider(create: (context) => OcptProductionBloc(now: now)),
      BlocProvider(
        lazy: false,
        create: (context) =>
            OcptProductionInspectorBloc(modeBloc: context.read<OcptProductionBloc>()),
      ),
      BlocProvider(
        lazy: false,
        create: (context) => OcptProductionBoardBloc(modeBloc: context.read<OcptProductionBloc>()),
      ),
      BlocProvider(
        lazy: false,
        create: (context) =>
            OcptProductionTimelineBloc(modeBloc: context.read<OcptProductionBloc>()),
      ),
    ],
    child: const _ProductionView(),
  );
}

/// The content of [OcptProductionMode], separated from it so [OcptProductionMode] only wires the
/// blocs up.
///
/// A StatefulWidget (the documented exception) because it owns the dock layout controller.
class _ProductionView extends StatefulWidget {
  /// Class constructor
  const _ProductionView();

  /// Create the [_ProductionViewState] holding the state of the view.
  @override
  State<_ProductionView> createState() => _ProductionViewState();
}

/// The state of [_ProductionView]: owns the dock layout controller and keeps its right fraction in
/// step with the one the bloc holds.
class _ProductionViewState extends State<_ProductionView> {
  /// The live dock fractions while a divider is dragged. The mode has no left dock.
  final OcptWorkspaceDockLayoutController _dockLayoutController = OcptWorkspaceDockLayoutController(
    leftFraction: OcptWorkspaceDock.leftDefaultFraction,
    rightFraction: OcptWorkspaceDock.rightDefaultFraction,
  );

  /// Write the pending edits before the view leaves the tree.
  @override
  void deactivate() {
    unawaited(context.read<OcptProductionBloc>().flushPendingFieldEdits());
    super.deactivate();
  }

  /// Build the production view as a [BlocConsumer].
  @override
  Widget build(BuildContext context) => BlocConsumer<OcptProductionBloc, OcptProductionState>(
    listener: _onStateChanged,
    builder: (context, state) {
      if (state.isLoading) {
        return const Center(child: CircularProgressIndicator());
      }

      final bloc = context.read<OcptProductionBloc>();
      final inspectorBloc = context.read<OcptProductionInspectorBloc>();
      final tr = Tr.of(context);
      final previewedVersion = state.previewedVersion;
      final rightDockTab = state.rightDockTab;
      final isReadOnly = state.isPreviewingVersion;

      return LayoutBuilder(
        builder: (context, constraints) => OcptWorkspaceShell(
          title: state.title,
          isDirty: false,
          isReadOnly: isReadOnly,
          onBack: () => bloc.add(const OcptProductionBackRequestedEvent()),
          modeLabel: tr.workspaceModeLabelProduction,
          isRightDockOpen: rightDockTab != null,
          onToggleRightDock: () => bloc.add(const OcptProductionRightDockToggledEvent()),
          onProjectSettingsRequested: isReadOnly
              ? null
              : () => unawaited(_requestProjectSettings(context)),
          banner: previewedVersion == null
              ? null
              : OcptProductionReadOnlyBanner(previewedVersion: previewedVersion),
          rightPanel: rightDockTab == null
              ? null
              : OcptProductionRightDock(
                  state: state,
                  storedTab: rightDockTab,
                  onTaskDeletionRequested: isReadOnly
                      ? null
                      : (task) => unawaited(_confirmTaskDeletion(context, task)),
                  onMilestoneDeletionRequested: isReadOnly
                      ? null
                      : (milestone) =>
                            unawaited(_confirmMilestoneDeletion(context, state, milestone)),
                ),
          centre: OcptProductionCentre(
            state: state,
            isCompact: ocptIsCompactWidth(constraints.maxWidth),
            onTaskCreationRequested: isReadOnly
                ? null
                : () => inspectorBloc.add(
                    OcptProductionTaskCreationRequestedEvent(title: tr.productionDefaultTaskName),
                  ),
            onMilestoneCreationRequested: isReadOnly
                ? null
                : () => inspectorBloc.add(
                    OcptProductionMilestoneCreationRequestedEvent(
                      name: tr.productionDefaultMilestoneName,
                    ),
                  ),
          ),
          statusBar: OcptProductionStatusBar(state: state),
          dockLayoutController: _dockLayoutController,
          onDockFractionsChanged: (fractions) {
            final right = fractions.right;
            if (right != null) {
              bloc.add(OcptProductionRightDockFractionChangedEvent(fraction: right));
            }
          },
        ),
      );
    },
  );

  /// Ask whether to delete [task], and delete it when the person confirms.
  Future<void> _confirmTaskDeletion(BuildContext context, OcptTask task) async {
    final tr = Tr.of(context);
    final inspectorBloc = context.read<OcptProductionInspectorBloc>();
    final isConfirmed = await _confirmDeletion(
      context,
      title: tr.productionDeleteTaskConfirmTitle,
      message: tr.productionDeleteTaskConfirmMessage(ocptTaskTitleLabel(tr, task)),
    );
    if (isConfirmed) {
      inspectorBloc.add(OcptProductionTaskDeletionConfirmedEvent(taskId: task.id));
    }
  }

  /// Ask whether to delete [milestone], saying how many tasks are kept without a milestone, and
  /// delete it when the person confirms.
  Future<void> _confirmMilestoneDeletion(
    BuildContext context,
    OcptProductionState state,
    OcptMilestone milestone,
  ) async {
    final tr = Tr.of(context);
    final inspectorBloc = context.read<OcptProductionInspectorBloc>();
    final keptCount = state.plan.tasks.where((task) => task.milestoneId == milestone.id).length;
    final message = tr.productionDeleteMilestoneConfirmMessage(
      ocptMilestoneNameLabel(tr, milestone),
    );
    final isConfirmed = await _confirmDeletion(
      context,
      title: tr.productionDeleteMilestoneConfirmTitle,
      message: keptCount == 0
          ? message
          : "$message ${tr.productionDeleteMilestoneKeptTasksMessage(keptCount)}",
    );
    if (isConfirmed) {
      inspectorBloc.add(OcptProductionMilestoneDeletionConfirmedEvent(milestoneId: milestone.id));
    }
  }

  /// Ask a destructive question, and answer whether the person confirmed.
  Future<bool> _confirmDeletion(
    BuildContext context, {
    required String title,
    required String message,
  }) async {
    final tr = Tr.of(context);
    final isConfirmed = await OcptConfirmDialog.show(
      context,
      title: title,
      message: message,
      cancelLabel: tr.productionDeleteCancelAction,
      confirmLabel: tr.productionDeleteConfirmAction,
    );

    return (isConfirmed ?? false) && mounted;
  }

  /// Open the project settings page, then have the workspace read the episodes again if something
  /// changed: nothing the plan shows depends on the settings.
  Future<void> _requestProjectSettings(BuildContext context) async {
    final workspaceBloc = context.read<OcptWorkspaceBloc>();
    final hasChanged = await globalGetIt().get<OcptRouterManager>().push<bool>(
      OcptRoute.projectSettings,
    );
    if (hasChanged == true) {
      workspaceBloc.add(const OcptWorkspaceEpisodesReloadRequestedEvent());
    }
  }

  /// Keep the live dock fraction in step, and tell the version notice as it comes.
  void _onStateChanged(BuildContext context, OcptProductionState state) {
    _dockLayoutController.syncFromPersisted(
      leftFraction: OcptWorkspaceDock.leftDefaultFraction,
      rightFraction: state.rightDockFraction,
    );

    if (state.hasWriteError) {
      ocptShowNotice(context, Tr.of(context).productionWriteError, isError: true);
      context.read<OcptProductionBloc>().add(const OcptProductionWriteErrorDismissedEvent());
    }

    final notice = state.projectVersionNotice;
    if (notice != null) {
      ocptShowNotice(
        context,
        ocptProjectVersionNoticeMessage(context, notice),
        isError: notice.isFailure,
      );
      context.read<OcptProductionBloc>().add(const OcptProjectVersionNoticeDismissedEvent());
    }
  }

  /// Dispose [_dockLayoutController].
  @override
  void dispose() {
    _dockLayoutController.dispose();
    super.dispose();
  }
}
