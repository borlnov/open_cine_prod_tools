// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_document_opening_service.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_local_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_file_state.dart';
import 'package:open_cine_prod_tools/types/ocpt_document_open_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_document_files_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_document_files_state.dart';

/// The bloc of the files of documents and receipts, which the modes showing them share: where each
/// one stands, downloading it and handing it to the system.
///
/// It reads no data of a mode and writes nothing in the project, so that it works under a read-only
/// preview and a file arriving redraws its line alone, leaving what is typed and what is selected
/// as they are. It reads again when a transfer moves, a file arrives or a change applied from
/// another device touches the assets, and after a file could not be opened, which is how one
/// deleted by hand is found out.
class OcptDocumentFilesBloc extends BlocForMixin<OcptDocumentFilesState> {
  /// The logger of this bloc.
  final LogsHelper _logger = buildOcptLogsHelper('documentFiles');

  /// The manager of the project open, or null when there is none.
  final OcptProjectsManager? _projectsManager;

  /// The manager of the transfers, or null when there is none.
  final OcptSyncManager? _syncManager;

  /// What hands a file to the system, or null for the projects manager's own.
  final OcptDocumentOpeningService? _openingService;

  /// Whether the device is a phone or a tablet, or null to ask the platform.
  final bool? _isMobile;

  /// The subscriptions to what makes the files be read again.
  final List<StreamSubscription<Object?>> _subscriptions;

  /// What ends when the last read asked for so far does: reads run one at a time, so that an older
  /// one never lands after a newer one.
  Future<void> _reads = Future.value();

  /// Class constructor. Each collaborator defaults to the one the global manager registered.
  OcptDocumentFilesBloc({
    OcptProjectsManager? projectsManager,
    OcptSyncManager? syncManager,
    this._openingService,
    this._isMobile,
  }) : _projectsManager = projectsManager ?? _registered<OcptProjectsManager>(),
       _syncManager = syncManager ?? _registered<OcptSyncManager>(),
       _subscriptions = [],
       super(const OcptDocumentFilesState.init()) {
    final manager = _syncManager;
    if (manager != null) {
      _subscriptions.addAll([
        manager.assetTransferChanges.listen((_) => _refresh()),
        manager.assetArrivals.listen((kinds) {
          if (kinds.contains(OcptAssetKind.document) || kinds.contains(OcptAssetKind.receipt)) {
            _refresh();
          }
        }),
        manager.appliedChanges.listen((changes) {
          if (changes.tableNames.contains('assets')) {
            _refresh();
          }
        }),
      ]);
    }
    _refresh();
  }

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptDocumentFilesRefreshedEvent>(_onRefreshed);
    on<OcptDocumentFileDownloadRequestedEvent>(_onDownloadRequested);
    on<OcptDocumentFileOpenRequestedEvent>(_onOpenRequested);
  }

  /// Ask for the files to be read again, unless this bloc is closing.
  void _refresh() {
    if (!isClosed) {
      add(const OcptDocumentFilesRefreshedEvent());
    }
  }

  /// Read where the files stand.
  Future<void> _onRefreshed(
    OcptDocumentFilesRefreshedEvent event,
    Emitter<OcptDocumentFilesState> emitter,
  ) => _read(emitter);

  /// Read where the files stand, after the reads already asked for, and emit it.
  Future<void> _read(Emitter<OcptDocumentFilesState> emitter) {
    final read = _reads.then((_) async {
      final manager = _syncManager;
      final project = _projectsManager?.currentProject;
      if (manager == null || project == null || emitter.isDone) {
        return;
      }

      try {
        final files = await manager.describeDocumentFiles(
          database: project.fileDatabase,
          projectFilePath: project.path,
        );
        if (!emitter.isDone) {
          final isTransferring = manager.isTransferringAssets;
          emitter(
            state.copyWith(
              files: files,
              isTransferring: isTransferring,
              // What failed while nothing was transferring says nothing of the transfers now.
              failedDownloadIds: isTransferring && !state.isTransferring ? const {} : null,
            ),
          );
        }
      } catch (error) {
        // What was read before stays shown, and nothing waits on this read for good.
        _logger.w('The files of the documents could not be read: ${error.runtimeType}');
      }
    });
    _reads = read;

    return read;
  }

  /// Ask the relay for a file, showing it on its way meanwhile.
  Future<void> _onDownloadRequested(
    OcptDocumentFileDownloadRequestedEvent event,
    Emitter<OcptDocumentFilesState> emitter,
  ) async {
    final assetId = event.assetId;
    final manager = _syncManager;
    if (manager == null || state.requestedIds.contains(assetId)) {
      return;
    }

    emitter(
      state.copyWith(
        requestedIds: {...state.requestedIds, assetId},
        failedDownloadIds: {...state.failedDownloadIds}..remove(assetId),
        failedOpenIds: {...state.failedOpenIds}..remove(assetId),
      ),
    );
    final status = await manager.requestAssetImage(assetId);
    await _read(emitter);
    if (!emitter.isDone) {
      emitter(
        state.copyWith(
          requestedIds: {...state.requestedIds}..remove(assetId),
          failedDownloadIds: status == OcptBlobStatus.ok
              ? null
              : {...state.failedDownloadIds, assetId},
        ),
      );
    }
  }

  /// Hand a file to the system.
  Future<void> _onOpenRequested(
    OcptDocumentFileOpenRequestedEvent event,
    Emitter<OcptDocumentFilesState> emitter,
  ) async {
    final asset = event.asset;
    final service = _openingService ?? _projectsManager?.documentOpeningService;
    if (service == null) {
      return;
    }

    emitter(state.copyWith(failedOpenIds: {...state.failedOpenIds}..remove(asset.id)));
    final status = await service.open(
      localPath: asset.localPath,
      label: asset.displayName,
      isOwned: ocptIsOwnedAssetPath(asset.path),
      isMobile: _isMobile ?? globalGetIt().get<PlatformManager>().isMobile,
      sharePositionOrigin: event.sharePositionOrigin,
    );
    if (status != OcptDocumentOpenStatus.failed || emitter.isDone) {
      return;
    }
    emitter(state.copyWith(failedOpenIds: {...state.failedOpenIds, asset.id}));

    // The file may have been deleted by hand: read where it stands again, and drop the failure
    // when there is nothing left to open.
    await _read(emitter);
    final files = state.files[asset.id];
    final isGone =
        files != null &&
        files != OcptDocumentFileState.onDevice &&
        files != OcptDocumentFileState.tooLargeForRelay;
    if (isGone && !emitter.isDone) {
      emitter(state.copyWith(failedOpenIds: {...state.failedOpenIds}..remove(asset.id)));
    }
  }

  /// Get the registered manager [T], or null when there is none.
  static T? _registered<T extends Object>() {
    final managers = AbsGlobalManager.instance?.managers;

    return managers != null && managers.isRegistered<T>() ? managers.get<T>() : null;
  }

  /// Stop listening, then close.
  @override
  Future<void> close() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }

    return super.close();
  }
}
