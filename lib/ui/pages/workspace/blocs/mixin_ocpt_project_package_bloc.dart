// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/export/services/ocpt_export_file_name.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_export_report.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_manifest.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_notice.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_target.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_safe_file_name.dart';
import 'package:open_cine_prod_tools/types/ocpt_device_save_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_export_destination.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_package_notice_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_share_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mixin_ocpt_project_package_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_project_package_events.dart';
import 'package:path/path.dart' as p;

/// Everything a bloc needs to write a project out as a portable package: the pre-flight over the
/// files it references, the question that follows when some of them are gone, the native save
/// dialog and the write itself.
///
/// A package covers the whole project rather than any one mode's data, so this is deliberately a
/// mixin (the idiom `MixinOcptProjectVersionsBloc` already follows) rather than a bloc of its own
/// or a copy in each caller: the `Export` panel's standing project card dispatches the same events
/// whichever mode it was opened from, `OcptHomeBloc` mixes this in too for a project card's own
/// `Export…`, and a new caller gets it by mixing this in and answering the three hooks below.
///
/// **The target is resolved once per request, in [_onExportRequested]**:
/// [OcptProjectPackageExportRequestedEvent.target] when the caller named one, or the project
/// currently open otherwise — which is what every production mode's panel relies on, since it asks
/// from inside a project. A caller with neither (the home page, for an entry nothing has opened)
/// gets nothing exported, exactly as a mode with no project open today.
///
/// [flushPendingProjectWrites] is the very hook the versions mixin declares, for the very reason:
/// the package is built from the **project file on disk**, so a field edit still sitting in a
/// debounce would be missing from what a colleague receives, exactly as it would be missing from a
/// version preview. A bloc already answering one mixin answers both with the same method — one
/// with nothing pending (the home page) answers it with a no-op.
///
/// Nothing here reads or writes the open database. The export works from
/// [OcptProjectPackageTarget.filePath] alone (see `OcptProjectPackageService`), which is what lets
/// the same manager call serve a project open in a mode and a project card on the home page where
/// no project is open at all.
mixin MixinOcptProjectPackageBloc<S extends MixinOcptProjectPackageState<S>> on BlocForMixin<S> {
  /// The logger category linked to this mixin.
  static const _loggerCategory = "project_package_bloc";

  /// The logger this mixin writes to.
  final LogsHelper _logger = buildOcptLogsHelper(_loggerCategory);

  /// Whether a package is being written right now, which is what keeps a second `Export` from
  /// starting one over it.
  ///
  /// A write streams a whole project and everything it references to disk: it can take long enough
  /// for the user to reopen the panel, and two of them running against one save location is not a
  /// thing this has to make sense of.
  bool _isWritingProjectPackage = false;

  /// {@template open_cine_prod_tools.MixinOcptProjectPackageBloc.projectsManager}
  /// Get the manager owning the open project and the package service behind it.
  ///
  /// Declared here and implemented by each mode's bloc, rather than resolved through [globalGetIt]
  /// by the mixin itself, so a bloc built with an explicitly injected manager (which is what every
  /// test does) has this mixin work against that same instance.
  /// {@endtemplate}
  @protected
  OcptProjectsManager get projectsManager;

  /// {@template open_cine_prod_tools.MixinOcptProjectPackageBloc.exportManager}
  /// Get the manager whose [OcptExportManager.saveLocationService] shows the native save dialog on
  /// desktop, and whose [OcptExportManager.shareService] hands the package to the OS share sheet on
  /// [OcptExportManager.isMobile] instead — `file_selector`'s `getSaveLocation` has no Android or
  /// iOS implementation.
  ///
  /// Reached through the manager rather than through [globalGetIt] for the reason
  /// [MixinOcptProjectPackageBloc.projectsManager] gives, and through the export manager rather
  /// than as a service of its own because every other export of this app asks the very same object
  /// where to write.
  /// {@endtemplate}
  @protected
  OcptExportManager get exportManager;

  /// Write whatever the mode still holds outside the database — a pending autosave, a debounced
  /// field edit — before the project file is copied into a package.
  ///
  /// The same hook `MixinOcptProjectVersionsBloc` declares, with the same signature, so a mode
  /// answers it once for both. Answers whether the export may go on: false writes no package.
  @protected
  Future<bool> flushPendingProjectWrites(Emitter<S> emitter);

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();

    on<OcptProjectPackageExportRequestedEvent>(_onExportRequested);
    on<OcptProjectPackageMissingFilesAskDismissedEvent>(_onMissingFilesAskDismissed);
    on<OcptProjectPackageExportConfirmedEvent>(_onExportConfirmed);
    on<OcptProjectPackageNoticeDismissedEvent>(_onNoticeDismissed);
  }

  /// Resolve what this export is about, flush whatever the caller still holds, scan the files the
  /// project references, and either ask about the missing ones or write the package straight
  /// away.
  ///
  /// [OcptProjectPackageExportRequestedEvent.target] wins when the caller named one (the home
  /// page's card); otherwise the project currently open is what this defaults to, and nothing is
  /// exported when there is neither — a mode's panel with no project open, exactly as today.
  ///
  /// The read-only-preview refusal only ever applies to that **default**: a version being
  /// previewed is a state of the project open in a mode, and a named target from the home page has
  /// nothing to do with it — the file it names is packaged exactly as it stands, open or not.
  Future<void> _onExportRequested(
    OcptProjectPackageExportRequestedEvent event,
    Emitter<S> emitter,
  ) async {
    if (_isWritingProjectPackage) {
      return;
    }

    final openProject = projectsManager.currentProject;
    final target = event.target ?? _openProjectTarget(openProject);
    if (target == null) {
      return;
    }

    if (event.target == null && openProject!.isReadOnly) {
      _logger.w(
        "A project package can't be written while a version is being previewed: it would carry "
        "the working copy rather than what is on screen",
      );
      return;
    }

    if (!await flushPendingProjectWrites(emitter)) {
      return;
    }

    final preflight = await projectsManager.scanProjectPackageAssets(
      projectFilePath: target.filePath,
    );
    if (preflight == null) {
      _logger.e(
        "The files referenced by a project can't be scanned, "
        "so no package can be written",
      );
      _emitNotice(
        emitter,
        const OcptProjectPackageNotice(kind: OcptProjectPackageNoticeKind.exportFailed),
      );
      return;
    }

    if (!preflight.isComplete) {
      emitter(state.copyWithPackagePreflightAsked(preflight: preflight, target: target));
      return;
    }

    await _writePackage(emitter, fileTypeLabel: event.fileTypeLabel, target: target);
  }

  /// Get the target an export defaults to when the request names none: the project currently open,
  /// or
  /// null while none is.
  OcptProjectPackageTarget? _openProjectTarget(OcptOpenProjectModel? project) =>
      project == null ? null : OcptProjectPackageTarget(filePath: project.path, name: project.name);

  /// Clear the missing-files question from the state, the mode having opened it.
  Future<void> _onMissingFilesAskDismissed(
    OcptProjectPackageMissingFilesAskDismissedEvent event,
    Emitter<S> emitter,
  ) async {
    emitter(state.copyWithPackagePreflightDismissed());
  }

  /// Write the package the user asked for despite the missing files.
  ///
  /// The pre-flight is not run again: it was run a moment ago and answered, and a file that
  /// vanished in between is reported by the write itself, whose own report is what the manifest
  /// carries to the other machine. The target it writes is the one [_onExportRequested] stored for
  /// this very question — see [MixinOcptProjectPackageState.projectPackagePendingExportTarget].
  Future<void> _onExportConfirmed(
    OcptProjectPackageExportConfirmedEvent event,
    Emitter<S> emitter,
  ) async {
    if (_isWritingProjectPackage) {
      return;
    }

    final target = state.projectPackagePendingExportTarget;
    if (target == null) {
      return;
    }

    emitter(state.copyWithPackageExportTargetConsumed());

    await _writePackage(emitter, fileTypeLabel: event.fileTypeLabel, target: target);
  }

  /// Clear the transient package notice currently shown, if any.
  Future<void> _onNoticeDismissed(
    OcptProjectPackageNoticeDismissedEvent event,
    Emitter<S> emitter,
  ) async {
    emitter(state.copyWithPackageNoticeDismissed());
  }

  /// Write the package and report what travelled — on desktop through the native save dialog
  /// ([_writeAndSavePackage]), on mobile through the OS share sheet or the device picker
  /// ([_writeMobilePackage]), [OcptExportManager.isMobile] telling the two apart exactly as every
  /// other export of this app's write funnel does: `file_selector`'s `getSaveLocation` has no
  /// Android or iOS implementation at all.
  ///
  /// Any exception either branch throws is caught here rather than in each of them, so both answer
  /// a failure the very same way.
  Future<void> _writePackage(
    Emitter<S> emitter, {
    required String fileTypeLabel,
    required OcptProjectPackageTarget target,
  }) async {
    _isWritingProjectPackage = true;
    try {
      if (exportManager.isMobile) {
        await _writeMobilePackage(emitter, target: target);
      } else {
        await _writeAndSavePackage(emitter, fileTypeLabel: fileTypeLabel, target: target);
      }
    } catch (error, stackTrace) {
      _logger.e(
        "A problem occurred when tried to package a project: "
        "${error.runtimeType}",
        null,
        stackTrace,
      );
      _emitNotice(
        emitter,
        const OcptProjectPackageNotice(kind: OcptProjectPackageNoticeKind.exportFailed),
      );
    } finally {
      _isWritingProjectPackage = false;
    }
  }

  /// On desktop, ask where to write the package through the native save dialog, write it there, and
  /// report what travelled.
  ///
  /// A cancelled save dialog is a silent no-op, exactly as it is for every other export of this
  /// app: the user closed a dialog they opened. A failure raises the transient notice, and a
  /// success raises it too — a package is a file that lands somewhere the user then has to find.
  Future<void> _writeAndSavePackage(
    Emitter<S> emitter, {
    required String fileTypeLabel,
    required OcptProjectPackageTarget target,
  }) async {
    final packagePath = await exportManager.saveLocationService.pickSaveLocation(
      suggestedFileName: ocptExportFileNameOf(
        projectName: target.name,
        extension: ocptPackageFileExtension,
      ),
      fileTypeLabel: fileTypeLabel,
      extensions: const [ocptPackageFileExtension],
    );
    if (packagePath == null) {
      // The user cancelled the save dialog.
      return;
    }

    final report = await _writePackageAt(emitter, target: target, packagePath: packagePath);
    if (report == null) {
      return;
    }

    _emitNotice(
      emitter,
      OcptProjectPackageNotice(
        kind: OcptProjectPackageNoticeKind.exportSucceeded,
        path: report.packagePath,
        skippedAssetCount: report.skippedAssets.length,
      ),
    );
  }

  /// Ask where the package goes, before writing it, then save it on the device or share it. A
  /// closed question writes nothing.
  Future<void> _writeMobilePackage(
    Emitter<S> emitter, {
    required OcptProjectPackageTarget target,
  }) async {
    switch (await exportManager.deviceSaveService.askDestination()) {
      case null:
        return;
      case OcptExportDestination.save:
        await _writeAndSavePackageOnDevice(emitter, target: target);
      case OcptExportDestination.share:
        await _writeAndSharePackage(emitter, target: target);
    }
  }

  /// Get a path of its own where a package of [target] is staged before it leaves the app.
  Future<String> _stagedPackagePath(OcptProjectPackageTarget target) async {
    final dir = await exportManager.shareService.stagingDirectory();

    return p.join(
      dir.path,
      ocptFileNameWithoutFolders(
        ocptExportFileNameOf(projectName: target.name, extension: ocptPackageFileExtension),
      ),
    );
  }

  /// Write the package into a temporary directory and save it on the device, where the person
  /// chooses. A cancelled picker is a silent no-op.
  Future<void> _writeAndSavePackageOnDevice(
    Emitter<S> emitter, {
    required OcptProjectPackageTarget target,
  }) async {
    final packagePath = await _stagedPackagePath(target);
    final OcptProjectPackageExportReport? report;
    var status = OcptDeviceSaveStatus.failed;
    try {
      report = await _writePackageAt(emitter, target: target, packagePath: packagePath);
      if (report != null) {
        status = await exportManager.deviceSaveService.saveStagedFile(report.packagePath);
      }
    } finally {
      await exportManager.shareService.discardStagingDirectory(p.dirname(packagePath));
    }
    if (report == null || status == OcptDeviceSaveStatus.cancelled) {
      return;
    }

    _emitNotice(
      emitter,
      status == OcptDeviceSaveStatus.failed
          ? const OcptProjectPackageNotice(kind: OcptProjectPackageNoticeKind.exportFailed)
          : OcptProjectPackageNotice(
              kind: OcptProjectPackageNoticeKind.exportSavedOnDevice,
              skippedAssetCount: report.skippedAssets.length,
            ),
    );
  }

  /// Share the package on mobile: write it into a `path_provider` temporary directory and hand it
  /// to [OcptExportManager.shareService]'s OS share sheet.
  ///
  /// No `sharePositionOrigin` is passed: Android needs none, and anchoring the popover this opens
  /// as on an iPad is a concern this export does not resolve yet. A share that could not be shown
  /// emits [OcptProjectPackageNoticeKind.exportFailed], and a dismissed share sheet is a silent
  /// no-op, exactly as a cancelled save dialog is on desktop — the user closed something
  /// they opened themselves.
  Future<void> _writeAndSharePackage(
    Emitter<S> emitter, {
    required OcptProjectPackageTarget target,
  }) async {
    final packagePath = await _stagedPackagePath(target);

    final report = await _writePackageAt(emitter, target: target, packagePath: packagePath);
    if (report == null) {
      return;
    }

    final status = await exportManager.shareService.shareFiles(paths: [report.packagePath]);
    if (status == OcptShareStatus.dismissed) {
      // The user dismissed the share sheet.
      return;
    }
    if (status == OcptShareStatus.failed) {
      _emitNotice(
        emitter,
        const OcptProjectPackageNotice(kind: OcptProjectPackageNoticeKind.exportFailed),
      );
      return;
    }

    _emitNotice(
      emitter,
      const OcptProjectPackageNotice(kind: OcptProjectPackageNoticeKind.exportShared),
    );
  }

  /// Write the package at [packagePath] through [OcptProjectsManager.exportProjectPackage] and
  /// return its report, or emit [OcptProjectPackageNoticeKind.exportFailed] and return null on
  /// failure — the one write both [_writeAndSavePackage] and [_writeAndSharePackage] share, so a
  /// package failing to build is reported the same sentence whichever door it was asked through.
  Future<OcptProjectPackageExportReport?> _writePackageAt(
    Emitter<S> emitter, {
    required OcptProjectPackageTarget target,
    required String packagePath,
  }) async {
    final result = await projectsManager.exportProjectPackage(
      projectFilePath: target.filePath,
      projectName: target.name,
      packageFilePath: packagePath,
    );

    final report = result.value;
    if (!result.status.isSuccess || report == null) {
      _logger.e("A project can't be packaged: ${result.status}");
      _emitNotice(
        emitter,
        const OcptProjectPackageNotice(kind: OcptProjectPackageNoticeKind.exportFailed),
      );
      return null;
    }

    return report;
  }

  /// Emit [notice], and clear any question left hanging along with it.
  ///
  /// The two always move together: whatever the outcome, the pre-flight's question has been
  /// answered by the time there is something to report, and a question outliving its own export
  /// would reopen on the next state change. The pending export target is cleared here too,
  /// defensively — by the time this runs it is already null on every path that ever set it,
  /// [_onExportConfirmed] having consumed it first.
  void _emitNotice(Emitter<S> emitter, OcptProjectPackageNotice notice) {
    emitter(state.copyWithPackageNoticed(notice: notice));
  }
}
