// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_locations_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_media_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_people_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_candidates_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_index_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/ocpt_resources_snapshot.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_camera_body_use.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_scene_display_number.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';

/// The read of the resources mode's catalogue: every service's own read, joined into one
/// [OcptResourcesSnapshot].
class OcptResourcesSnapshotReader {
  /// The manager of the project currently open.
  final OcptProjectsManager _projectsManager;

  /// The service used to read the address book.
  final OcptPeopleService _peopleService;

  /// The service used to read the cast.
  final OcptRoleIndexService _roleIndexService;

  /// The service used to read the people seen for each role.
  final OcptRoleCandidatesService _roleCandidatesService;

  /// The service used to read the locations, their sets and the scenes.
  final OcptLocationsService _locationsService;

  /// The service used to read the physical elements catalogue.
  final OcptElementsService _elementsService;

  /// The service used to read the takes, which say what each camera body recorded.
  final OcptOnSetService _onSetService;

  /// The service used to read the recording devices, their reels and their lines.
  final OcptOnSetMediaService _onSetMediaService;

  /// Class constructor
  OcptResourcesSnapshotReader({
    required this._projectsManager,
    OcptPeopleService? peopleService,
    OcptRoleIndexService? roleIndexService,
    OcptRoleCandidatesService? roleCandidatesService,
    OcptLocationsService? locationsService,
    OcptElementsService? elementsService,
    OcptOnSetService? onSetService,
    OcptOnSetMediaService? onSetMediaService,
  }) : _peopleService = peopleService ?? _projectsManager.peopleService,
       _roleIndexService = roleIndexService ?? _projectsManager.roleIndexService,
       _roleCandidatesService = roleCandidatesService ?? _projectsManager.roleCandidatesService,
       _locationsService = locationsService ?? _projectsManager.locationsService,
       _elementsService = elementsService ?? _projectsManager.elementsService,
       _onSetService = onSetService ?? _projectsManager.onSetService,
       _onSetMediaService = onSetMediaService ?? _projectsManager.onSetMediaService;

  /// Read the whole resources catalogue of [project], joining the services' own reads into one
  /// [OcptResourcesSnapshot], with what the on-set mode's data says of the camera bodies. The
  /// scenes are those of the episode [screenplayId].
  ///
  /// The scenes are numbered with their episode's own prefix: the reader reads the project's live
  /// episodes through [_projectsManager]'s own `screenplayService` (never through
  /// [_locationsService], which `OcptScreenplayService` already depends on) and resolves the
  /// selected episode's number with `ocptEpisodePrefixNumberOf`, null on a single-episode project.
  @useResult
  Future<OcptDatabaseResult<OcptResourcesSnapshot>> read({
    required OcptOpenProjectModel project,
    required String screenplayId,
  }) async {
    final database = project.database;

    final peopleRead = await _peopleService.loadPeople(
      database: database,
      projectFilePath: project.path,
    );
    if (peopleRead.isError) {
      return OcptDatabaseResult<OcptResourcesSnapshot>(
        status: peopleRead.status,
        extraInfo: peopleRead.extraInfo,
      );
    }

    final people = peopleRead.value!;
    final rolesRead = await _roleIndexService.loadRoles(database: database);
    if (rolesRead.isError) {
      return OcptDatabaseResult<OcptResourcesSnapshot>(
        status: rolesRead.status,
        extraInfo: rolesRead.extraInfo,
      );
    }

    final roles = rolesRead.value!;
    final locationsRead = await _locationsService.loadLocations(
      database: database,
      projectFilePath: project.path,
    );
    if (locationsRead.isError) {
      return OcptDatabaseResult<OcptResourcesSnapshot>(
        status: locationsRead.status,
        extraInfo: locationsRead.extraInfo,
      );
    }

    final locations = locationsRead.value!;
    final elementsRead = await _elementsService.loadElements(
      database: database,
      projectFilePath: project.path,
    );
    if (elementsRead.isError) {
      return OcptDatabaseResult<OcptResourcesSnapshot>(
        status: elementsRead.status,
        extraInfo: elementsRead.extraInfo,
      );
    }

    final elements = elementsRead.value!;
    final candidatesRead = await _roleCandidatesService.loadCandidatesByRoleId(
      database: database,
      people: people,
    );
    if (candidatesRead.isError) {
      return OcptDatabaseResult<OcptResourcesSnapshot>(
        status: candidatesRead.status,
        extraInfo: candidatesRead.extraInfo,
      );
    }

    final candidatesByRoleId = candidatesRead.value!;
    final episodesRead = await _projectsManager.screenplayService.loadEpisodes(database: database);
    if (episodesRead.isError) {
      return OcptDatabaseResult<OcptResourcesSnapshot>(
        status: episodesRead.status,
        extraInfo: episodesRead.extraInfo,
      );
    }

    final scenesRead = await _locationsService.loadScenes(
      database: database,
      screenplayId: screenplayId,
      episodeNumber: ocptEpisodePrefixNumberOf(
        episodes: episodesRead.value!,
        screenplayId: screenplayId,
      ),
    );
    if (scenesRead.isError) {
      return OcptDatabaseResult<OcptResourcesSnapshot>(
        status: scenesRead.status,
        extraInfo: scenesRead.extraInfo,
      );
    }

    final scenes = scenesRead.value!;
    final mediaRead = await _onSetMediaService.loadMedia(database: database);
    if (mediaRead.isError) {
      return OcptDatabaseResult<OcptResourcesSnapshot>(
        status: mediaRead.status,
        extraInfo: mediaRead.extraInfo,
      );
    }

    final takesRead = await _onSetService.loadTakes(database: database);
    if (takesRead.isError) {
      return OcptDatabaseResult<OcptResourcesSnapshot>(
        status: takesRead.status,
        extraInfo: takesRead.extraInfo,
      );
    }

    final media = mediaRead.value!;

    return OcptDatabaseResult<OcptResourcesSnapshot>(
      status: OcptDatabaseStatus.ok,
      value: OcptResourcesSnapshot.build(
        people: people,
        roles: roles,
        locations: locations,
        elements: elements,
        candidatesByRoleId: candidatesByRoleId,
        scenes: scenes,
        cameraBodyUses: ocptCameraBodyUsesOf(
          elements: elements,
          devices: media.devices,
          loads: media.loads,
          lines: media.lines,
          takes: takesRead.value!,
        ),
      ),
    );
  }
}
