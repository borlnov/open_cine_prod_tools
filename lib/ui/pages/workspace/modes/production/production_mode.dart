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
import 'package:open_cine_prod_tools/models/ocpt_project_package_report.dart';
import 'package:open_cine_prod_tools/models/ocpt_task.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_export_entry.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_export_pick.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_export_document.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_package_notice_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_version_notice_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_route.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mode_help_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_project_package_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_project_versions_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_board_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_export_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_export_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_inspector_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_timeline_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_centre.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_conflict_host.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_export_options_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_mode_help_pages.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_read_only_banner.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_right_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/widgets/ocpt_production_status_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflicts_builder.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_mode_help_host.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock_layout_controller.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_export_dialog.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_shell.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/workspace_event.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_export_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_project_package_missing_files_confirm.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_project_package_notice_message.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_project_version_notice_message.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_show_notice.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_confirm_dialog.dart';

/// The production mode: the milestones that hold the project and the tasks left before each, on a
/// timeline or a board, with the sheet of the selection, the alerts, the versions and the conflicts
/// in the right dock.
///
/// It has no left dock and no episode selector: one plan serves the whole project.
///
/// **The help of the mode** opens by itself the first time (`ocptProductionCanOpenHelp`), and is
/// asked for again from the Help tab of the right dock, which the toolbar's help action opens.
class OcptProductionMode extends StatelessWidget {
  /// Asks what time it is, or null for the wall clock of the device.
  final DateTime Function()? now;

  /// The task or milestone a conflict or an alert asks to bring into view, or null.
  final OcptObjectRevealRequest? objectRevealRequest;

  /// Create the production mode.
  const OcptProductionMode({super.key, this.now, this.objectRevealRequest});

  /// Build the production mode as a [MultiBlocProvider].
  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider(create: (context) => OcptModeHelpBloc(mode: OcptWorkspaceMode.production)),
      BlocProvider(create: (context) => OcptProductionBloc(now: now)),
      BlocProvider(
        lazy: false,
        create: (context) =>
            OcptProductionInspectorBloc(modeBloc: context.read<OcptProductionBloc>()),
      ),
      BlocProvider(
        lazy: false,
        create: (context) => OcptProductionExportBloc(modeBloc: context.read<OcptProductionBloc>()),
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
    child: _ProductionView(objectRevealRequest: objectRevealRequest),
  );
}

/// The content of [OcptProductionMode], separated from it so [OcptProductionMode] only wires the
/// blocs up.
///
/// A StatefulWidget (the documented exception) because it owns the dock layout controller.
class _ProductionView extends StatefulWidget {
  /// See [OcptProductionMode.objectRevealRequest].
  final OcptObjectRevealRequest? objectRevealRequest;

  /// Class constructor
  const _ProductionView({required this.objectRevealRequest});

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

  /// The key keeping the state of the central view, where it is scrolled among it, when the window
  /// crosses the compact width and the view is laid out elsewhere.
  final GlobalKey _centralViewKey = GlobalKey(debugLabel: "production central view");

  /// Whether the mode was reached to reveal an object, kept from its first build: the workspace
  /// clears the request at once and rebuilds the mode with none, while the help still has a place
  /// to leave alone.
  late final bool _hasRevealRequest;

  /// Remember whether the mode was reached by a request to reveal an object.
  @override
  void initState() {
    super.initState();
    _hasRevealRequest = widget.objectRevealRequest != null;
  }

  /// Write the pending edits before the view leaves the tree.
  @override
  void deactivate() {
    unawaited(context.read<OcptProductionBloc>().flushPendingFieldEdits());
    super.deactivate();
  }

  /// Build the production view as a [BlocConsumer], tied to the conflicts of its objects.
  @override
  Widget build(BuildContext context) => OcptProductionConflictHost(
    request: widget.objectRevealRequest,
    child: OcptConflictsTabRequestListener(
      onRequested: () => context.read<OcptProductionBloc>().add(
        const OcptProductionRightDockTabSelectedEvent(tab: OcptProductionRightDockTab.conflicts),
      ),
      child: BlocListener<OcptProductionExportBloc, OcptProductionExportState>(
        listener: _onExportStateChanged,
        child: BlocConsumer<OcptProductionBloc, OcptProductionState>(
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

            return OcptModeHelpHost(
              canOpenAutomatically: ocptProductionCanOpenHelp(
                isReadOnly: isReadOnly,
                hasRevealRequest: _hasRevealRequest,
              ),
              pagesBuilder: ocptProductionHelpPagesOf,
              child: LayoutBuilder(
                builder: (context, constraints) => OcptWorkspaceShell(
                  title: state.title,
                  isDirty: false,
                  isReadOnly: isReadOnly,
                  onBack: () => bloc.add(const OcptProductionBackRequestedEvent()),
                  modeLabel: tr.workspaceModeLabelProduction,
                  isRightDockOpen: rightDockTab != null,
                  onToggleRightDock: () => bloc.add(const OcptProductionRightDockToggledEvent()),
                  onExportRequested: (anchor) => unawaited(_requestExport(context, state, anchor)),
                  onProjectSettingsRequested: isReadOnly
                      ? null
                      : () => unawaited(_requestProjectSettings(context)),
                  // Never withheld under a preview: the help only reads.
                  onHelpRequested: () => bloc.add(
                    const OcptProductionRightDockTabSelectedEvent(
                      tab: OcptProductionRightDockTab.help,
                    ),
                  ),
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
                    viewKey: _centralViewKey,
                    state: state,
                    isCompact: ocptIsCompactWidth(constraints.maxWidth),
                    onTaskCreationRequested: isReadOnly
                        ? null
                        : () => inspectorBloc.add(
                            OcptProductionTaskCreationRequestedEvent(
                              title: tr.productionDefaultTaskName,
                            ),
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
              ),
            );
          },
        ),
      ),
    ),
  );

  /// Open the export panel, then the options of the picked document, then export it.
  Future<void> _requestExport(
    BuildContext context,
    OcptProductionState state,
    Rect? shareAnchor,
  ) async {
    final tr = Tr.of(context);
    final picked = await OcptWorkspaceExportDialog.show<OcptProductionExportDocument>(
      context,
      title: tr.productionExportPanelTitle,
      message: tr.productionExportPanelMessage,
      entries: [
        OcptWorkspaceExportEntry<OcptProductionExportDocument>(
          value: OcptProductionExportDocument.timeline,
          title: tr.productionExportTimelineTitle,
          description: tr.productionExportTimelineDescription,
          formatLabel: "PDF",
        ),
        OcptWorkspaceExportEntry<OcptProductionExportDocument>(
          value: OcptProductionExportDocument.workbook,
          title: tr.productionExportWorkbookTitle,
          description: tr.productionExportWorkbookDescription,
          formatLabel: "XLSX",
        ),
      ],
      isPreviewingVersion: state.isPreviewingVersion,
    );
    if (picked == null || !context.mounted) {
      return;
    }

    switch (picked) {
      case OcptWorkspaceExportDocumentPick<OcptProductionExportDocument>(:final document):
        await _requestDocumentExport(context, state, document, shareAnchor);
      case OcptWorkspaceExportProjectPackagePick<OcptProductionExportDocument>():
        context.read<OcptProductionBloc>().add(
          OcptProjectPackageExportRequestedEvent(fileTypeLabel: tr.projectPackageFileTypeLabel),
        );
    }
  }

  /// Ask what [document] is limited to, then export it.
  Future<void> _requestDocumentExport(
    BuildContext context,
    OcptProductionState state,
    OcptProductionExportDocument document,
    Rect? shareAnchor,
  ) async {
    final tr = Tr.of(context);
    final exportBloc = context.read<OcptProductionExportBloc>();
    final options = await OcptProductionExportOptionsDialog.show(
      context,
      title: switch (document) {
        OcptProductionExportDocument.timeline => tr.productionExportTimelineDialogTitle,
        OcptProductionExportDocument.workbook => tr.productionExportWorkbookDialogTitle,
      },
      people: state.assignees,
    );
    if (options == null || !context.mounted) {
      return;
    }

    switch (document) {
      case OcptProductionExportDocument.timeline:
        final person = state.people.where((person) => person.id == options.personId).firstOrNull;
        exportBloc.add(
          OcptProductionTimelineExportRequestedEvent(
            options: options,
            labels: ocptProductionTimelineLabelsOf(
              context,
              today: state.today,
              personName: person == null ? null : ocptProductionPersonLabel(tr, person),
            ),
            fileTypeLabel: tr.productionExportPdfFileTypeLabel,
            shareAnchor: shareAnchor,
          ),
        );
      case OcptProductionExportDocument.workbook:
        exportBloc.add(
          OcptProductionWorkbookExportRequestedEvent(
            options: options,
            labels: ocptProductionXlsxLabelsOf(context),
            fileTypeLabel: tr.productionExportXlsxFileTypeLabel,
            shareAnchor: shareAnchor,
          ),
        );
    }
  }

  /// Tell how an export ended.
  void _onExportStateChanged(BuildContext context, OcptProductionExportState state) {
    final notice = state.ioNotice;
    if (notice == null) {
      return;
    }

    final tr = Tr.of(context);
    final path = notice.path ?? "";
    final success = notice.wasSavedOnDevice
        ? tr.exportSavedOnDeviceMessage
        : (notice.wasShared ? tr.exportSharedMessage : null);
    ocptShowNotice(context, switch (notice.kind) {
      OcptProductionIoNoticeKind.timelineExportSucceeded =>
        success ?? tr.productionExportTimelineSuccess(path),
      OcptProductionIoNoticeKind.workbookExportSucceeded =>
        success ?? tr.productionExportWorkbookSuccess(path),
      OcptProductionIoNoticeKind.timelineExportFailed => tr.productionExportTimelineError,
      OcptProductionIoNoticeKind.workbookExportFailed => tr.productionExportWorkbookError,
    }, isError: notice.kind.isFailure);
    context.read<OcptProductionExportBloc>().add(const OcptProductionIoNoticeDismissedEvent());
  }

  /// Ask about the files a project package would be missing, then export it when confirmed.
  Future<void> _askAboutMissingPackagedFiles(
    BuildContext context,
    OcptProjectPackagePreflight preflight,
  ) async {
    final bloc = context.read<OcptProductionBloc>();
    final confirmed = await ocptAskAboutMissingPackagedFiles(context, preflight);
    if (confirmed != true || !context.mounted) {
      return;
    }

    bloc.add(
      OcptProjectPackageExportConfirmedEvent(
        fileTypeLabel: Tr.of(context).projectPackageFileTypeLabel,
      ),
    );
  }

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

    final packagePendingExport = state.projectPackagePendingExport;
    if (packagePendingExport != null) {
      context.read<OcptProductionBloc>().add(
        const OcptProjectPackageMissingFilesAskDismissedEvent(),
      );
      unawaited(_askAboutMissingPackagedFiles(context, packagePendingExport));
    }

    final packageNotice = state.projectPackageNotice;
    if (packageNotice != null) {
      ocptShowNotice(
        context,
        ocptProjectPackageNoticeMessage(context, packageNotice),
        isError: packageNotice.kind.isFailure,
      );
      context.read<OcptProductionBloc>().add(const OcptProjectPackageNoticeDismissedEvent());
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
