// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_dart_value_keeper/act_dart_value_keeper.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_intl/act_intl.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:meta/meta.dart';
import 'package:open_cine_prod_tools/constants/ocpt_project_file.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/managers/projects/mixin_ocpt_project_name.dart';
import 'package:open_cine_prod_tools/managers/projects/mixin_ocpt_project_settings.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_project_episode_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_project_move_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_project_open_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_project_preview_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_project_working_copy_ops.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_services.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_assets_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_breakdown_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_budget_allowances_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_budget_financing_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_budget_journal_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_budget_quote_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_budget_sharing_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_elements_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_floor_plan_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_locations_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_media_cards_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_media_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_notes_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_photos_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_sound_only_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_tags_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_people_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_dictionary_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_file_compatibility_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_name_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_package_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_versions_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_candidates_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_role_index_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_scene_index_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_schedule_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_screenplay_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_coverage_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_shot_list_service.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_storyboard_service.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_file_compatibility.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_export_report.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_import_report.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_report.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_version.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_working_copy_state.dart';
import 'package:open_cine_prod_tools/models/ocpt_take_timers.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_free_file_path.dart';
import 'package:open_cine_prod_tools/types/ocpt_database_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_move_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_package_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_preview_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_restore_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_status.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Return the language code of the locale the app's own UI is running in (`fr`, `en`…). The
/// type of [OcptProjectsManager]'s injectable seam over [LocalesManager] — see that class's
/// constructor for why a test wants to be able to replace it.
typedef OcptAppLanguageCodeGetter = String Function();

/// Build the [OcptProjectsManager] instance registered by the global manager.
class OcptProjectsManagerBuilder extends AbsLifeCycleFactory<OcptProjectsManager> {
  /// Class constructor
  const OcptProjectsManagerBuilder() : super(OcptProjectsManager.new);

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  @override
  Iterable<Type> dependsOn() => [LoggerManager, OcptPropertiesManager, LocalesManager];
}

/// Own the project the user currently has open, and every operation that creates, opens or
/// closes one.
///
/// Every Open Cine Prod Tools project is a single `.ocpt` SQLite file (an [OcptProjectDatabase]);
/// only one such file can be open at a time, exposed through [currentProject] and
/// [currentProjectStream]. Everything specific to reading/writing a screenplay's text, its scene
/// index, its shot list, its named versions, its resources catalogue (the address book, the cast,
/// locations and elements), the breakdown pass tagging that catalogue against the screenplay, the
/// shooting schedule, the takes shot on set or the project's own spell-check lexicon is delegated
/// to the services this manager owns and wires together (the public `…Service` fields below): it
/// is itself only responsible for the lifecycle of the project file (create/open/move/close), for
/// keeping the recent-projects list in sync, and for handing those services what only it holds
/// (the open database, the app version, the device id and the page margins).
///
/// **No project file reaches drift before [probeProjectFile] has read it.** A file written by
/// another build never opens as it comes: an older one is migrated in place only once the user has
/// answered for it and a copy has been kept ([openProject]'s `allowMigration`), and a newer one is
/// refused outright — see [OcptProjectFileCompatibilityService] for what drift does with a file
/// from the future, which is worse than failing.
///
/// It also owns the read-only **preview** of a version ([previewVersion] / [exitPreview]), which is
/// a state of the open project rather than of the database and so belongs here rather than in
/// [projectVersionsService]: previewing swaps the database the modes read through for an in-memory
/// one hydrated from the version's payload, and re-emits the project on [currentProjectStream].
class OcptProjectsManager extends AbsWithLifeCycle
    with MixinOcptProjectSettings, MixinOcptProjectName {
  /// The extension used by project files, without the leading dot.
  ///
  /// The one definition lives in [ocptProjectFileExtension], which the package service reads too: a
  /// service may not import this manager, and a restated extension could drift from it.
  static const projectFileExtension = ocptProjectFileExtension;

  /// The logger category linked to this manager.
  static const _loggerCategory = "projects";

  /// The name of the folder created inside the platform's documents directory to hold projects
  /// created/saved without the user picking a different location.
  static const _defaultProjectsDirectoryName = "OpenCineProdTools";

  /// The suffixes of a project's own file and of those SQLite keeps beside it while it is open or
  /// after a crash: the write-ahead log, its shared memory and the rollback journal.
  static const _sqliteFileSuffixes = ["", "-wal", "-shm", "-journal"];

  /// The app version stamped into newly created and migrated projects' `project_info` (see
  /// [createProject] and `_gateOnFileFormat`).
  ///
  /// Read from a `--dart-define=APP_VERSION=...` the CI passes at build time
  /// (`.github/workflows/build.yml`'s `get-version` job, itself derived from `git describe` on the
  /// git tag), so a build off a stable tag carries a bare semver and every other build carries a
  /// pre-release suffix, per `docs/adr/0029-schema-versions-frozen-at-stable-releases.md`. The
  /// default is the local/dev fallback used whenever no such define is passed — `flutter test`
  /// included — and must be kept in sync with the `version` entry of `pubspec.yaml`. It stays a
  /// compile-time const (rather than read from the platform, e.g. via a package-info plugin) so
  /// this manager stays fully testable with `flutter test`, without a platform channel.
  // This is precisely the one legitimate use the lint's own rationale carves out: a build-time
  // value the CI passes deliberately (`--dart-define=APP_VERSION=...`), with a documented,
  // version-controlled default for every build that doesn't pass one.
  // ignore: do_not_use_environment
  static const _appVersion = String.fromEnvironment("APP_VERSION", defaultValue: "0.6.1");

  /// The service used to load/save a screenplay's text and manage its snapshots.
  final OcptScreenplayService screenplayService;

  /// The service used to reconcile a screenplay's scene index.
  final OcptSceneIndexService sceneIndexService;

  /// The service used for CRUD over a screenplay's shot list.
  final OcptShotListService shotListService;

  /// The service used to add/remove/check a shot's scenario coverage ranges.
  final OcptShotCoverageService shotCoverageService;

  /// The service used to create, list and delete the project's named versions.
  final OcptProjectVersionsService projectVersionsService;

  /// The service used for CRUD over the address book.
  final OcptPeopleService peopleService;

  /// The service used to reconcile the cast against the screenplay's speaking characters.
  final OcptRoleIndexService roleIndexService;

  /// The service used for CRUD over a screenplay's storyboard: its panels and annotations.
  final OcptStoryboardService storyboardService;

  /// The service used for CRUD over a screenplay's floor plans: each set's symbols and arrows.
  final OcptFloorPlanService floorPlanService;

  /// The service used for CRUD over the people seen for a part, and the rule that casts one.
  final OcptRoleCandidatesService roleCandidatesService;

  /// The service used for CRUD over locations and their sets.
  final OcptLocationsService locationsService;

  /// The service used for CRUD over the physical elements catalogue.
  final OcptElementsService elementsService;

  /// The service used for CRUD over the budget mode's quote: its accounts and their lines.
  final OcptBudgetQuoteService budgetQuoteService;

  /// The service used for CRUD over the budget mode's cash journal: its entries and commitments.
  final OcptBudgetJournalService budgetJournalService;

  /// The service used for CRUD over the budget mode's financing plan: its resources and rates.
  final OcptBudgetFinancingService budgetFinancingService;

  /// The service used for CRUD over the budget mode's defrayals, which a production types itself.
  final OcptBudgetAllowancesService budgetAllowancesService;

  /// The service used for CRUD over the budget mode's revenue sharing: its takings and shares.
  final OcptBudgetSharingService budgetSharingService;

  /// The service used to tag a screenplay passage and to track a scene's own breakdown status.
  final OcptBreakdownService breakdownService;

  /// The service used for CRUD over the shooting schedule: its days, convocations and timetables.
  final OcptScheduleService scheduleService;

  /// The service used to read and write the shot being shot each day, and its takes.
  final OcptOnSetService onSetService;

  /// The service used to read and write the cameras, their reels and the line of each take.
  final OcptOnSetMediaService onSetMediaService;

  /// The service used to write the physical cards, the card a device holds and a reel's offload.
  final OcptOnSetMediaCardsService onSetMediaCardsService;

  /// The service used to read and write the sound-only takes improvised on set.
  final OcptOnSetSoundOnlyService onSetSoundOnlyService;

  /// The service used to read and write the notes of the takes.
  final OcptOnSetTagsService onSetTagsService;

  /// The service used to read and write the continuity notes.
  final OcptOnSetNotesService onSetNotesService;

  /// The service used to read and write the continuity photos taken or imported on set.
  final OcptOnSetPhotosService onSetPhotosService;

  /// The takes being timed and when each started, kept while the on-set mode is left.
  final OcptTakeTimers takeTimers;

  /// The service used to mint and tombstone the `assets` rows referencing a file.
  final OcptAssetsService assetsService;

  /// The service used to learn, unlearn and read back the words taught to the spell checker.
  final OcptProjectDictionaryService projectDictionaryService;

  /// The service used to read the name the project goes by and to give it a new one.
  @override
  final OcptProjectNameService projectNameService;

  /// The service used to write the project out as a portable package, and to read one back.
  final OcptProjectPackageService projectPackageService;

  /// The service reading a project file's format before it opens, and keeping a migration's copy.
  final OcptProjectFileCompatibilityService projectFileCompatibilityService;

  /// The logger this manager writes to, and the parent of every service's own.
  final LogsHelper _logger;

  /// The properties manager used to persist the recently opened projects list.
  final OcptPropertiesManager _propertiesManager;

  /// The seam `_defaultScreenplayLanguageForAppLocale` reads the app's UI language through.
  final OcptAppLanguageCodeGetter _appLanguageCode;

  /// The manager [newProjectsDirectory] branches on to tell a desktop platform from a mobile one.
  final PlatformManager _platformManager;

  /// Whether a create/open/close operation is currently in progress.
  bool _isBusy;

  /// The callbacks the modes register to answer whether they hold changes not yet written.
  ///
  /// See [registerUnsavedChangesReporter] for why this manager has to ask at all.
  final List<bool Function()> _unsavedChangesReporters;

  /// The project currently open, if any, with a stream to react to it changing.
  ///
  /// This uses [ValueKeeperWithStream] (rather than `ValueKeeperWithStreamAndNullInit`, whose
  /// setter only accepts a non-null value once past its initial state) because a project needs to
  /// be freely settable back to null whenever it's closed.
  late final ValueKeeperWithStream<OcptOpenProjectModel?> _currentProject;

  /// Get the running build's own app version — see [_appVersion] for where it comes from.
  ///
  /// Exposed rather than duplicated: the pairing call of `OcptSyncManager.pairProjectToRelay`
  /// stamps its snapshot with this same string, which [createProject] and `_gateOnFileFormat`
  /// stamp into a project file too (`docs/architecture/sync.md`).
  String get appVersion => _appVersion;

  /// Get the project currently open, or null if none is.
  @override
  OcptOpenProjectModel? get currentProject => _currentProject.value;

  /// Get the logger the failures of the project settings are written to: this manager's own.
  @override
  LogsHelper get settingsLogger => _logger;

  /// Get the preferences holding the recent-projects entries: this manager's own.
  @override
  OcptPropertiesManager get recentProjectsStore => _propertiesManager;

  /// Emit the project currently open (or null) every time it changes.
  Stream<OcptOpenProjectModel?> get currentProjectStream => _currentProject.valueStream;

  /// Tell whether any mode currently reports changes that haven't reached the database yet.
  bool get hasUnsavedChanges => _unsavedChangesReporters.any((reporter) => reporter());

  /// Class constructor
  ///
  /// [appLanguageCode] is the injectable seam over the app's own UI language, defaulting to
  /// [LocalesManager]'s `currentLocale` and read only when a project is created
  /// (`_defaultScreenplayLanguageForAppLocale`), never when this manager is built.
  ///
  /// [platformManager] is not resolved through [globalGetIt]: [PlatformManager]'s constructor is a
  /// synchronous, side-effect-free read of the real platform, so building one here is as correct as
  /// the registered singleton and spares this manager's tests from registering it, as
  /// `OcptExportManager`'s constructor does.
  OcptProjectsManager({
    OcptPropertiesManager? propertiesManager,
    OcptAppLanguageCodeGetter? appLanguageCode,
    PlatformManager? platformManager,
  }) : this._(
         logger: buildOcptLogsHelper(_loggerCategory),
         propertiesManager: propertiesManager,
         appLanguageCode: appLanguageCode,
         platformManager: platformManager,
       );

  /// Class constructor, taking the one logger the services built here are given sub-loggers of.
  ///
  /// A constructor initializer list cannot see `this`, so the logger is built once by the public
  /// constructor and handed down as a parameter.
  OcptProjectsManager._({
    required LogsHelper logger,
    required OcptPropertiesManager? propertiesManager,
    required OcptAppLanguageCodeGetter? appLanguageCode,
    required PlatformManager? platformManager,
  }) : this._withServices(
         logger: logger,
         services: OcptProjectsServices(logger: logger, propertiesManager: propertiesManager),
         propertiesManager: propertiesManager,
         appLanguageCode: appLanguageCode,
         platformManager: platformManager,
       );

  /// Class constructor, taking the services already built for this manager.
  OcptProjectsManager._withServices({
    required this._logger,
    required OcptProjectsServices services,
    required OcptPropertiesManager? propertiesManager,
    required OcptAppLanguageCodeGetter? appLanguageCode,
    required PlatformManager? platformManager,
  }) : _isBusy = false,
       _unsavedChangesReporters = <bool Function()>[],
       _propertiesManager = propertiesManager ?? globalGetIt().get<OcptPropertiesManager>(),
       // Resolved at call time, so nothing needs the locales manager until a project is created.
       _appLanguageCode =
           appLanguageCode ??
           (() => globalGetIt().get<LocalesManager>().currentLocale.languageCode),
       _platformManager = platformManager ?? PlatformManager(),
       sceneIndexService = services.sceneIndexService,
       shotListService = services.shotListService,
       shotCoverageService = services.shotCoverageService,
       projectVersionsService = services.projectVersionsService,
       screenplayService = services.screenplayService,
       peopleService = services.peopleService,
       roleIndexService = services.roleIndexService,
       roleCandidatesService = services.roleCandidatesService,
       locationsService = services.locationsService,
       elementsService = services.elementsService,
       budgetQuoteService = services.budgetQuoteService,
       budgetJournalService = services.budgetJournalService,
       budgetFinancingService = services.budgetFinancingService,
       budgetAllowancesService = services.budgetAllowancesService,
       budgetSharingService = services.budgetSharingService,
       assetsService = services.assetsService,
       storyboardService = services.storyboardService,
       floorPlanService = services.floorPlanService,
       projectDictionaryService = services.projectDictionaryService,
       projectNameService = services.projectNameService,
       projectPackageService = services.projectPackageService,
       projectFileCompatibilityService = services.projectFileCompatibilityService,
       breakdownService = services.breakdownService,
       onSetService = services.onSetService,
       onSetMediaService = services.onSetMediaService,
       onSetMediaCardsService = services.onSetMediaCardsService,
       onSetSoundOnlyService = services.onSetSoundOnlyService,
       onSetTagsService = services.onSetTagsService,
       onSetNotesService = services.onSetNotesService,
       onSetPhotosService = services.onSetPhotosService,
       takeTimers = OcptTakeTimers(),
       scheduleService = services.scheduleService;

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    _currentProject = ValueKeeperWithStream<OcptOpenProjectModel?>(value: null);
    await sceneIndexService.initLifeCycle();
    await shotListService.initLifeCycle();
    await shotCoverageService.initLifeCycle();
    await projectVersionsService.initLifeCycle();
    await screenplayService.initLifeCycle();
    await peopleService.initLifeCycle();
    await roleIndexService.initLifeCycle();
    await roleCandidatesService.initLifeCycle();
    await locationsService.initLifeCycle();
    await elementsService.initLifeCycle();
    await budgetQuoteService.initLifeCycle();
    await budgetJournalService.initLifeCycle();
    await budgetFinancingService.initLifeCycle();
    await budgetAllowancesService.initLifeCycle();
    await budgetSharingService.initLifeCycle();
    await assetsService.initLifeCycle();
    await storyboardService.initLifeCycle();
    await floorPlanService.initLifeCycle();
    await projectDictionaryService.initLifeCycle();
    await projectNameService.initLifeCycle();
    await projectPackageService.initLifeCycle();
    await projectFileCompatibilityService.initLifeCycle();
    await breakdownService.initLifeCycle();
    await scheduleService.initLifeCycle();
    await onSetService.initLifeCycle();
    await onSetMediaService.initLifeCycle();
    await onSetMediaCardsService.initLifeCycle();
    await onSetSoundOnlyService.initLifeCycle();
    await onSetTagsService.initLifeCycle();
    await onSetNotesService.initLifeCycle();
    await onSetPhotosService.initLifeCycle();

    _logger.i("The projects manager started");
  }

  /// Get the app's own projects folder, Documents/OpenCineProdTools, creating it if it doesn't
  /// already exist: what [suggestedProjectsDirectory] proposes until a dialog has landed a project
  /// elsewhere, and where [newProjectsDirectory] puts one on desktop.
  Future<Directory> getDefaultProjectsDirectory() async {
    final documentsDirectory = await getApplicationDocumentsDirectory();
    final projectsDirectory = Directory(
      p.join(documentsDirectory.path, _defaultProjectsDirectoryName),
    );

    if (!projectsDirectory.existsSync()) {
      await projectsDirectory.create(recursive: true);
    }

    return projectsDirectory;
  }

  /// Tell where a new project's `.ocpt` lands when no dialog lets the user choose: callers of
  /// [createProject] make it a file path through [freeNewProjectFilePath], never an existing one.
  ///
  /// That is Android/iOS, where `file_selector` has no save-file or folder dialog: the app's own
  /// documents directory. Desktop always shows a dialog instead; it gets
  /// [getDefaultProjectsDirectory] here only so this never answers with nothing.
  Future<Directory> newProjectsDirectory() => _platformManager.isMobile
      ? getApplicationDocumentsDirectory()
      : getDefaultProjectsDirectory();

  /// Get the first free `.ocpt` path for a project named [name] inside [newProjectsDirectory] — see
  /// [ocptFreeFilePath] for the numbering a name already taken there is given.
  Future<String> freeNewProjectFilePath(String name) async => ocptFreeFilePath(
    directoryPath: (await newProjectsDirectory()).path,
    baseName: name,
    extension: projectFileExtension,
    exists: (path) => File(path).existsSync(),
  );

  /// Copy the project file at [filePath] into [newProjectsDirectory], under its own name or the
  /// first free one after it, and get the path of the copy.
  ///
  /// On a phone or a tablet a picked file is only a copy in the app's cache, which the system may
  /// empty at any time: a project opened from there would be lost with it. Raises what `dart:io`
  /// raises, like this manager's other directory methods.
  Future<String> copyIntoNewProjectsDirectory(String filePath) async {
    final copyPath = await freeNewProjectFilePath(p.basenameWithoutExtension(filePath));
    await File(filePath).copy(copyPath);

    return copyPath;
  }

  /// Delete the copy of the project at [projectFilePath] from this device, and its place in the
  /// recent projects.
  ///
  /// On a phone or a tablet the folder its `.ocpt` sits in goes with it when a join or an import
  /// created it for the project alone; a project created on the device lies in
  /// [newProjectsDirectory] itself, beside the others, which must stay. On a desktop
  /// the person chose that folder and may keep their own files in it, so only the project file and
  /// the files SQLite keeps beside it are deleted, and the folder only when nothing is left in it.
  ///
  /// A file or folder already gone is a normal state, not an error. The project is closed first
  /// when it is the open one. Raises what `dart:io` raises, like this manager's other directory
  /// methods.
  Future<void> deleteProjectCopy(String projectFilePath) async {
    if (currentProject?.path == projectFilePath) {
      final closed = await closeCurrentProject();
      if (!closed.status.isSuccess) {
        throw StateError("The project to delete cannot be closed first");
      }
    }

    final directory = Directory(p.dirname(projectFilePath));
    if (_platformManager.isMobile &&
        !p.equals(directory.path, (await newProjectsDirectory()).path)) {
      if (directory.existsSync()) {
        await directory.delete(recursive: true);
      }
    } else {
      for (final suffix in _sqliteFileSuffixes) {
        final file = File("$projectFilePath$suffix");
        if (file.existsSync()) {
          await file.delete();
        }
      }
      if (directory.existsSync() && directory.listSync().isEmpty) {
        await directory.delete();
      }
    }

    await _propertiesManager.removeRecentProject(projectFilePath);
  }

  /// Get the folder a native save-file or folder-picker dialog opens in when creating, importing,
  /// joining or moving a project on desktop: [OcptPropertiesManager.lastProjectsDirectory]'s own
  /// folder, when it is still there, or [getDefaultProjectsDirectory] the very first time, or again
  /// once a remembered folder has since been deleted from under the app.
  Future<String> suggestedProjectsDirectory() async {
    final remembered = await _propertiesManager.lastProjectsDirectory.loadOrNull();
    if (remembered != null && Directory(remembered).existsSync()) {
      return remembered;
    }

    return (await getDefaultProjectsDirectory()).path;
  }

  /// Remember [directoryPath] as the folder [suggestedProjectsDirectory] proposes next time —
  /// called after every create, import, join and move that actually lands a project there.
  Future<void> rememberProjectsDirectory(String directoryPath) =>
      _propertiesManager.lastProjectsDirectory.store(directoryPath);

  /// Create a new project named [name] at [filePath], seed it with a single empty screenplay —
  /// episode 1 (`number: 1`), given a real first `sortKey` rather than left at the column
  /// defaults, so a project made today looks exactly like one that came through the schema version
  /// 18 migration (`docs/adr/0019-one-project-several-episodes.md`) — registers it in the recent
  /// projects list, and makes it the [currentProject].
  Future<ResultWithStatus<OcptProjectStatus, OcptOpenProjectModel>> createProject({
    required String name,
    required String filePath,
  }) async {
    if (_isBusy) {
      return const ResultWithStatus(status: OcptProjectStatus.alreadyOpen);
    }
    _isBusy = true;

    try {
      return await OcptProjectOpenOps.createProject(
        name: name,
        filePath: filePath,
        currentProject: currentProject,
        appVersion: _appVersion,
        appLanguageCode: _appLanguageCode,
        logger: _logger,
        propertiesManager: _propertiesManager,
        onCreated: (project) => _currentProject.value = project,
        closeCurrentProject: closeCurrentProject,
        rememberProjectsDirectory: rememberProjectsDirectory,
      );
    } finally {
      _isBusy = false;
    }
  }

  /// Read which format the project file at [filePath] is in, and what that means for this build,
  /// without opening it as a project.
  ///
  /// What every door into a project file asks before it goes through: the home page's `Open…`, a
  /// recent project card, and the import of a package built by another build. It writes nothing and
  /// migrates nothing, which is the whole point — the answer is what the user is shown *before*
  /// their file is touched, and [OcptProjectFileCompatibility.suggestedBackupPath] is the very path
  /// [openProject] then writes the copy to.
  OcptProjectFileCompatibility probeProjectFile({required String filePath}) =>
      projectFileCompatibilityService.probe(
        filePath: filePath,
        appSchemaVersion: OcptProjectDatabase.currentSchemaVersion,
        appVersion: _appVersion,
      );

  /// Open the project stored at [filePath], register it in the recent projects list, and makes
  /// it the [currentProject].
  Future<ResultWithStatus<OcptProjectStatus, OcptOpenProjectModel>> openProject({
    required String filePath,
    bool allowMigration = false,
  }) async {
    if (_isBusy) {
      return const ResultWithStatus(status: OcptProjectStatus.alreadyOpen);
    }
    _isBusy = true;

    try {
      return await OcptProjectOpenOps.openProject(
        filePath: filePath,
        allowMigration: allowMigration,
        currentProject: currentProject,
        appVersion: _appVersion,
        logger: _logger,
        propertiesManager: _propertiesManager,
        projectFileCompatibilityService: projectFileCompatibilityService,
        screenplayService: screenplayService,
        projectNameService: projectNameService,
        probeProjectFile: probeProjectFile,
        onOpened: (project) => _currentProject.value = project,
        closeCurrentProject: closeCurrentProject,
      );
    } finally {
      _isBusy = false;
    }
  }

  /// List the [currentProject]'s versions, newest first, or an empty list if no project is open.
  ///
  /// {@template open_cine_prod_tools.OcptProjectsManager.versionOperations}
  /// The version operations live here rather than being called on [projectVersionsService]
  /// directly, because the service is handed facts only this manager holds: the open project's
  /// database, the app version, this replica's device id and the app-wide page margins.
  ///
  /// They are also the only operations of the app that go through
  /// [OcptOpenProjectModel.fileDatabase] rather than [OcptOpenProjectModel.database]: the version
  /// list belongs to the project file, and stays readable and editable while a preview is on
  /// screen — deleting a version you happen not to be previewing is perfectly legitimate then.
  ///
  /// A failure of the project file is answered as the service answered it, with the type of what
  /// failed as its `extraInfo`.
  /// {@endtemplate}
  @useResult
  Future<OcptDatabaseResult<List<OcptProjectVersion>>> listProjectVersions() async {
    final project = currentProject;
    if (project == null) {
      return const OcptDatabaseResult(status: OcptDatabaseStatus.ok, value: []);
    }

    return projectVersionsService.listVersions(database: project.fileDatabase);
  }

  /// Capture the [currentProject] as a new version named [name], with the user's [note], and return
  /// it. Answers `ok` with no value if no project is open.
  ///
  /// The device id and the page margins it is stamped with come from the app's preferences: one
  /// that cannot be read is answered as a failure too, with the type of what failed.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectsManager.versionOperations}
  @useResult
  Future<OcptDatabaseResult<OcptProjectVersion>> createProjectVersion({
    required String name,
    required String note,
  }) async {
    final project = currentProject;
    if (project == null) {
      return const OcptDatabaseResult(status: OcptDatabaseStatus.ok);
    }

    String? deviceId;
    FountainPageMargins? pageMargins;
    OcptDatabaseResult<OcptProjectVersion>? failure;
    try {
      deviceId = await _propertiesManager.loadOrCreateDeviceId();
      pageMargins = await _loadPageMargins();
    } catch (error, stackTrace) {
      _logger.e(
        "A problem occurred when tried to create a project version: ${error.runtimeType}",
        null,
        stackTrace,
      );
      failure = OcptDatabaseResult(
        status: OcptDatabaseStatus.databaseError,
        extraInfo: error.runtimeType,
      );
    }

    if (failure != null) {
      return failure;
    }

    return projectVersionsService.createVersion(
      database: project.fileDatabase,
      name: name,
      note: note,
      appVersion: _appVersion,
      deviceId: deviceId!,
      pageMargins: pageMargins!,
    );
  }

  /// Rename the version [versionId] of the [currentProject] to [name], replacing its [note]. Does
  /// nothing if no project is open.
  ///
  /// Unlike every other version operation, this one is left available while a version is being
  /// previewed: `OcptProjectVersionsService.renameVersion` only ever writes the version's own row,
  /// never reads the project's data, so there is nothing here a preview could make stale.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectsManager.versionOperations}
  @useResult
  Future<OcptDatabaseOutcome> renameProjectVersion({
    required String versionId,
    required String name,
    required String note,
  }) async {
    final project = currentProject;
    if (project == null) {
      return const OcptDatabaseOutcome(status: OcptDatabaseStatus.ok);
    }

    return projectVersionsService.renameVersion(
      database: project.fileDatabase,
      id: versionId,
      name: name,
      note: note,
    );
  }

  /// Measure the [currentProject]'s working copy exactly as
  /// [OcptProjectVersionsService.captureWorkingCopyState] does, or `ok` with no value if none is
  /// open.
  ///
  /// Also no value while a version is being previewed, for the same reason [createProjectVersion]
  /// is refused by the bloc that calls it then: this reads [OcptOpenProjectModel.fileDatabase], the
  /// project file underneath whatever the user is actually looking at, so a working-copy card built
  /// from it during a preview would describe a state that isn't on screen.
  ///
  /// The page margins it measures against come from the app's preferences: ones that cannot be read
  /// are answered as a failure too, with the type of what failed.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectsManager.versionOperations}
  @useResult
  Future<OcptDatabaseResult<OcptProjectWorkingCopyState>> captureWorkingCopyState() =>
      OcptProjectWorkingCopyOps.capture(
        project: currentProject,
        projectVersionsService: projectVersionsService,
        loadPageMargins: _loadPageMargins,
        logger: _logger,
      );

  /// Delete the version [versionId] of the [currentProject]. Does nothing if no project is open,
  /// or if [versionId] is the version currently being previewed.
  ///
  /// Refusing to delete the previewed version is a matter of the open project's state rather than
  /// of the database, which is why it lives here rather than in [projectVersionsService]: the
  /// preview on screen reads from a database hydrated out of that very row, and pulling it from
  /// under the user would leave them reading something the project no longer has.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectsManager.versionOperations}
  @useResult
  Future<OcptDatabaseOutcome> deleteProjectVersion(String versionId) async {
    final project = currentProject;
    if (project == null) {
      return const OcptDatabaseOutcome(status: OcptDatabaseStatus.ok);
    }

    if (project.previewedVersion?.id == versionId) {
      _logger.w(
        "The project version $versionId can't be deleted while it's the one being previewed: "
        "leave the preview first",
      );
      return const OcptDatabaseOutcome(status: OcptDatabaseStatus.ok);
    }

    return projectVersionsService.deleteVersion(database: project.fileDatabase, id: versionId);
  }

  /// Put the [currentProject] back into the state the version [versionId] captured, keeping the
  /// state it leaves behind as a version of its own named [safetyVersionName] — unless that state
  /// already matches the version the working copy currently descends from, in which case
  /// [OcptProjectVersionsService.restoreVersion] skips it rather than mint a duplicate of a card
  /// already in the list.
  ///
  /// A preview is left first, whichever version it was showing: the working copy is about to become
  /// something else, and a preview outliving that would go on describing a project that no longer
  /// exists. The project model is re-emitted once the restore has committed, so every mode reloads
  /// what it shows from the restored database.
  ///
  /// The page setup travels with the version (see
  /// [OcptProjectVersionsService.restoreVersion]): the format is written by the restore's own
  /// transaction, and the **margins are written here, after it has committed**, because they are an
  /// app-wide preference rather than project data and cannot be rolled back with the transaction
  /// that would have written them.
  ///
  /// {@macro open_cine_prod_tools.OcptProjectsManager.versionOperations}
  @useResult
  Future<OcptProjectRestoreStatus> restoreProjectVersion({
    required String versionId,
    required String safetyVersionName,
  }) async {
    if (currentProject == null) {
      return OcptProjectRestoreStatus.noProjectOpen;
    }

    final left = await exitPreview();
    if (left.isError) {
      return OcptProjectRestoreStatus.databaseError;
    }

    final project = currentProject!;
    final result = await projectVersionsService.restoreVersion(
      database: project.fileDatabase,
      id: versionId,
      safetyVersionName: safetyVersionName,
      appVersion: _appVersion,
      deviceId: await _propertiesManager.loadOrCreateDeviceId(),
      pageMargins: await _loadPageMargins(),
    );

    final restoredPageSetup = result.value;
    if (restoredPageSetup == null) {
      return result.status;
    }

    await _propertiesManager.pageMargins.store(restoredPageSetup.margins);

    publishKeepingOpenName(project.workingCopy);

    // A restored version may hold a different number of episodes than the working copy did.
    final recorded = await recordCurrentProjectEpisodeCount();
    if (recorded.isError) {
      // The restore itself went through: the count is only the home card's, and the caller must
      // reload what the restored project holds.
      _logger.w("The episodes could not be counted after a restore: ${recorded.extraInfo}");
    }

    return result.status;
  }

  /// Register [reporter], which answers whether the caller holds changes that haven't reached the
  /// database yet, and return the callback that unregisters it.
  ///
  /// A mode's bloc registers itself when it mounts and calls the returned callback when it closes.
  /// This exists for [previewVersion] alone: entering a preview swaps the database every edit is
  /// written through, so a save still sitting in an autosave debounce would land in the previewed
  /// version's in-memory database and be lost with it. Rather than let the manager reach into a
  /// bloc's state, each mode answers for itself.
  void Function() registerUnsavedChangesReporter(bool Function() reporter) {
    _unsavedChangesReporters.add(reporter);
    return () => _unsavedChangesReporters.remove(reporter);
  }

  /// Enter the read-only preview of the version [versionId] of the [currentProject]: the version's
  /// payload is hydrated into an in-memory database, and *that* is what [currentProject] hands the
  /// modes from now on.
  @useResult
  Future<ResultWithStatus<OcptProjectPreviewStatus, OcptOpenProjectModel>> previewVersion(
    String versionId,
  ) => OcptProjectPreviewOps.previewVersion(
    project: currentProject,
    versionId: versionId,
    hasUnsavedChanges: hasUnsavedChanges,
    projectVersionsService: projectVersionsService,
    logger: _logger,
    onPreviewed: publishKeepingOpenName,
  );

  /// Leave the read-only preview, putting the working copy back on screen. Does nothing if no
  /// project is open or if none is being previewed.
  ///
  /// The order of its steps and the failure of closing the preview are in
  /// [OcptProjectPreviewOps.exitPreview].
  @useResult
  Future<OcptDatabaseOutcome> exitPreview() => OcptProjectPreviewOps.exitPreview(
    project: currentProject,
    logger: _logger,
    onLeft: publishKeepingOpenName,
  );

  /// Stat every file the project stored at [projectFilePath] references, without writing
  /// anything.
  ///
  /// The question a package export asks before it writes: a referenced file that is gone does not
  /// block the export, but it is never skipped silently. Returns null when that file cannot be read
  /// as a project at all.
  ///
  /// Takes a path rather than reading [currentProject] because both doors into this share it: a
  /// project open in the workspace passes its own path, a project card on the home page passes the
  /// path it lists, and neither needs the project to be open.
  OcptProjectPackagePreflight? scanProjectPackageAssets({required String projectFilePath}) =>
      projectPackageService.scanAssets(projectFilePath: projectFilePath);

  /// Write the project stored at [projectFilePath] out as a portable package at [packageFilePath],
  /// and report what travelled.
  ///
  /// [projectName] is the display name the package carries, resolved by the caller — from
  /// [currentProject] for an open project, from the recent entry for a card on the home page.
  ///
  /// **The project file is only ever read**, and it is never migrated on the way out: a package
  /// carries the database at whatever schema version it is in, and it is the importing build's own
  /// gate that states a migration. Nothing here needs a project to be open, and nothing here
  /// touches the one that is.
  Future<ResultWithStatus<OcptProjectPackageStatus, OcptProjectPackageExportReport>>
  exportProjectPackage({
    required String projectFilePath,
    required String projectName,
    required String packageFilePath,
  }) => projectPackageService.writePackage(
    projectFilePath: projectFilePath,
    packageFilePath: packageFilePath,
    projectName: projectName,
    appVersion: _appVersion,
    exportedAt: DateTime.now(),
  );

  /// Unpack the package at [packageFilePath] into a new folder inside [parentDirectoryPath], and
  /// report what landed. A [parentDirectoryPath] that is already an empty folder named after the
  /// project is filled directly instead, so the person who picked it is not given the same folder
  /// twice.
  ///
  /// **It does not open the project it just unpacked.** The `.ocpt` this writes may be at any
  /// schema version — a package carries the database exactly as it was exported, unmigrated (see
  /// [exportProjectPackage]) — so the caller goes through the same gate every other door into a
  /// project file does: [probeProjectFile] then [openProject], which is what states a migration
  /// for a package built by an older build rather than one silently happening as a side effect of
  /// importing it.
  ///
  /// A folder of the project's name already there refuses the import, or with [numberIfTaken] has
  /// it land in a numbered folder beside it.
  Future<ResultWithStatus<OcptProjectPackageStatus, OcptProjectPackageImportReport>>
  importProjectPackage({
    required String packageFilePath,
    required String parentDirectoryPath,
    bool numberIfTaken = false,
  }) => projectPackageService.readPackage(
    packageFilePath: packageFilePath,
    parentDirectoryPath: parentDirectoryPath,
    numberIfTaken: numberIfTaken,
  );

  /// Close the [currentProject], disposing its database handle. Does nothing if no project is
  /// open.
  ///
  /// A project whose episodes cannot be counted is left open, and the failure is answered with the
  /// type of what failed as its `extraInfo`.
  @useResult
  Future<OcptDatabaseOutcome> closeCurrentProject() => OcptProjectEpisodeOps.closeProject(
    project: currentProject,
    screenplayService: screenplayService,
    propertiesManager: _propertiesManager,
    logger: _logger,
    onClosed: () {
      takeTimers.clear();
      _currentProject.value = null;
    },
  );

  /// Update the recent-projects entry of the [currentProject] with its current episode count, doing
  /// nothing when no project is open.
  @useResult
  Future<OcptDatabaseOutcome> recordCurrentProjectEpisodeCount() =>
      OcptProjectEpisodeOps.recordOpenProjectEpisodeCount(
        project: currentProject,
        screenplayService: screenplayService,
        propertiesManager: _propertiesManager,
      );

  /// Move the [currentProject]'s file to [newFilePath] — the project settings page's own `Move…`
  /// action — and keep it the [currentProject] there.
  Future<ResultWithStatus<OcptProjectMoveStatus, OcptOpenProjectModel>> moveCurrentProject({
    required String newFilePath,
  }) => OcptProjectMoveOps.moveProject(
    project: currentProject,
    newFilePath: newFilePath,
    logger: _logger,
    propertiesManager: _propertiesManager,
    projectNameService: projectNameService,
    onSwapped: (movedProject) => _currentProject.value = movedProject,
    rememberProjectsDirectory: rememberProjectsDirectory,
  );

  /// Publish [project] on [currentProjectStream], under the name it now goes by.
  @override
  void publishRenamedProject(OcptOpenProjectModel project) => _currentProject.value = project;

  /// Get the app-wide page margins a version is measured and restored against, falling back to the
  /// standard ones while the user has never set any.
  Future<FountainPageMargins> _loadPageMargins() async =>
      await _propertiesManager.pageMargins.loadOr(const FountainPageMargins.standard());

  /// {@macro act_life_cycle.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    _logger.i("The projects manager is being disposed");
    final closed = await closeCurrentProject();
    if (closed.isError) {
      // The other services are released all the same, so a failed close leaves nothing running.
      _logger.e("The open project could not be closed at disposal: ${closed.extraInfo}");
    }

    await _currentProject.disposeLifeCycle();
    await onSetPhotosService.disposeLifeCycle();
    await onSetNotesService.disposeLifeCycle();
    await onSetTagsService.disposeLifeCycle();
    await onSetSoundOnlyService.disposeLifeCycle();
    await onSetMediaCardsService.disposeLifeCycle();
    await onSetMediaService.disposeLifeCycle();
    await onSetService.disposeLifeCycle();
    await scheduleService.disposeLifeCycle();
    await breakdownService.disposeLifeCycle();
    await projectFileCompatibilityService.disposeLifeCycle();
    await projectPackageService.disposeLifeCycle();
    await projectNameService.disposeLifeCycle();
    await projectDictionaryService.disposeLifeCycle();
    await floorPlanService.disposeLifeCycle();
    await storyboardService.disposeLifeCycle();
    await assetsService.disposeLifeCycle();
    await budgetSharingService.disposeLifeCycle();
    await budgetAllowancesService.disposeLifeCycle();
    await budgetFinancingService.disposeLifeCycle();
    await budgetJournalService.disposeLifeCycle();
    await budgetQuoteService.disposeLifeCycle();
    await elementsService.disposeLifeCycle();
    await locationsService.disposeLifeCycle();
    await roleCandidatesService.disposeLifeCycle();
    await roleIndexService.disposeLifeCycle();
    await peopleService.disposeLifeCycle();
    await screenplayService.disposeLifeCycle();
    await projectVersionsService.disposeLifeCycle();
    await shotCoverageService.disposeLifeCycle();
    await shotListService.disposeLifeCycle();
    await sceneIndexService.disposeLifeCycle();
    return super.disposeLifeCycle();
  }
}
