// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_export_outcome.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_production_export.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_page_setup_loading.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_export_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/production/production_state.dart';

/// The bloc of the production mode's exports: the timeline PDF and the tasks workbook.
///
/// The exports only read the plan, so this bloc owns no data of its own: it has the mode write
/// every pending edit, then hands what the mode's state holds to [OcptExportManager], which builds
/// the document and shows the native save dialog. A cancelled dialog is silent, a failure raises
/// the notice of [OcptProductionExportState.ioNotice].
class OcptProductionExportBloc
    extends AbsOcptViewBloc<OcptProductionExportState, OcptProductionState, OcptProductionBloc> {
  /// The logger category linked to this BLoC.
  static const _loggerCategory = "production_export_bloc";

  /// The logger this BLoC writes to.
  final LogsHelper _logger;

  /// The manager used to read which project is open and its page format.
  final OcptProjectsManager _projectsManager;

  /// The manager used to read the page margins.
  final OcptPropertiesManager _propertiesManager;

  /// The manager used to build and save each document.
  final OcptExportManager _exportManager;

  /// {@macro open_cine_prod_tools.viewBlocConstructor}
  OcptProductionExportBloc({
    required super.modeBloc,
    OcptProjectsManager? projectsManager,
    OcptPropertiesManager? propertiesManager,
    OcptExportManager? exportManager,
  }) : _logger = buildOcptLogsHelper(_loggerCategory),
       _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _propertiesManager = propertiesManager ?? globalGetIt().get<OcptPropertiesManager>(),
       _exportManager = exportManager ?? globalGetIt().get<OcptExportManager>(),
       super(const OcptProductionExportState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptProductionTimelineExportRequestedEvent>(_onTimelineExportRequested);
    on<OcptProductionWorkbookExportRequestedEvent>(_onWorkbookExportRequested);
    on<OcptProductionIoNoticeDismissedEvent>(_onIoNoticeDismissed);
  }

  /// Export the timeline, on landscape pages at the project's page format.
  Future<void> _onTimelineExportRequested(
    OcptProductionTimelineExportRequestedEvent event,
    Emitter<OcptProductionExportState> emitter,
  ) => _export(
    emitter,
    succeeded: OcptProductionIoNoticeKind.timelineExportSucceeded,
    failed: OcptProductionIoNoticeKind.timelineExportFailed,
    write: () async {
      final project = _projectsManager.currentProject;
      if (project == null) {
        return null;
      }

      final pageSetup = await ocptLoadPageSetup(
        project: project,
        projectsManager: _projectsManager,
        propertiesManager: _propertiesManager,
      );
      if (pageSetup.isError) {
        return const OcptExportFailed();
      }

      final data = modeBloc.state;
      return _exportManager.exportProductionTimeline(
        plan: ocptProductionPlanToExport(data.plan, event.options),
        initialsById: {for (final person in data.people) person.id: person.initials},
        shootingDays: data.shootingDays,
        today: data.today,
        pageSetup: pageSetup.value!,
        labels: event.labels,
        projectName: data.title,
        fileTypeLabel: event.fileTypeLabel,
        shareAnchor: event.shareAnchor,
      );
    },
  );

  /// Export the tasks to a workbook.
  Future<void> _onWorkbookExportRequested(
    OcptProductionWorkbookExportRequestedEvent event,
    Emitter<OcptProductionExportState> emitter,
  ) => _export(
    emitter,
    succeeded: OcptProductionIoNoticeKind.workbookExportSucceeded,
    failed: OcptProductionIoNoticeKind.workbookExportFailed,
    write: () async {
      final data = modeBloc.state;
      return _exportManager.exportProductionWorkbook(
        plan: ocptProductionPlanToExport(data.plan, event.options),
        personNameById: {for (final person in data.people) person.id: person.displayName},
        labels: event.labels,
        projectName: data.title,
        fileTypeLabel: event.fileTypeLabel,
        shareAnchor: event.shareAnchor,
      );
    },
  );

  /// Have the pending edits written, run [write] and tell how it ended.
  ///
  /// Nothing is exported when an edit could not be written, which the mode says itself.
  Future<void> _export(
    Emitter<OcptProductionExportState> emitter, {
    required OcptProductionIoNoticeKind succeeded,
    required OcptProductionIoNoticeKind failed,
    required Future<OcptExportOutcome?> Function() write,
  }) async {
    if (!await modeBloc.flushAllPendingWrites()) {
      return;
    }

    try {
      final outcome = await write();
      // A null outcome is a cancelled save dialog: nothing is reported.
      if (outcome is OcptExportFailed) {
        emitter(state.copyWithIoNotice(ioNotice: OcptProductionIoNotice(kind: failed)));
      } else if (outcome != null) {
        emitter(
          state.copyWithIoNotice(
            ioNotice: OcptProductionIoNotice(
              kind: succeeded,
              path: outcome.savedPath,
              wasShared: outcome.wasShared,
              wasSavedOnDevice: outcome.wasSavedOnDevice,
            ),
          ),
        );
      }
    } catch (error, stackTrace) {
      _logger.e("A production export failed: ${error.runtimeType}", null, stackTrace);
      emitter(state.copyWithIoNotice(ioNotice: OcptProductionIoNotice(kind: failed)));
    }
  }

  /// Clear the export notice currently shown, if any.
  Future<void> _onIoNoticeDismissed(
    OcptProductionIoNoticeDismissedEvent event,
    Emitter<OcptProductionExportState> emitter,
  ) async {
    emitter(state.copyWithIoNoticeDismissed());
  }
}
