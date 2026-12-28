// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_asset_fetch_ahead.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_photo_files_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_photo_files_state.dart';

/// The bloc of the files of the photos of people, locations and elements, which the modes drawing
/// them share: it says when to look for them again, and asks for the image of the one opened.
///
/// It also watches the photo read full screen, whose viewer holds a copy of it: the viewer closes
/// once the photo is no longer in the project.
///
/// It reads no data of a mode and writes nothing in the project, so that it works under a read-only
/// preview and a file arriving redraws the pictures alone, leaving what is typed, what is selected
/// and where a list is scrolled as they are.
class OcptPhotoFilesBloc extends BlocForMixin<OcptPhotoFilesState> {
  /// The manager of the transfers, or null when there is none.
  final OcptSyncManager? _syncManager;

  /// The manager of the project open, or null when there is none.
  final OcptProjectsManager? _projectsManager;

  /// The logger of this bloc.
  final LogsHelper _logger = buildOcptLogsHelper('photoFiles');

  /// The subscription to the files arriving on this device, or null.
  StreamSubscription<Object?>? _arrivalsSubscription;

  /// The subscription to the writes which may remove the photo read full screen, or null.
  StreamSubscription<Object?>? _viewedSubscription;

  /// Class constructor. Each manager defaults to the one the global manager registered.
  OcptPhotoFilesBloc({OcptSyncManager? syncManager, OcptProjectsManager? projectsManager})
    : _syncManager = syncManager ?? _registered<OcptSyncManager>(),
      _projectsManager = projectsManager ?? _registered<OcptProjectsManager>(),
      super(const OcptPhotoFilesState.init()) {
    _arrivalsSubscription = _syncManager?.assetArrivals.listen((kinds) {
      if (!isClosed && kinds.any(ocptIsResourcePhotoAssetKind)) {
        add(const OcptPhotoFilesArrivedEvent());
      }
    });
  }

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptPhotoFilesArrivedEvent>(_onArrived);
    on<OcptPhotoImageRequestedEvent>(_onImageRequested);
    on<OcptPhotoViewedEvent>(_onViewed);
    on<OcptPhotoRemovedEvent>(_onRemoved);
    on<OcptPhotoViewClosedEvent>(_onViewClosed);
  }

  /// Have the photos looked for again.
  void _onArrived(OcptPhotoFilesArrivedEvent event, Emitter<OcptPhotoFilesState> emitter) {
    emitter(state.copyWith(revision: state.revision + 1));
  }

  /// Watch the photo read, in the place of the one read before.
  void _onViewed(OcptPhotoViewedEvent event, Emitter<OcptPhotoFilesState> emitter) {
    // One read again, brought back since it left, is told again when it leaves.
    emitter(
      state.copyWith(
        viewer: event.viewer,
        removedIds: {...state.removedIds}..remove(event.assetId),
      ),
    );
    final project = _projectsManager?.currentProject;
    if (project == null) {
      return;
    }

    unawaited(_viewedSubscription?.cancel());
    final database = project.fileDatabase;
    _viewedSubscription = database
        .tableUpdates(
          TableUpdateQuery.onAllTables([
            database.ocptAssetsTable,
            database.ocptPersonErasuresTable,
            database.ocptLocalErasuresTable,
          ]),
        )
        .listen((_) => unawaited(_lookFor(event.assetId)));
  }

  /// End the watch on the photo whose viewer closed.
  void _onViewClosed(OcptPhotoViewClosedEvent event, Emitter<OcptPhotoFilesState> emitter) {
    // Another viewer, of this photo or of another, may have opened while this one was closing.
    if (state.viewer == event.viewer) {
      unawaited(_viewedSubscription?.cancel());
      _viewedSubscription = null;
    }
  }

  /// Keep that a photo read is no longer in the project.
  void _onRemoved(OcptPhotoRemovedEvent event, Emitter<OcptPhotoFilesState> emitter) {
    emitter(state.copyWith(removedIds: {...state.removedIds, event.assetId}));
  }

  /// Tell the bloc when the photo of [assetId] is no longer in the project: its row is gone or
  /// deleted, or its person is erased, which a previewed version does not know of.
  Future<void> _lookFor(String assetId) async {
    final project = _projectsManager?.currentProject;
    if (project == null) {
      return;
    }

    try {
      final shown = project.database;
      final row = await (shown.select(
        shown.ocptAssetsTable,
      )..where((table) => table.id.equals(assetId))).getSingleOrNull();
      var isRemoved = row == null || row.isDeleted;
      if (row?.personId case final personId?) {
        final file = project.fileDatabase;
        final erased = await (file.select(
          file.ocptPersonErasuresTable,
        )..where((table) => table.personId.equals(personId))).get();
        final erasedHere = await (file.select(
          file.ocptLocalErasuresTable,
        )..where((table) => table.personId.equals(personId))).get();
        isRemoved = isRemoved || erased.isNotEmpty || erasedHere.isNotEmpty;
      }
      if (isRemoved && !isClosed) {
        add(OcptPhotoRemovedEvent(assetId: assetId));
      }
    } catch (error) {
      // The project may have been closed under the read: the viewer goes with it.
      _logger.w('The photo read could not be looked for: ${error.runtimeType}');
    }
  }

  /// Ask the relay for the image of one photo, and no other.
  Future<void> _onImageRequested(
    OcptPhotoImageRequestedEvent event,
    Emitter<OcptPhotoFilesState> emitter,
  ) async {
    final assetId = event.assetId;
    if (state.requestedIds.contains(assetId)) {
      return;
    }

    emitter(
      state.copyWith(
        requestedIds: {...state.requestedIds, assetId},
        failures: {...state.failures}..remove(assetId),
      ),
    );
    var status = await _syncManager?.requestAssetImage(assetId) ?? OcptBlobStatus.unsupported;
    if (status == OcptBlobStatus.unsupported && await _isRelayNotReached()) {
      status = OcptBlobStatus.unreachable;
    }
    if (!emitter.isDone) {
      emitter(
        state.copyWith(
          revision: state.revision + 1,
          requestedIds: {...state.requestedIds}..remove(assetId),
          failures: status == OcptBlobStatus.ok ? null : {...state.failures, assetId: status},
        ),
      );
    }
  }

  /// Tell whether the project is paired with a relay whose transfers do not run.
  Future<bool> _isRelayNotReached() async {
    final manager = _syncManager;
    final project = _projectsManager?.currentProject;

    return manager != null &&
        project != null &&
        !manager.isTransferringAssets &&
        await manager.loadPairedProjectId(project.fileDatabase) != null;
  }

  /// Get the registered manager [T], or null when there is none.
  static T? _registered<T extends Object>() {
    final managers = AbsGlobalManager.instance?.managers;

    return managers != null && managers.isRegistered<T>() ? managers.get<T>() : null;
  }

  /// Stop listening, then close.
  @override
  Future<void> close() async {
    await _arrivalsSubscription?.cancel();
    await _viewedSubscription?.cancel();

    return super.close();
  }
}
