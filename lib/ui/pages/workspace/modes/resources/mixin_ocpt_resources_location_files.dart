// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/constants/ocpt_asset_file_types.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_locations_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_document_reader.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_owned_image_encoder.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_edit_bases.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_resources_edit_bases.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_owned_file_import_error.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_reload_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/abs_ocpt_view_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_announce_asset_added.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_announce_picture_rows.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_picked_owned_file.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_locations_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_state.dart';

/// The files the locations view adds to a location, its scouting photos and its filming permit
/// document: each is picked, read, copied into the project and announced to the other devices.
mixin MixinOcptResourcesLocationFiles
    on AbsOcptViewBloc<OcptResourcesLocationsState, OcptResourcesState, OcptResourcesBloc> {
  /// Get the manager used to access the project currently open.
  OcptProjectsManager get projectsManager;

  /// Get the service used to write locations.
  OcptLocationsService get locationsService;

  /// Get the manager used to show the native "open" dialog, or null for the registered one.
  FileSelectorManager? get fileSelectorManager;

  /// Get what reduces the picture picked for a scouting photo.
  OcptOwnedImageEncoder get encoder;

  /// Get what reads the document picked for a filming permit.
  OcptOwnedDocumentReader get documentReader;

  /// Get what the files of a new asset are sent through, or null for the registered sync manager.
  OcptSyncManager? get syncManager;

  /// Register the events of the files.
  void registerFileEvents() {
    on<OcptResourcesLocationPhotoAddRequestedEvent>(_onLocationPhotoAddRequested);
    on<OcptResourcesPermitDocumentPickRequestedEvent>(_onPermitDocumentPickRequested);
    on<OcptResourcesLocationFileImportErrorDismissedEvent>(_onFileImportErrorDismissed);
  }

  /// Ask for a picture through the native picker and add it to the scouting photos of location
  /// `event.locationId`, copied into the project. A cancelled dialog, or a picture that cannot be
  /// read, adds nothing. Nothing is picked for a location whose photo is already being added.
  Future<void> _onLocationPhotoAddRequested(
    OcptResourcesLocationPhotoAddRequestedEvent event,
    Emitter<OcptResourcesLocationsState> emitter,
  ) async {
    final locationId = event.locationId;
    final project = projectsManager.currentProject;
    if (project == null || state.importingPhotoLocationIds.contains(locationId)) {
      return;
    }

    final file = await ocptPickFile(
      fileSelectorManager: fileSelectorManager,
      allowedExtensions: ocptImageFileExtensions,
      label: event.fileTypeLabel,
      isExtensionChecked: false,
    );
    if (file == null || state.importingPhotoLocationIds.contains(locationId)) {
      return;
    }

    emitter(state.copyWithPhotoImport(locationId: locationId, isImporting: true));
    final read = await ocptReadPickedPhoto(file, encoder: encoder);
    final image = read.image;
    if (image != null) {
      await _addLocationFile(
        project: project,
        action: () => locationsService.addLocationPhoto(
          database: project.database,
          locationId: locationId,
          projectFilePath: project.path,
          image: image,
          label: file.name,
        ),
      );
    }

    // One emit, so that what listens for an error sees it once.
    emitter(
      state
          .copyWithPhotoImport(locationId: locationId, isImporting: false)
          .copyWithImportError(_errorIfOpen(project, read.error)),
    );
  }

  /// Ask for the filming permit document through the native picker and copy the file picked into
  /// the project. A cancelled dialog, or a file that cannot be taken, leaves the document the
  /// location has alone.
  Future<void> _onPermitDocumentPickRequested(
    OcptResourcesPermitDocumentPickRequestedEvent event,
    Emitter<OcptResourcesLocationsState> emitter,
  ) async {
    final locationId = event.locationId;
    final project = projectsManager.currentProject;
    if (project == null || state.importingDocumentLocationIds.contains(locationId)) {
      return;
    }

    // What the user saw when asking: the document another device may change meanwhile.
    final editBases = ocptLocationBases(modeBloc.state.locations, locationId, {
      'permitAssetId': (location) => location.permitAssetId,
    });
    final file = await ocptPickFile(
      fileSelectorManager: fileSelectorManager,
      allowedExtensions: ocptDocumentFileExtensions,
      label: event.fileTypeLabel,
      isExtensionChecked: false,
    );
    if (file == null || state.importingDocumentLocationIds.contains(locationId)) {
      return;
    }

    emitter(state.copyWithDocumentImport(locationId: locationId, isImporting: true));
    final read = await ocptReadPickedDocument(file, reader: documentReader);
    final document = read.document;
    if (document != null) {
      await _addLocationFile(
        project: project,
        editBases: editBases,
        action: () => locationsService.setPermitDocument(
          database: project.database,
          locationId: locationId,
          projectFilePath: project.path,
          document: document,
        ),
      );
    }

    emitter(
      state
          .copyWithDocumentImport(locationId: locationId, isImporting: false)
          .copyWithImportError(_errorIfOpen(project, read.error)),
    );
  }

  /// Write through [action] a file read for [project], unless the project is no longer the one
  /// open (reading takes long enough to close it, or to start previewing one of its versions),
  /// then announce it to the other devices and have the mode read the catalogue again.
  Future<void> _addLocationFile({
    required OcptOpenProjectModel project,
    required Future<OcptDatabaseResult<String>> Function() action,
    OcptEditBases editBases = const {},
  }) async {
    if (!_isStillOpen(project)) {
      return;
    }

    String? assetId;
    final written = await writeImmediately(
      () => ocptRunWithEditBases(editBases, () async {
        final added = await action();
        assetId = added.value;

        return OcptDatabaseOutcome(status: added.status, extraInfo: added.extraInfo);
      }),
    );
    if (written.isError) {
      addToMode(const OcptResourcesWriteFailedEvent());
      return;
    }

    final newAssetId = assetId;
    if (newAssetId == null) {
      return;
    }
    ocptAnnounceAssetAdded(newAssetId, syncManager: syncManager);

    if (!isClosing && !modeBloc.isClosing) {
      await modeBloc.reload({OcptResourcesReloadScope.snapshot});
    }
    // Left meanwhile: the mode that opened since may have read before the write landed.
    if (isClosing || modeBloc.isClosing) {
      ocptAnnouncePictureRows(const {'locations'}, syncManager: syncManager);
    }
  }

  /// Get [error] while [project] is still the one open, else that it no longer is: nothing was
  /// added, which is to be said should the view still be on screen.
  OcptOwnedFileImportError? _errorIfOpen(
    OcptOpenProjectModel project,
    OcptOwnedFileImportError? error,
  ) => _isStillOpen(project) ? error : OcptOwnedFileImportError.projectNotOpen;

  /// Tell whether [project] is still the one open, its database included.
  bool _isStillOpen(OcptOpenProjectModel project) =>
      identical(projectsManager.currentProject?.database, project.database);

  /// Forget the reason a picked file was not added, once it was shown.
  Future<void> _onFileImportErrorDismissed(
    OcptResourcesLocationFileImportErrorDismissedEvent event,
    Emitter<OcptResourcesLocationsState> emitter,
  ) async {
    emitter(state.copyWithImportErrorDismissed());
  }
}
