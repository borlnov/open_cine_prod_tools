// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/models/ocpt_export_outcome.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_builder.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_script_report_source.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_export_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_export_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

/// The view bloc of the on-set mode's exports: it builds the script supervisor's report from what
/// the mode holds, hands it to the export manager and keeps the outcome for the mode to tell.
class OcptOnSetExportBloc
    extends AbsOcptViewBloc<OcptOnSetExportState, OcptOnSetState, OcptOnSetBloc> {
  /// The logger category linked to this BLoC.
  static const _loggerCategory = "on_set_export_bloc";

  /// The logger this BLoC writes to.
  final LogsHelper _logger;

  /// The manager the exports go through.
  final OcptExportManager _exportManager;

  /// {@macro open_cine_prod_tools.viewBlocConstructor}
  OcptOnSetExportBloc({required super.modeBloc, OcptExportManager? exportManager})
    : _logger = buildOcptLogsHelper(_loggerCategory),
      _exportManager = exportManager ?? globalGetIt().get<OcptExportManager>(),
      super(const OcptOnSetExportState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptOnSetScriptReportExportRequestedEvent>(_onScriptReportExportRequested);
    on<OcptOnSetIoNoticeDismissedEvent>(_onIoNoticeDismissed);
  }

  /// Build the script supervisor's report of `event.options` and write it through the native save
  /// dialog.
  ///
  /// Flushes whatever is still pending first, so the report holds what was just written. A
  /// cancelled save dialog is a silent no-op, and a failure is reported as a notice.
  Future<void> _onScriptReportExportRequested(
    OcptOnSetScriptReportExportRequestedEvent event,
    Emitter<OcptOnSetExportState> emitter,
  ) async {
    if (!await modeBloc.flushAllPendingWrites()) {
      return;
    }

    final modeState = modeBloc.state;
    final plan = modeState.plan;
    if (plan == null) {
      return;
    }

    try {
      final options = event.options;
      final report = ocptBuildScriptReport(
        source: OcptScriptReportSource(
          plan: plan,
          takesByShotId: modeState.takesByShotId,
          soundOnlyTakes: modeState.soundOnlyTakes,
          tags: modeState.tags,
          media: modeState.media,
          notes: modeState.notes,
          photos: modeState.photos,
          places: modeState.places,
        ),
        wording: event.wording,
        dayIds: options.dayIds,
        isShootingOrder: options.isShootingOrder,
        isScriptOrder: options.isScriptOrder,
      );
      final outcome = await _exportManager.exportScriptReport(
        report: report,
        pageSetup: OcptPageSetup(format: options.format, margins: options.margins),
        labels: event.labels,
        projectName: modeState.title,
        includeTitlePage: options.includeTitlePage,
        fileTypeLabel: event.fileTypeLabel,
        shareAnchor: event.shareAnchor,
      );
      // The user cancelled the save dialog (a null outcome): nothing is reported.
      if (outcome != null) {
        emitter(
          state.copyWithIoNotice(
            ioNotice: outcome is OcptExportFailed
                ? const OcptOnSetIoNotice(kind: OcptOnSetIoNoticeKind.scriptReportExportFailed)
                : OcptOnSetIoNotice(
                    kind: OcptOnSetIoNoticeKind.scriptReportExportSucceeded,
                    path: outcome.savedPath,
                    wasShared: outcome.wasShared,
                    wasSavedOnDevice: outcome.wasSavedOnDevice,
                  ),
          ),
        );
      }
    } catch (error, stackTrace) {
      _logger.e(
        "A problem occurred when tried to export the script supervisor's report: "
        "${error.runtimeType}",
        null,
        stackTrace,
      );
      emitter(
        state.copyWithIoNotice(
          ioNotice: const OcptOnSetIoNotice(kind: OcptOnSetIoNoticeKind.scriptReportExportFailed),
        ),
      );
    }
  }

  /// Drop the notice of the last export.
  void _onIoNoticeDismissed(
    OcptOnSetIoNoticeDismissedEvent event,
    Emitter<OcptOnSetExportState> emitter,
  ) => emitter(state.copyWithIoNoticeDismissed());
}
