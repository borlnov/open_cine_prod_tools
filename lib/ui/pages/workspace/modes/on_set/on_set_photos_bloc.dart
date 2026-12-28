// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_photo_picker.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_photos_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_platform_on_set_photo_picker.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_continuity.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_owned_image_spec.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_transfer_state.dart';
import 'package:open_cine_prod_tools/types/ocpt_blob_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_photo_pick_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_photo_rejection.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_photo_source.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_view_events.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_gesture_push.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_photos_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

/// The bloc of the photos of the continuity view of the on-set mode: starting a photo, the sheet
/// saying what it shows, and the viewer of the photos already taken.
///
/// **Why a bloc of its own** rather than the notes bloc: the photos have a selection (the photo the
/// viewer shows), a draft that lives while its picture is reduced off the UI thread, and writes
/// through another service; none of that is the notes', and the two views never reference each
/// other. Both sit on the same panels of the mode.
///
/// A new photo is kept in this bloc's state, picture reduced, until "Save" writes it: the files and
/// the row in one go, then pushed to the other devices as a gesture. Reducing a picture and asking
/// the platform for one are both slow, so neither blocks an event handler other events wait on
/// longer than they must: the sheet opens on a progress first, and a sheet closed meanwhile drops
/// the result. Nothing is ever deleted: taking a photo off tombstones its row and leaves its files.
class OcptOnSetPhotosBloc
    extends AbsOcptViewBloc<OcptOnSetPhotosState, OcptOnSetState, OcptOnSetBloc> {
  /// The manager used to access the project currently open.
  final OcptProjectsManager _projectsManager;

  /// The service writing the photos.
  final OcptOnSetPhotosService _photosService;

  /// What asks the platform for a picture.
  final OcptOnSetPhotoPicker _picker;

  /// What reduces a picture to the files of a photo.
  final OcptOwnedImageEncoder _encoder;

  /// The push of a gesture to the other devices once it is written.
  final OcptOnSetGesturePush _gesturePush;

  /// The subscription to the moves of the transfers of the files, or null until the bloc listens.
  StreamSubscription<void>? _transfersSubscription;

  /// Whether the device is a phone or a tablet, which offers the camera and the gallery rather than
  /// a file chooser.
  final bool _isMobile;

  /// Class constructor, taking the mode bloc this view belongs to; each other collaborator
  /// defaulting to the one the global manager registered.
  OcptOnSetPhotosBloc({
    required super.modeBloc,
    OcptProjectsManager? projectsManager,
    OcptOnSetPhotosService? photosService,
    OcptOnSetPhotoPicker? picker,
    OcptOwnedImageEncoder? encoder,
    OcptSyncManager? syncManager,
    bool? isMobile,
  }) : _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _photosService =
           photosService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetPhotosService,
       _picker = picker ?? OcptPlatformOnSetPhotoPicker(),
       _encoder = encoder ?? const OcptOwnedImageEncoder(),
       _gesturePush = OcptOnSetGesturePush(syncManager: syncManager),
       _isMobile = isMobile ?? globalGetIt().get<PlatformManager>().isMobile,
       super(const OcptOnSetPhotosState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptOnSetPhotoRequestedEvent>(_onRequested);
    on<OcptOnSetPhotoSourceClosedEvent>(_onSourceClosed);
    on<OcptOnSetPhotoSourceChosenEvent>(_onSourceChosen);
    on<OcptOnSetPhotoScopeChangedEvent>(_onScopeChanged);
    on<OcptOnSetPhotoTopicChangedEvent>(_onTopicChanged);
    on<OcptOnSetPhotoRoleChangedEvent>(_onRoleChanged);
    on<OcptOnSetPhotoCaptionChangedEvent>(_onCaptionChanged);
    on<OcptOnSetPhotoSavedEvent>(_onSaved);
    on<OcptOnSetPhotoSheetClosedEvent>(_onSheetClosed);
    on<OcptOnSetPhotoViewerOpenedEvent>(_onViewerOpened);
    on<OcptOnSetPhotoViewerClosedEvent>(_onViewerClosed);
    on<OcptOnSetPhotoRemovedEvent>(_onRemoved);
    on<OcptOnSetPhotoRejectionDismissedEvent>(_onRejectionDismissed);
    on<OcptOnSetPhotosWriteErrorDismissedEvent>(_onWriteErrorDismissed);
    on<OcptOnSetPhotoImageAnsweredEvent>(_onImageAnswered);
    on<OcptOnSetPhotoTransfersChangedEvent>(_onTransfersChanged);

    _transfersSubscription = _gesturePush.resolve()?.assetTransferChanges.listen((_) {
      if (!isClosing) {
        add(const OcptOnSetPhotoTransfersChangedEvent());
      }
    });
    add(const OcptOnSetPhotoTransfersChangedEvent());
  }

  /// Close the viewer when the photo it shows is gone, and the sheet of a new photo when the shot
  /// it was about is.
  @override
  Future<void> onModeStateChanged(
    OcptViewModeStateChangedEvent<OcptOnSetState> event,
    Emitter<OcptOnSetPhotosState> emitter,
  ) async {
    final viewedId = state.viewedPhotoId;
    if (event.hasReloaded) {
      add(const OcptOnSetPhotoTransfersChangedEvent());
    }
    if (event.hasReloaded &&
        viewedId != null &&
        !modeBloc.state.photos.any((photo) => photo.id == viewedId)) {
      emitter(state.copyWithViewerClosed());
      if (modeBloc.state.panel == OcptOnSetPanel.photoViewer) {
        addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.continuity));
      }
    }
  }

  /// Start a photo: a phone asks where the picture comes from, a desktop opens its file chooser.
  Future<void> _onRequested(
    OcptOnSetPhotoRequestedEvent event,
    Emitter<OcptOnSetPhotosState> emitter,
  ) async {
    if (modeBloc.state.isReadOnly || modeBloc.state.shownShot == null) {
      return;
    }

    if (_isMobile) {
      addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.photoSource));
    } else {
      add(const OcptOnSetPhotoSourceChosenEvent(source: OcptOnSetPhotoSource.file));
    }
  }

  /// Give up choosing where the picture comes from.
  Future<void> _onSourceClosed(
    OcptOnSetPhotoSourceClosedEvent event,
    Emitter<OcptOnSetPhotosState> emitter,
  ) async {
    if (modeBloc.state.panel == OcptOnSetPanel.photoSource) {
      addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.continuity));
    }
  }

  /// Ask the platform for a picture, open the sheet on a progress, reduce the picture and hand it
  /// to the sheet; a refused picture or a sheet closed meanwhile leaves the continuity view.
  Future<void> _onSourceChosen(
    OcptOnSetPhotoSourceChosenEvent event,
    Emitter<OcptOnSetPhotosState> emitter,
  ) async {
    if (modeBloc.state.isReadOnly || modeBloc.state.shownShot == null) {
      return;
    }

    if (modeBloc.state.panel == OcptOnSetPanel.photoSource) {
      addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.continuity));
    }

    final pick = await _picker.pick(event.source);
    final bytes = pick.bytes;
    if (isClosing || pick.status == OcptOnSetPhotoPickStatus.cancelled) {
      return;
    }

    if (pick.status == OcptOnSetPhotoPickStatus.failed || bytes == null) {
      emitter(state.copyWithRejection(rejection: OcptOnSetPhotoRejection.pickFailed));
      return;
    }

    emitter(state.copyToProcessing());
    addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.photo));

    final encoded = await _encoder.encode(
      bytes,
      alreadyReduced: pick.isAlreadyReduced,
      spec: OcptOwnedImageSpec.onSetPhoto,
    );
    if (isClosing || !state.isSheetOpen) {
      return;
    }

    if (encoded == null) {
      emitter(
        state.copyWithSheetClosed().copyWithRejection(
          rejection: OcptOnSetPhotoRejection.notAPicture,
        ),
      );
      addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.continuity));
      return;
    }

    emitter(state.copyWithDraft(draft: encoded));
  }

  /// Say what the new photo is about: the whole sequence or the shot shown.
  Future<void> _onScopeChanged(
    OcptOnSetPhotoScopeChangedEvent event,
    Emitter<OcptOnSetPhotosState> emitter,
  ) async {
    emitter(state.copyWithEdits(isWholeSequence: event.isWholeSequence));
  }

  /// Choose the topic of the new photo.
  Future<void> _onTopicChanged(
    OcptOnSetPhotoTopicChangedEvent event,
    Emitter<OcptOnSetPhotosState> emitter,
  ) async {
    emitter(state.copyWithEdits(topic: event.topic));
  }

  /// Choose the character of the new photo, or none.
  Future<void> _onRoleChanged(
    OcptOnSetPhotoRoleChangedEvent event,
    Emitter<OcptOnSetPhotosState> emitter,
  ) async {
    emitter(state.copyWithEdits(roleId: event.roleId, isRoleCleared: event.roleId == null));
  }

  /// Keep the caption typed.
  Future<void> _onCaptionChanged(
    OcptOnSetPhotoCaptionChangedEvent event,
    Emitter<OcptOnSetPhotosState> emitter,
  ) async {
    emitter(state.copyWithEdits(caption: event.caption));
  }

  /// Write the new photo as it stands, then show the continuity view again.
  Future<void> _onSaved(
    OcptOnSetPhotoSavedEvent event,
    Emitter<OcptOnSetPhotosState> emitter,
  ) async {
    final draft = state.draft;
    final project = _projectsManager.currentProject;
    final shot = modeBloc.state.shownShot;
    final sequence = shot == null ? null : modeBloc.state.sequenceOfShot(shot.id);
    if (draft == null ||
        project == null ||
        shot == null ||
        sequence == null ||
        modeBloc.state.isReadOnly) {
      return;
    }

    final isWholeSequence = state.isWholeSequence;
    final topic = state.topic;
    final roleId = state.roleId;
    final caption = state.caption;
    String? addedId;
    final written = await writeImmediately(() async {
      final added = await _photosService.addPhoto(
        database: project.database,
        projectFilePath: project.path,
        photo: draft,
        shotId: isWholeSequence ? null : shot.id,
        sceneId: isWholeSequence ? sequence.sceneId : null,
        topic: topic,
        roleId: roleId,
        caption: caption,
      );
      if (!added.isError) {
        addedId = added.value;
      }

      return OcptDatabaseOutcome(status: added.status, extraInfo: added.extraInfo);
    });
    if (written.isError) {
      emitter(state.copyToWriteFailed());
      return;
    }
    // The files go up before and after the row does: the manager pushes the row in between.
    final manager = _gesturePush.resolve();
    final id = addedId;
    if (manager != null && id != null) {
      unawaited(manager.announceAssetAdded(id));
    } else {
      unawaited(_gesturePush());
    }

    if (!await modeBloc.reload({OcptOnSetReloadScope.onSet})) {
      return;
    }

    emitter(state.copyWithSheetClosed());
    if (modeBloc.state.panel == OcptOnSetPanel.photo) {
      addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.continuity));
    }
  }

  /// Close the sheet of the new photo, dropping it.
  Future<void> _onSheetClosed(
    OcptOnSetPhotoSheetClosedEvent event,
    Emitter<OcptOnSetPhotosState> emitter,
  ) async {
    emitter(state.copyWithSheetClosed());
    if (modeBloc.state.panel == OcptOnSetPanel.photo) {
      addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.continuity));
    }
  }

  /// Open the viewer on the photo the event names, when it is one the mode holds.
  Future<void> _onViewerOpened(
    OcptOnSetPhotoViewerOpenedEvent event,
    Emitter<OcptOnSetPhotosState> emitter,
  ) async {
    if (!modeBloc.state.photos.any((photo) => photo.id == event.photoId)) {
      return;
    }

    emitter(
      state.copyWithViewing(
        photoId: event.photoId,
        isFromContinuity: modeBloc.state.panel == OcptOnSetPanel.continuity,
      ),
    );
    addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.photoViewer));
    final entry = state.transfers.entryOf(event.photoId);
    if (entry.state == OcptAssetTransferState.thumbnailOnly) {
      unawaited(_requestImage(event.photoId));
    }
  }

  /// Ask for the image of the photo [photoId], then read again where the files stand.
  Future<void> _requestImage(String photoId) async {
    final status = await _gesturePush.resolve()?.requestAssetImage(photoId);
    if (isClosing) {
      return;
    }
    if (status != null) {
      add(OcptOnSetPhotoImageAnsweredEvent(photoId: photoId, status: status));
    }
    add(const OcptOnSetPhotoTransfersChangedEvent());
  }

  /// Keep why the image of the photo shown did not come.
  void _onImageAnswered(
    OcptOnSetPhotoImageAnsweredEvent event,
    Emitter<OcptOnSetPhotosState> emitter,
  ) {
    if (state.viewedPhotoId != event.photoId || event.status == OcptBlobStatus.ok) {
      return;
    }

    emitter(state.copyWithViewedFailure(failure: event.status));
  }

  /// Read again where the files of the photos stand, and ask for the images of the photos of the
  /// day's sequences to be downloaded ahead.
  Future<void> _onTransfersChanged(
    OcptOnSetPhotoTransfersChangedEvent event,
    Emitter<OcptOnSetPhotosState> emitter,
  ) async {
    final manager = _gesturePush.resolve();
    final project = _projectsManager.currentProject;
    if (manager == null || project == null) {
      return;
    }

    manager.prefetchAssets(_photoIdsOfDay());
    final overview = await manager.describeAssetTransfers(
      database: project.fileDatabase,
      projectFilePath: project.path,
    );
    if (!isClosing && overview != state.transfers) {
      emitter(state.copyWithTransfers(transfers: overview));
    }
  }

  /// Get the ids of the photos about the sequences of the shots of the day followed.
  Set<String> _photoIdsOfDay() {
    final mode = modeBloc.state;
    final takeShotIds = {
      for (final takes in mode.takesByShotId.entries)
        for (final take in takes.value) take.id: takes.key,
    };
    final ids = <String>{};
    final seen = <String>{};
    for (final shot in mode.dayShots) {
      final sequence = mode.sequenceOfShot(shot.id);
      if (sequence == null || !seen.add(sequence.sceneId)) {
        continue;
      }

      ids.addAll(
        ocptOnSetPhotosOfSequence(
          photos: mode.photos,
          sequence: sequence,
          takeShotIds: takeShotIds,
        ).map((photo) => photo.id),
      );
    }

    return ids;
  }

  /// Close the viewer and go back to where it was opened: the continuity view, or the body.
  Future<void> _onViewerClosed(
    OcptOnSetPhotoViewerClosedEvent event,
    Emitter<OcptOnSetPhotosState> emitter,
  ) async {
    final isFromContinuity = state.isViewerFromContinuity;
    emitter(state.copyWithViewerClosed());
    if (modeBloc.state.panel != OcptOnSetPanel.photoViewer) {
      return;
    }

    addToMode(
      isFromContinuity
          ? const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.continuity)
          : const OcptOnSetPanelClosedEvent(),
    );
  }

  /// Run [removal] on [database] as an immediate write, and answer what it answered.
  @useResult
  Future<OcptDatabaseOutcome> _removeThrough(
    OcptProjectDatabase database,
    Future<OcptDatabaseOutcome> Function(OcptProjectDatabase database) removal,
  ) => writeImmediately(() => removal(database));

  /// Take the photo the event names off; the viewer, when it showed it, closes with the reload.
  Future<void> _onRemoved(
    OcptOnSetPhotoRemovedEvent event,
    Emitter<OcptOnSetPhotosState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null || modeBloc.state.isReadOnly) {
      return;
    }

    final written = await _removeThrough(
      project.database,
      (database) => _photosService.removePhoto(database: database, photoId: event.photoId),
    );
    if (written.isError) {
      emitter(state.copyToWriteFailed());
      return;
    }
    unawaited(_gesturePush());

    final isReloaded = await modeBloc.reload({OcptOnSetReloadScope.onSet});
    if (isReloaded && state.viewedPhotoId == event.photoId) {
      emitter(state.copyWithViewerClosed());
      if (modeBloc.state.panel == OcptOnSetPanel.photoViewer) {
        addToMode(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.continuity));
      }
    }
  }

  /// Tell that what was refused was shown.
  Future<void> _onRejectionDismissed(
    OcptOnSetPhotoRejectionDismissedEvent event,
    Emitter<OcptOnSetPhotosState> emitter,
  ) async {
    emitter(state.copyWithRejection(rejection: OcptOnSetPhotoRejection.none));
  }

  /// Dismiss the write error.
  Future<void> _onWriteErrorDismissed(
    OcptOnSetPhotosWriteErrorDismissedEvent event,
    Emitter<OcptOnSetPhotosState> emitter,
  ) async {
    emitter(state.copyWithWriteErrorDismissed());
  }

  /// Stop listening to the transfers, then close.
  @override
  Future<void> close() async {
    await _transfersSubscription?.cancel();
    _transfersSubscription = null;

    return super.close();
  }
}
