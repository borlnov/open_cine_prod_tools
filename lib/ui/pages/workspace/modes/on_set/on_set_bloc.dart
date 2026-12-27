// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart' show protected, useResult;
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_router_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_media_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_notes_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_photos_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_sound_only_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_tags_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_list_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_storyboard_service.dart';
import 'package:open_cine_prod_tools/models/ocpt_active_shot.dart';
import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/models/ocpt_episode.dart';
import 'package:open_cine_prod_tools/models/ocpt_floor_plan_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_media.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_note.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_photo.dart';
import 'package:open_cine_prod_tools/models/ocpt_on_set_places.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_schedule_snapshot.dart';
import 'package:open_cine_prod_tools/models/ocpt_take.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_tag.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_day.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_applied_changes.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mixin_ocpt_mode_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mixin_ocpt_project_package_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_page_setup_loading.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/ocpt_shot_lists_read.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

/// The bloc of the on-set mode: the mode bloc of the shoot followed from the set.
///
/// It reads the whole schedule and every episode's shot list (the shared `ocptReadShotLists`, a
/// shooting day belonging to no episode), and what the mode keeps of the shoot itself (the shot
/// being shot on each day). It holds the shared selection — the day followed and the shot looked
/// at, if it is not the current one — and the chrome (the sheet that is open, the text size of the
/// device). What the shot does (designating, validating) belongs to `OcptOnSetShotBloc`, which
/// writes through the services and then asks this bloc to read the data again ([reload]).
///
/// The mode opens on today's day, failing that the next one, failing that the last one shot
/// (`ocptOnSetDefaultDay`). A reload keeps the day followed while it exists.
class OcptOnSetBloc extends BlocForMixin<OcptOnSetState>
    with
        MixinAsyncInitBloc<OcptOnSetState>,
        MixinOcptProjectPackageBloc<OcptOnSetState>,
        MixinOcptModeBloc<OcptOnSetState, OcptOnSetReloadScope> {
  /// The manager used to access the project currently open.
  final OcptProjectsManager _projectsManager;

  /// The manager used to load and persist the text size of this device.
  final OcptPropertiesManager _propertiesManager;

  /// The router manager used to navigate back to the home page when leaving the workspace.
  final OcptRouterManager _routerManager;

  /// The service used to read the schedule.
  final OcptScheduleService _scheduleService;

  /// The service used to read the shot lists.
  final OcptShotListService _shotListService;

  /// The service used to read each shot's storyboard, which the shot lists read goes through.
  final OcptStoryboardService _storyboardService;

  /// The service used to read what the mode keeps of the shoot itself.
  final OcptOnSetService _onSetService;

  /// The service used to read the recording devices and what they recorded.
  final OcptOnSetMediaService _onSetMediaService;

  /// The service used to read the locations and the sets a sound can be attached to.
  final OcptOnSetSoundOnlyService _onSetSoundOnlyService;

  /// The service used to read the notes of the takes.
  final OcptOnSetTagsService _onSetTagsService;

  /// The service used to read the continuity notes.
  final OcptOnSetNotesService _onSetNotesService;

  /// The service used to read the continuity photos.
  final OcptOnSetPhotosService _onSetPhotosService;

  /// The service used to read the breakdown's elements, which the trades prepare from.
  final OcptElementsService _elementsService;

  /// The manager the project package export goes through.
  final OcptExportManager _exportManager;

  /// {@macro open_cine_prod_tools.MixinOcptProjectPackageBloc.projectsManager}
  @protected
  @override
  OcptProjectsManager get projectsManager => _projectsManager;

  /// {@macro open_cine_prod_tools.MixinOcptProjectPackageBloc.exportManager}
  @protected
  @override
  OcptExportManager get exportManager => _exportManager;

  /// {@template open_cine_prod_tools.modeBlocConstructor}
  /// Class constructor, each collaborator defaulting to the one the global manager registered.
  /// {@endtemplate}
  OcptOnSetBloc({
    OcptProjectsManager? projectsManager,
    OcptPropertiesManager? propertiesManager,
    OcptRouterManager? routerManager,
    OcptScheduleService? scheduleService,
    OcptShotListService? shotListService,
    OcptStoryboardService? storyboardService,
    OcptOnSetService? onSetService,
    OcptOnSetMediaService? onSetMediaService,
    OcptOnSetSoundOnlyService? onSetSoundOnlyService,
    OcptOnSetTagsService? onSetTagsService,
    OcptOnSetNotesService? onSetNotesService,
    OcptOnSetPhotosService? onSetPhotosService,
    OcptElementsService? elementsService,
    OcptExportManager? exportManager,
  }) : _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _propertiesManager = propertiesManager ?? globalGetIt().get<OcptPropertiesManager>(),
       _routerManager = routerManager ?? globalGetIt().get<OcptRouterManager>(),
       _exportManager = exportManager ?? globalGetIt().get<OcptExportManager>(),
       _scheduleService =
           scheduleService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).scheduleService,
       _shotListService =
           shotListService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).shotListService,
       _storyboardService =
           storyboardService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).storyboardService,
       _onSetService =
           onSetService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetService,
       _onSetMediaService =
           onSetMediaService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetMediaService,
       _onSetSoundOnlyService =
           onSetSoundOnlyService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetSoundOnlyService,
       _onSetTagsService =
           onSetTagsService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetTagsService,
       _onSetNotesService =
           onSetNotesService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetNotesService,
       _onSetPhotosService =
           onSetPhotosService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).onSetPhotosService,
       _elementsService =
           elementsService ??
           (projectsManager ?? globalGetIt().get<OcptProjectsManager>()).elementsService,
       super(OcptOnSetState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    on<OcptOnSetBackRequestedEvent>(_onBackRequested);
    on<OcptOnSetPanelToggledEvent>(_onPanelToggled);
    on<OcptOnSetPanelClosedEvent>(_onPanelClosed);
    on<OcptOnSetDaySelectedEvent>(_onDaySelected);
    on<OcptOnSetShotConsultedEvent>(_onShotConsulted);
    onAwaited<OcptOnSetLiveRestoredEvent>(_onLiveRestored);
    on<OcptOnSetTextSizeSelectedEvent>(_onTextSizeSelected);
    on<OcptOnSetRoleSelectedEvent>(_onRoleSelected);
    on<OcptOnSetPrepSegmentSelectedEvent>(_onPrepSegmentSelected);
    on<OcptOnSetSoundOnlyListOpenedEvent>(_onSoundOnlyListOpened);
    on<OcptOnSetStoryboardViewedEvent>(_onStoryboardViewed);
    on<OcptOnSetAskedTakeNumberChangedEvent>(_onAskedTakeNumberChanged);
  }

  /// {@macro act_flutter_utility.MixinAsyncInitBloc.initAsyncBloc}
  ///
  /// Loads the mode for the first time, see [_load].
  @protected
  @override
  Future<void> initAsyncBloc({required Emitter<OcptOnSetState> emit}) async {
    await super.initAsyncBloc(emit: emit);
    final _ = await _load(emit);
  }

  /// Write whatever the mode still holds before the project is copied into a package.
  ///
  /// This mode holds no typed edit, so nothing is left to write beyond the views' flushers.
  @protected
  @override
  Future<bool> flushPendingProjectWrites(Emitter<OcptOnSetState> emitter) =>
      flushAllPendingWritesIn(emitter);

  /// {@macro open_cine_prod_tools.MixinOcptModeBloc.flushAllPendingWritesIn}
  ///
  /// This mode holds no typed edit: a shot is designated or validated by a tap, written at once.
  @protected
  @override
  Future<bool> flushAllPendingWritesIn(Emitter<OcptOnSetState> emitter) async {
    final run = await runPendingWritesFlushers();

    return !run.hasFailed;
  }

  /// {@macro open_cine_prod_tools.MixinOcptModeBloc.reloadScopesForAppliedChanges}
  ///
  /// In this mode: every scope, since whatever another replica's changes touched may be on screen
  /// (the shot being shot, a shot validated, a day moved) and a read of the shared data is cheap.
  @protected
  @override
  Set<OcptOnSetReloadScope> reloadScopesForAppliedChanges(OcptAppliedChanges changes) =>
      OcptOnSetReloadScope.values.toSet();

  /// {@macro open_cine_prod_tools.MixinOcptModeBloc.reloadScopesForArrivedAssets}
  ///
  /// In this mode: the plan, which reads the panels and the floor plans, for either of their
  /// pictures.
  @protected
  @override
  Set<OcptOnSetReloadScope> reloadScopesForArrivedAssets(Set<OcptAssetKind> kinds) => {
    if (kinds.contains(OcptAssetKind.storyboardPanelImage) ||
        kinds.contains(OcptAssetKind.floorPlanUnderlay))
      OcptOnSetReloadScope.plan,
  };

  /// {@macro open_cine_prod_tools.MixinOcptModeBloc.reloadScopesIn}
  ///
  /// Reading the plan also reconciles the selection against what was read: a day or a shot looked
  /// at that disappeared is dropped rather than trusted to still mean something.
  @protected
  @override
  Future<bool> reloadScopesIn(
    Set<OcptOnSetReloadScope> scopes,
    Emitter<OcptOnSetState> emitter,
  ) async {
    final project = _projectsManager.currentProject;
    if (project == null) {
      return false;
    }

    OcptScheduleSnapshot? schedule;
    OcptShotListsRead? shotLists;
    List<OcptFloorPlanSnapshot>? floorPlans;
    List<OcptElement>? elements;
    Map<String, OcptActiveShot>? activeShots;
    Map<String, List<OcptTake>>? takesByShotId;
    List<OcptTake>? soundOnlyTakes;
    OcptOnSetPlaces? places;
    List<OcptTakeTag>? tags;
    OcptOnSetMedia? media;
    List<OcptOnSetNote>? notes;
    List<OcptOnSetPhoto>? photos;
    Map<String, String>? scriptTexts;
    OcptPageSetup? pageSetup;

    // A switch statement over an enum must name every value: a scope added to the enum does not
    // compile until it is read here.
    for (final scope in scopes) {
      switch (scope) {
        case OcptOnSetReloadScope.plan:
          final scheduleRead = await _scheduleService.loadSchedule(database: project.database);
          final shotListsRead = await _loadShotLists(project);
          if (scheduleRead.isError || shotListsRead.isError) {
            return false;
          }

          final textsRead = await _loadScriptTexts(project, shotListsRead.value!.episodes);
          if (textsRead == null) {
            return false;
          }

          final floorPlansRead = await _loadFloorPlans(project, shotListsRead.value!.episodes);
          if (floorPlansRead == null) {
            return false;
          }

          final elementsRead = await _elementsService.loadElements(
            database: project.database,
            projectFilePath: project.path,
          );
          if (elementsRead.isError) {
            return false;
          }

          final pageSetupRead = await ocptLoadPageSetup(
            project: project,
            projectsManager: _projectsManager,
            propertiesManager: _propertiesManager,
          );
          if (pageSetupRead.isError) {
            return false;
          }

          pageSetup = pageSetupRead.value;
          schedule = scheduleRead.value;
          shotLists = shotListsRead.value;
          floorPlans = floorPlansRead;
          elements = elementsRead.value;
          scriptTexts = textsRead;
        case OcptOnSetReloadScope.onSet:
          final read = await _onSetService.loadActiveShots(database: project.database);
          if (read.isError) {
            return false;
          }

          final takesRead = await _onSetService.loadTakes(database: project.database);
          if (takesRead.isError) {
            return false;
          }

          final mediaRead = await _onSetMediaService.loadMedia(database: project.database);
          if (mediaRead.isError) {
            return false;
          }

          final placesRead = await _onSetSoundOnlyService.loadPlaces(database: project.database);
          if (placesRead.isError) {
            return false;
          }

          final tagsRead = await _onSetTagsService.loadTags(database: project.database);
          if (tagsRead.isError) {
            return false;
          }

          final notesRead = await _onSetNotesService.loadNotes(database: project.database);
          if (notesRead.isError) {
            return false;
          }

          final photosRead = await _onSetPhotosService.loadPhotos(database: project.database);
          if (photosRead.isError) {
            return false;
          }

          activeShots = read.value;
          tags = tagsRead.value;
          notes = notesRead.value;
          photos = photosRead.value;
          takesByShotId = _groupByShot(takesRead.value!);
          soundOnlyTakes = _improvised(takesRead.value!);
          places = placesRead.value;
          media = mediaRead.value;
      }
    }

    if (schedule != null && shotLists != null) {
      final selectedDayId = state.selectedDayId;
      final isDayDropped = selectedDayId != null && !schedule.daysById.containsKey(selectedDayId);
      final consultedShotId = state.consultedShotId;
      final isConsultedShotDropped =
          consultedShotId != null &&
          !shotLists.shotLists.any((list) => list.shotsById.containsKey(consultedShotId));

      emitter(
        state.copyWithReloadedPlan(
          schedule: schedule,
          shotLists: shotLists.shotLists,
          episodes: shotLists.episodes,
          storyboardPanelsByShotId: shotLists.storyboardPanelsByShotId,
          floorPlans: floorPlans,
          elements: elements,
          scriptTexts: scriptTexts,
          pageSetup: pageSetup,
          replacementDayId: ocptOnSetDefaultDay(schedule.days, DateTime.now())?.id,
          isDayDropped: isDayDropped,
          isConsultedShotDropped: isConsultedShotDropped,
        ),
      );
    }

    if (activeShots != null) {
      emitter(
        state.copyWithReloadedOnSet(
          activeShots: activeShots,
          takesByShotId: takesByShotId,
          soundOnlyTakes: soundOnlyTakes,
          places: places,
          tags: tags,
          media: media,
          notes: notes,
          photos: photos,
        ),
      );
    }

    return true;
  }

  /// Read the whole mode afresh, and choose the day it opens on.
  ///
  /// Queued with the views' reloads: a read made here but emitted after a newer one would put older
  /// data over it. Answers false when something could not be read, in which case nothing is
  /// emitted.
  @useResult
  Future<bool> _load(Emitter<OcptOnSetState> emitter) async {
    final textSize = await _propertiesManager.onSetTextSize.loadOr(OcptOnSetTextSize.normal);
    final role = await _propertiesManager.onSetRole.loadOr(OcptOnSetRole.scriptSupervisor);
    final project = _projectsManager.currentProject;
    if (project == null) {
      emitter(state.copyToLoadedWithoutProject(textSize: textSize, role: role));
      return true;
    }

    return runSerially(() async {
      final scheduleRead = await _scheduleService.loadSchedule(database: project.database);
      if (scheduleRead.isError) {
        return false;
      }

      final shotListsRead = await _loadShotLists(project);
      if (shotListsRead.isError) {
        return false;
      }

      final floorPlansRead = await _loadFloorPlans(project, shotListsRead.value!.episodes);
      if (floorPlansRead == null) {
        return false;
      }

      final activeShotsRead = await _onSetService.loadActiveShots(database: project.database);
      if (activeShotsRead.isError) {
        return false;
      }

      final takesRead = await _onSetService.loadTakes(database: project.database);
      if (takesRead.isError) {
        return false;
      }

      final mediaRead = await _onSetMediaService.loadMedia(database: project.database);
      if (mediaRead.isError) {
        return false;
      }

      final placesRead = await _onSetSoundOnlyService.loadPlaces(database: project.database);
      if (placesRead.isError) {
        return false;
      }

      final tagsRead = await _onSetTagsService.loadTags(database: project.database);
      if (tagsRead.isError) {
        return false;
      }

      final notesRead = await _onSetNotesService.loadNotes(database: project.database);
      if (notesRead.isError) {
        return false;
      }

      final photosRead = await _onSetPhotosService.loadPhotos(database: project.database);
      if (photosRead.isError) {
        return false;
      }

      final elementsRead = await _elementsService.loadElements(
        database: project.database,
        projectFilePath: project.path,
      );
      if (elementsRead.isError) {
        return false;
      }

      final scriptTexts = await _loadScriptTexts(project, shotListsRead.value!.episodes);
      if (scriptTexts == null) {
        return false;
      }

      final pageSetupRead = await ocptLoadPageSetup(
        project: project,
        projectsManager: _projectsManager,
        propertiesManager: _propertiesManager,
      );
      if (pageSetupRead.isError) {
        return false;
      }

      final schedule = scheduleRead.value!;
      final shotLists = shotListsRead.value!;
      emitter(
        state.copyToLoaded(
          title: project.name,
          isReadOnly: project.isReadOnly,
          schedule: schedule,
          shotLists: shotLists.shotLists,
          episodes: shotLists.episodes,
          storyboardPanelsByShotId: shotLists.storyboardPanelsByShotId,
          floorPlans: floorPlansRead,
          elements: elementsRead.value!,
          activeShots: activeShotsRead.value!,
          takesByShotId: _groupByShot(takesRead.value!),
          soundOnlyTakes: _improvised(takesRead.value!),
          places: placesRead.value!,
          tags: tagsRead.value!,
          media: mediaRead.value!,
          notes: notesRead.value!,
          photos: photosRead.value!,
          projectFilePath: project.path,
          scriptTexts: scriptTexts,
          pageSetup: pageSetupRead.value!,
          selectedDayId: ocptOnSetDefaultDay(schedule.days, DateTime.now())?.id,
          textSize: textSize,
          role: role,
        ),
      );
      return true;
    });
  }

  /// Read the floor plans of each of [episodes], in the same order, or null when one could not be
  /// read.
  Future<List<OcptFloorPlanSnapshot>?> _loadFloorPlans(
    OcptOpenProjectModel project,
    List<OcptEpisode> episodes,
  ) async {
    final floorPlans = <OcptFloorPlanSnapshot>[];
    for (final episode in episodes) {
      final read = await _shotListService.floorPlanService.loadFloorPlans(
        database: project.database,
        screenplayId: episode.id,
        projectFilePath: project.path,
      );
      if (read.isError) {
        return null;
      }

      floorPlans.add(read.value!);
    }

    return floorPlans;
  }

  /// Read the Fountain text of each of [episodes], by the episode's id, or null when one could not
  /// be read.
  Future<Map<String, String>?> _loadScriptTexts(
    OcptOpenProjectModel project,
    List<OcptEpisode> episodes,
  ) async {
    final texts = <String, String>{};
    for (final episode in episodes) {
      final read = await _projectsManager.screenplayService.loadScreenplayText(
        database: project.database,
        screenplayId: episode.id,
      );
      if (read.isError) {
        return null;
      }

      texts[episode.id] = read.value!;
    }

    return texts;
  }

  /// Group [takes], which come ordered by shot then by number, by the id of their shot. A
  /// sound-only take improvised on set is left out: it is never a take of the shot it names.
  Map<String, List<OcptTake>> _groupByShot(List<OcptTake> takes) {
    final byShot = <String, List<OcptTake>>{};
    for (final take in takes) {
      final shotId = take.shotId;
      if (shotId != null && !take.isImprovisedSoundOnly) {
        byShot.putIfAbsent(shotId, () => []).add(take);
      }
    }

    return byShot;
  }

  /// Get the sound-only takes improvised on set among [takes], in the order they were made.
  List<OcptTake> _improvised(List<OcptTake> takes) =>
      [
        for (final take in takes)
          if (take.isImprovisedSoundOnly) take,
      ]..sort((a, b) {
        final byDay = a.recordedAt.compareTo(b.recordedAt);

        return byDay != 0 ? byDay : a.takeNumber.compareTo(b.takeNumber);
      });

  /// Read every live episode's own whole shot list through the read every mode of the project
  /// shares.
  @useResult
  Future<OcptDatabaseResult<OcptShotListsRead>> _loadShotLists(OcptOpenProjectModel project) =>
      ocptReadShotLists(
        project: project,
        screenplayService: _projectsManager.screenplayService,
        shotListService: _shotListService,
        storyboardService: _storyboardService,
      );

  /// Leave the workspace: close the current project and go back to the home page.
  Future<void> _onBackRequested(
    OcptOnSetBackRequestedEvent event,
    Emitter<OcptOnSetState> emitter,
  ) async {
    final closed = await _projectsManager.closeCurrentProject();
    if (closed.isError) {
      return;
    }

    _routerManager.pop();
  }

  /// Open the sheet the event names, or close it when it is already open.
  Future<void> _onPanelToggled(
    OcptOnSetPanelToggledEvent event,
    Emitter<OcptOnSetState> emitter,
  ) async {
    emitter(state.copyWithPanelToggled(panel: event.panel));
  }

  /// Close the open sheet.
  Future<void> _onPanelClosed(
    OcptOnSetPanelClosedEvent event,
    Emitter<OcptOnSetState> emitter,
  ) async {
    emitter(state.copyWithPanelClosed());
  }

  /// Follow the day the event names; ignored when the mode holds no such day.
  Future<void> _onDaySelected(
    OcptOnSetDaySelectedEvent event,
    Emitter<OcptOnSetState> emitter,
  ) async {
    if (state.schedule?.daysById.containsKey(event.dayId) != true) {
      return;
    }

    emitter(state.copyWithDaySelected(dayId: event.dayId));
  }

  /// Keep the number the next take was asked to start at, which the pending take carries.
  Future<void> _onAskedTakeNumberChanged(
    OcptOnSetAskedTakeNumberChangedEvent event,
    Emitter<OcptOnSetState> emitter,
  ) async {
    if (event.takeNumber == state.askedTakeNumber) {
      return;
    }

    emitter(state.copyWithAskedTakeNumber(event.takeNumber));
  }

  /// Look at the shot the event names, or go back to the current one when it is the current one.
  Future<void> _onShotConsulted(
    OcptOnSetShotConsultedEvent event,
    Emitter<OcptOnSetState> emitter,
  ) async {
    if (state.liveShot?.id == event.shotId) {
      emitter(state.copyWithLiveRestored());
      return;
    }

    emitter(state.copyWithShotConsulted(shotId: event.shotId));
  }

  /// Stop looking at another shot and show the current one.
  Future<void> _onLiveRestored(
    OcptOnSetLiveRestoredEvent event,
    Emitter<OcptOnSetState> emitter,
  ) async {
    emitter(state.copyWithLiveRestored());
  }

  /// Store the text size on this device and apply it.
  Future<void> _onTextSizeSelected(
    OcptOnSetTextSizeSelectedEvent event,
    Emitter<OcptOnSetState> emitter,
  ) async {
    await _propertiesManager.onSetTextSize.store(event.textSize);
    emitter(state.copyWithTextSize(textSize: event.textSize));
  }

  /// Store the role on this device and apply it. Nothing else changes: a role is a view.
  Future<void> _onRoleSelected(
    OcptOnSetRoleSelectedEvent event,
    Emitter<OcptOnSetState> emitter,
  ) async {
    await _propertiesManager.onSetRole.store(event.role);
    emitter(state.copyWithRole(role: event.role));
  }

  /// Choose the segment of the preparation body, which is kept by the state alone.
  Future<void> _onPrepSegmentSelected(
    OcptOnSetPrepSegmentSelectedEvent event,
    Emitter<OcptOnSetState> emitter,
  ) async {
    emitter(state.copyWithPrepSegment(segment: event.segment));
  }

  /// Open the takes sheet on its sound-only segment.
  Future<void> _onSoundOnlyListOpened(
    OcptOnSetSoundOnlyListOpenedEvent event,
    Emitter<OcptOnSetState> emitter,
  ) async {
    emitter(state.copyWithTakesOnSounds());
  }

  /// Open the storyboard of the shot shown, full screen, on the panel the event names.
  Future<void> _onStoryboardViewed(
    OcptOnSetStoryboardViewedEvent event,
    Emitter<OcptOnSetState> emitter,
  ) async {
    emitter(state.copyWithStoryboardViewed(index: event.index));
  }
}
