// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_cine_prod_tools/managers/export/ocpt_export_manager.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/managers/ocpt_properties_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/ocpt_projects_manager.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_project_name_service.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_relay_host_manager.dart';
import 'package:open_cine_prod_tools/managers/sync/ocpt_sync_manager.dart';
import 'package:open_cine_prod_tools/models/database/ocpt_project_database.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_project_info_table.dart';
import 'package:open_cine_prod_tools/models/ocpt_open_project_model.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_edit_bases.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_relay_host_state.dart';
import 'package:open_cine_prod_tools/types/ocpt_page_format.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_move_status.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/project_settings_event.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/project_settings_state.dart';
import 'package:open_cine_prod_tools/ui/pages/project_settings/project_settings_sync_ops.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

/// Open [folder] in the platform's own file manager, answering whether it did.
typedef OcptFolderLauncher = Future<bool> Function(Uri folder);

/// This is the bloc class for the project settings page.
///
/// It loads the current project's currency, page format, minimum rest, default VAT rate, meal and
/// buffet prices, screenplay language, episodes and learned dictionary words from
/// [OcptProjectsManager] on entry, and writes each field back to the project the moment it changes
/// — there is no
/// separate save step, exactly like the appearance and language sections of the app-wide settings
/// page. The page format is written through the very same
/// `OcptProjectsManager.saveCurrentProjectPageFormat` the screenplay editor's own page-setup
/// dialog uses, so the two can never disagree. The episode CRUD is reached through
/// `OcptProjectsManager.screenplayService` — there is no twelfth service
/// (`docs/adr/0019-one-project-several-episodes.md`) — passing [_database] exactly as
/// `OcptResourcesBloc._loadSnapshot` already does. The dictionary's own CRUD is reached through
/// `OcptProjectsManager.projectDictionaryService` the identical way, but only ever from
/// [_onDictionaryEdited]: unlike every other field here, the dictionary is *read* by
/// `OcptProjectSettingsDictionarySection` but *edited* in `OcptProjectDictionaryDialog`, which
/// only reports its diff back for this bloc to apply. The mileage rates' own CRUD is reached
/// through `OcptProjectsManager.budgetFinancingService`, the very service the budget mode's own
/// financing plan will read from later — this page is simply where a production types the rates
/// into it.
///
/// The `Project file` card is the one exception to "writes the moment it changes": `Show in
/// folder` only ever reads the current path, and `Move…` ([_onMoveRequested]) goes through a
/// native save-file dialog first, exactly like a project's own creation
/// (`OcptHomeBloc._onCreateProjectRequested`) — dialogs are a page/bloc concern throughout this
/// app, never a manager's. `Move…` is withheld on mobile (no such dialog there) and while an
/// in-app-hosted relay is online for this very project
/// ([_isHostingOnlineForCurrentProject]) — the second check has to live here rather than inside
/// `OcptProjectsManager.moveCurrentProject` itself: that manager is a dependency of both
/// `OcptSyncManager` and, through it, `OcptRelayHostManager`, and may never import either
/// (`AGENTS.md`, "Dependencies never reference their dependents"). This bloc also stops and
/// restarts the sync session around the move for the very same reason
/// (`OcptProjectsManager.moveCurrentProject`'s own doc comment).
class OcptProjectSettingsBloc extends BlocForMixin<OcptProjectSettingsState>
    with MixinAsyncInitBloc<OcptProjectSettingsState> {
  /// The logger category linked to this BLoC.
  static const _loggerCategory = "project_settings_bloc";

  /// The logger this BLoC writes to.
  final LogsHelper _logger;

  /// The manager used to read and write the current project's settings.
  final OcptProjectsManager _projectsManager;

  /// The subscription to the open project, which tells this page of a rename another device made
  /// while it is open; cancelled when the bloc closes.
  StreamSubscription<OcptOpenProjectModel?>? _projectSubscription;

  /// The manager used to show the `Move…` action's native save-file dialog, and to tell desktop
  /// from mobile ([OcptExportManager.isMobile]) — resolved lazily and tolerant of its absence, see
  /// [_exportManager]'s own doc comment.
  final OcptExportManager? _exportManagerOverride;

  /// The manager owning the sync session [_onMoveRequested] stops before the swap and
  /// [OcptProjectSettingsSyncOps.restartIfPaired] restarts afterwards, and that
  /// [_isHostingOnlineForCurrentProject] reads the currently open project's own relay-side id
  /// through — resolved lazily and tolerant of its absence, see [_syncManager]'s own doc comment.
  final OcptSyncManager? _syncManagerOverride;

  /// The manager [_isHostingOnlineForCurrentProject] reads to decide whether `Move…` is withheld —
  /// resolved lazily and tolerant of its absence, see [_hostManager]'s own doc comment.
  final OcptRelayHostManager? _hostManagerOverride;

  /// The manager [OcptProjectSettingsSyncOps.restartIfPaired] reads this replica's own device id
  /// through — resolved lazily and tolerant of its absence, see [_propertiesManager]'s own doc
  /// comment.
  final OcptPropertiesManager? _propertiesManagerOverride;

  /// What `Show in folder` opens the project's folder through: `url_launcher`'s [launchUrl] unless
  /// a test hands in its own, since no url_launcher implementation answers under `flutter test`.
  final OcptFolderLauncher _launchFolder;

  /// Get the current project's database. The route that reaches this page is guarded exactly like
  /// the
  /// workspace's own, so a project is always open by the time an episode mutation runs.
  OcptProjectDatabase get _database => _projectsManager.currentProject!.database;

  /// Get [_exportManagerOverride], or the one `globalGetIt()` holds when an app-wide manager
  /// environment actually registered one, or null otherwise — resolved lazily on every access
  /// rather than eagerly in the constructor, exactly as `OcptWorkspaceBloc._syncManager` is and for
  /// the same reason: this page's own widget tests build a bare `OcptProjectSettingsBloc()` with no
  /// reason to ever register an export manager, and [initAsyncBloc]/[_onMoveRequested] simply
  /// treat its absence as "desktop, nothing hosted" rather than crash.
  OcptExportManager? get _exportManager {
    final override = _exportManagerOverride;
    if (override != null) {
      return override;
    }
    if (AbsGlobalManager.instance == null) {
      return null;
    }

    final managers = globalGetIt();
    return managers.isRegistered<OcptExportManager>() ? managers.get<OcptExportManager>() : null;
  }

  /// Get [_syncManagerOverride], or the one `globalGetIt()` holds when an app-wide manager
  /// environment
  /// actually registered one, or null otherwise — resolved lazily for the very same reason
  /// [_exportManager] is.
  OcptSyncManager? get _syncManager {
    final override = _syncManagerOverride;
    if (override != null) {
      return override;
    }
    if (AbsGlobalManager.instance == null) {
      return null;
    }

    final managers = globalGetIt();
    return managers.isRegistered<OcptSyncManager>() ? managers.get<OcptSyncManager>() : null;
  }

  /// Get [_hostManagerOverride], or the one `globalGetIt()` holds when an app-wide manager
  /// environment
  /// actually registered one, or null otherwise — resolved lazily for the very same reason
  /// [_exportManager] is.
  OcptRelayHostManager? get _hostManager {
    final override = _hostManagerOverride;
    if (override != null) {
      return override;
    }
    if (AbsGlobalManager.instance == null) {
      return null;
    }

    final managers = globalGetIt();
    return managers.isRegistered<OcptRelayHostManager>()
        ? managers.get<OcptRelayHostManager>()
        : null;
  }

  /// Get [_propertiesManagerOverride], or the one `globalGetIt()` holds when an app-wide manager
  /// environment actually registered one, or null otherwise — resolved lazily for the very same
  /// reason [_exportManager] is.
  OcptPropertiesManager? get _propertiesManager {
    final override = _propertiesManagerOverride;
    if (override != null) {
      return override;
    }
    if (AbsGlobalManager.instance == null) {
      return null;
    }

    final managers = globalGetIt();
    return managers.isRegistered<OcptPropertiesManager>()
        ? managers.get<OcptPropertiesManager>()
        : null;
  }

  /// Class constructor
  OcptProjectSettingsBloc({
    OcptProjectsManager? projectsManager,
    OcptExportManager? exportManager,
    OcptSyncManager? syncManager,
    OcptRelayHostManager? hostManager,
    OcptPropertiesManager? propertiesManager,
    OcptFolderLauncher? launchFolder,
  }) : _logger = buildOcptLogsHelper(_loggerCategory),
       _projectsManager = projectsManager ?? globalGetIt().get<OcptProjectsManager>(),
       _exportManagerOverride = exportManager,
       _syncManagerOverride = syncManager,
       _hostManagerOverride = hostManager,
       _propertiesManagerOverride = propertiesManager,
       _launchFolder = launchFolder ?? launchUrl,
       super(const OcptProjectSettingsState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();
    _projectSubscription = _projectsManager.currentProjectStream.listen((project) {
      if (project != null && !isClosed && project.name != state.projectName) {
        add(OcptProjectSettingsProjectRenamedEvent(name: project.name));
      }
    });
    on<OcptProjectSettingsShowInFolderRequestedEvent>(_onShowInFolderRequested);
    on<OcptProjectSettingsShowInFolderFailureDismissedEvent>(_onShowInFolderFailureDismissed);
    on<OcptProjectSettingsMoveRequestedEvent>(_onMoveRequested);
    on<OcptProjectSettingsMoveErrorDismissedEvent>(_onMoveErrorDismissed);
    on<OcptProjectSettingsProjectNameChangedEvent>(_onProjectNameChanged);
    on<OcptProjectSettingsProjectRenamedEvent>(_onProjectRenamed);
    on<OcptProjectSettingsCurrencyChangedEvent>(_onCurrencyChanged);
    on<OcptProjectSettingsPageFormatChangedEvent>(_onPageFormatChanged);
    on<OcptProjectSettingsMinimumRestMinutesChangedEvent>(_onMinimumRestMinutesChanged);
    on<OcptProjectSettingsDefaultVatRateBasisPointsChangedEvent>(
      _onDefaultVatRateBasisPointsChanged,
    );
    on<OcptProjectSettingsMealPriceCentsChangedEvent>(_onMealPriceCentsChanged);
    on<OcptProjectSettingsBuffetPriceCentsChangedEvent>(_onBuffetPriceCentsChanged);
    on<OcptProjectSettingsScreenplayLanguageChangedEvent>(_onScreenplayLanguageChanged);
    on<OcptProjectSettingsDictionaryEditedEvent>(_onDictionaryEdited);
    on<OcptProjectSettingsEpisodeAddedEvent>(_onEpisodeAdded);
    on<OcptProjectSettingsEpisodeTitleChangedEvent>(_onEpisodeTitleChanged);
    on<OcptProjectSettingsEpisodeNumberChangedEvent>(_onEpisodeNumberChanged);
    on<OcptProjectSettingsEpisodeMovedEvent>(_onEpisodeMoved);
    on<OcptProjectSettingsEpisodeDeletionRequestedEvent>(_onEpisodeDeletionRequested);
    on<OcptProjectSettingsEpisodeDeletionPromptDismissedEvent>(_onEpisodeDeletionPromptDismissed);
    on<OcptProjectSettingsEpisodeDeletionConfirmedEvent>(_onEpisodeDeletionConfirmed);
    on<OcptProjectSettingsMileageRateAddedEvent>(_onMileageRateAdded);
    on<OcptProjectSettingsMileageRateLabelChangedEvent>(_onMileageRateLabelChanged);
    on<OcptProjectSettingsMileageRateAmountChangedEvent>(_onMileageRateAmountChanged);
    on<OcptProjectSettingsMileageRateDeletionConfirmedEvent>(_onMileageRateDeletionConfirmed);
  }

  /// {@macro act_flutter_utility.MixinAsyncInitBloc.initAsyncBloc}
  ///
  /// Loads the current project's currency, page format, minimum rest, screenplay language,
  /// episodes and learned dictionary words.
  ///
  /// The route that reaches this page is guarded exactly like the workspace's own: a project is
  /// always open by the time this runs. The fallbacks below only ever matter if that guard were
  /// ever bypassed, and mirror the ones every other reader of these two properties already uses.
  @protected
  @override
  Future<void> initAsyncBloc({required Emitter<OcptProjectSettingsState> emit}) async {
    await super.initAsyncBloc(emit: emit);

    final projectFilePath = _projectsManager.currentProject!.path;
    final projectName = _projectsManager.currentProject!.name;
    final isMobile = _exportManager?.isMobile ?? false;
    final isMoveWithheldByHosting = await _isHostingOnlineForCurrentProject();

    final currencyRead = await _projectsManager.loadCurrentProjectCurrencyCode();
    if (currencyRead.isError) {
      return;
    }

    final currencyCode = currencyRead.value;
    final pageFormatRead = await _projectsManager.loadCurrentProjectPageFormat();
    if (pageFormatRead.isError) {
      return;
    }

    final pageFormat = pageFormatRead.value;
    final minimumRestRead = await _projectsManager.loadCurrentProjectMinimumRestMinutes();
    if (minimumRestRead.isError) {
      return;
    }

    final minimumRestMinutes = minimumRestRead.value;
    final defaultVatRateRead = await _projectsManager.loadCurrentProjectDefaultVatRateBasisPoints();
    if (defaultVatRateRead.isError) {
      return;
    }

    final defaultVatRateBasisPoints = defaultVatRateRead.value;
    final mealPriceRead = await _projectsManager.loadCurrentProjectMealPriceCents();
    if (mealPriceRead.isError) {
      return;
    }

    final mealPriceCents = mealPriceRead.value;
    // `project_info.snackPriceCents` under its user-facing name — the column keeps the schema's
    // own name, but what it prices is the buffet, never a snack in the trade's own words.
    final buffetPriceRead = await _projectsManager.loadCurrentProjectSnackPriceCents();
    if (buffetPriceRead.isError) {
      return;
    }

    final buffetPriceCents = buffetPriceRead.value;
    final screenplayLanguageRead = await _projectsManager.loadCurrentProjectScreenplayLanguage();
    if (screenplayLanguageRead.isError) {
      return;
    }

    final screenplayLanguage = screenplayLanguageRead.value;
    final episodesRead = await _projectsManager.screenplayService.loadEpisodes(database: _database);
    if (episodesRead.isError) {
      return;
    }

    final mileageRatesRead = await _projectsManager.budgetFinancingService.loadMileageRates(
      database: _database,
    );
    if (mileageRatesRead.isError) {
      return;
    }

    final dictionaryWords = await _projectsManager.projectDictionaryService.loadWords(
      database: _database,
    );
    if (dictionaryWords.isError) {
      return;
    }

    emit(
      state.copyToLoaded(
        projectName: projectName,
        projectFilePath: projectFilePath,
        isShowInFolderAvailable: !isMobile,
        isMoveAvailable: !isMobile && !isMoveWithheldByHosting,
        isMoveWithheldByHosting: isMoveWithheldByHosting,
        currencyCode: currencyCode ?? ocptDefaultCurrencyCode,
        pageFormat: pageFormat ?? OcptPageFormat.usLetter,
        minimumRestMinutes: minimumRestMinutes,
        defaultVatRateBasisPoints: defaultVatRateBasisPoints,
        mealPriceCents: mealPriceCents,
        buffetPriceCents: buffetPriceCents,
        screenplayLanguage: screenplayLanguage,
        episodes: episodesRead.value!,
        mileageRates: mileageRatesRead.value!,
        dictionaryWords: dictionaryWords.value!,
      ),
    );
  }

  /// Tell whether an in-app-hosted relay is currently online for the very project this page is open
  /// on
  /// — what [initAsyncBloc] withholds `Move…` for, since a hosted relay keeps this project's
  /// `.relay.sqlite` sidecar open (`OcptProjectsManager.moveCurrentProject`'s own doc comment
  /// explains why the manager itself cannot check this).
  ///
  /// False whenever [_hostManager] or [_syncManager] isn't registered (every widget test that
  /// doesn't exercise this), whenever nothing is hosted at all, and whenever something is hosted
  /// but it is a *different* project than this one — the hosted relay-side id
  /// ([OcptRelayHostManager.hostedProjectId]) is compared against this project's own
  /// ([OcptSyncManager.loadPairedProjectId]), since hosting outlives the workspace bloc across a
  /// navigation to a different project (`docs/architecture/sync.md`).
  Future<bool> _isHostingOnlineForCurrentProject() async {
    final hostManager = _hostManager;
    final syncManager = _syncManager;
    final project = _projectsManager.currentProject;
    if (hostManager == null || syncManager == null || project == null) {
      return false;
    }
    if (hostManager.state is! OcptRelayHostOnline) {
      return false;
    }

    final projectId = await syncManager.loadPairedProjectId(project.fileDatabase);
    return projectId != null && projectId == hostManager.hostedProjectId;
  }

  /// Open the current project's folder in the platform's own file manager — the `Project file`
  /// card's own `Show in folder` action.
  ///
  /// A failure — most likely no application registered to open a folder, which is what a desktop
  /// without a file manager answers — is logged and raised as
  /// [OcptProjectSettingsState.isShowInFolderFailed] for the page to say so: a button that does
  /// nothing at all when clicked reads as broken.
  Future<void> _onShowInFolderRequested(
    OcptProjectSettingsShowInFolderRequestedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final projectFilePath = _projectsManager.currentProject?.path;
    if (projectFilePath == null) {
      return;
    }

    var isOpened = false;
    try {
      isOpened = await _launchFolder(Uri.directory(p.dirname(projectFilePath)));
    } catch (error, stackTrace) {
      _logger.w("Could not open the project's own folder: ${error.runtimeType}", null, stackTrace);
    }

    if (!isOpened) {
      emitter(state.copyWithShowInFolderFailed());
    }
  }

  /// Clear [OcptProjectSettingsState.isShowInFolderFailed] once the page has shown it.
  Future<void> _onShowInFolderFailureDismissed(
    OcptProjectSettingsShowInFolderFailureDismissedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    emitter(state.copyWithShowInFolderFailureDismissed());
  }

  /// Show the native save-file dialog, suggesting the project's current file name inside its
  /// current folder, and moves the project's file there once the user picks a destination — the
  /// `Project file` card's own `Move…` action. A cancelled dialog is a silent no-op.
  ///
  /// A sync session running against the project is stopped before the move and restarted against
  /// the moved database afterwards ([OcptProjectSettingsSyncOps.restartIfPaired]) —
  /// `OcptProjectsManager` cannot do this itself (see [OcptProjectsManager.moveCurrentProject]'s
  /// own doc comment), and a session left running across the swap would find its database
  /// connection closed under it.
  ///
  /// A failure is left in [OcptProjectSettingsState.moveError] for the page to word; on success the
  /// state's own [OcptProjectSettingsState.projectFilePath] reflects the new location.
  Future<void> _onMoveRequested(
    OcptProjectSettingsMoveRequestedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final exportManager = _exportManager;
    final currentPath = _projectsManager.currentProject?.path;
    if (exportManager == null || currentPath == null) {
      return;
    }

    final newFilePath = await exportManager.saveLocationService.pickSaveLocation(
      suggestedFileName: p.basename(currentPath),
      fileTypeLabel: event.fileTypeLabel,
      extensions: [OcptProjectsManager.projectFileExtension],
      initialDirectory: p.dirname(currentPath),
    );
    if (newFilePath == null) {
      // The user cancelled the save-file dialog.
      return;
    }

    final syncManager = _syncManager;
    final hadSyncSession = syncManager?.syncSession != null;
    if (hadSyncSession) {
      await syncManager!.stopSyncSession();
    }

    final result = await _projectsManager.moveCurrentProject(newFilePath: newFilePath);
    if (result.status == OcptProjectMoveStatus.oldFileNotClosed) {
      return;
    }

    if (hadSyncSession) {
      await OcptProjectSettingsSyncOps.restartIfPaired(
        syncManager: _syncManager,
        propertiesManager: _propertiesManager,
        project: _projectsManager.currentProject,
        logger: _logger,
      );
    }

    if (!result.status.isSuccess) {
      emitter(state.copyWithMoveError(moveError: result.status));
      return;
    }

    emitter(state.copyWithMoved(projectFilePath: result.value!.path));
  }

  /// Clear the transient move error currently shown, if any.
  Future<void> _onMoveErrorDismissed(
    OcptProjectSettingsMoveErrorDismissedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    emitter(state.copyWithMoveErrorDismissed());
  }

  /// Give the project the name the user committed, then reflect the name the project has in the
  /// state. A blank name, or the one the page already shows, writes nothing and changes nothing.
  ///
  /// The write starts from the name the page shows, so that a rename another device made since
  /// is told as the value this one replaced. A write that did not go through leaves the name as it
  /// was and has the field go back to it.
  Future<void> _onProjectNameChanged(
    OcptProjectSettingsProjectNameChangedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final name = event.name.trim();
    if (name.isEmpty || name == state.projectName) {
      return;
    }

    final saved = await ocptRunWithEditBases({
      ('project_names', OcptProjectNameService.rowId()): {'name': state.projectName},
    }, () => _projectsManager.renameCurrentProject(name));
    if (saved.isError) {
      emitter(state.copyWithProjectNameRefused());
      return;
    }

    emitter(state.copyWithProjectName(projectName: _projectsManager.currentProject?.name ?? name));
  }

  /// Show the name another device gave the project, which writes nothing and marks nothing.
  Future<void> _onProjectRenamed(
    OcptProjectSettingsProjectRenamedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    if (event.name != state.projectName) {
      emitter(state.copyWithProjectNameSeen(projectName: event.name));
    }
  }

  /// Write the newly picked currency to the project, then reflects it in the state.
  Future<void> _onCurrencyChanged(
    OcptProjectSettingsCurrencyChangedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final saved = await _projectsManager.saveCurrentProjectCurrencyCode(event.currencyCode);
    if (saved.isError) {
      return;
    }

    emitter(state.copyWithCurrencyCode(currencyCode: event.currencyCode));
  }

  /// Write the newly picked page format to the project, then reflects it in the state.
  Future<void> _onPageFormatChanged(
    OcptProjectSettingsPageFormatChangedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final saved = await _projectsManager.saveCurrentProjectPageFormat(event.pageFormat);
    if (saved.isError) {
      return;
    }

    emitter(state.copyWithPageFormat(pageFormat: event.pageFormat));
  }

  /// Write the newly committed minimum rest to the project, then reflects it in the state.
  ///
  /// `hasChanged` is set here exactly as every other field of this page sets it: the schedule
  /// mode's own re-read of this figure (`OcptScheduleProjectSettingsChangedEvent`, fired when this
  /// page pops with it true) depends on that, not on a special case for this one field.
  Future<void> _onMinimumRestMinutesChanged(
    OcptProjectSettingsMinimumRestMinutesChangedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final saved = await _projectsManager.saveCurrentProjectMinimumRestMinutes(event.minutes);
    if (saved.isError) {
      return;
    }

    emitter(state.copyWithMinimumRestMinutes(minimumRestMinutes: event.minutes));
  }

  /// Write the newly committed default VAT rate to the project, then reflects it in the state.
  ///
  /// `event.basisPoints` is written whichever it is, including null and including `0` — the same
  /// reasoning [_onMinimumRestMinutesChanged] already follows for its own field, `0` being as real
  /// a figure here as any other (`OcptProjectSettingsBudgetSection`'s own doc comment).
  Future<void> _onDefaultVatRateBasisPointsChanged(
    OcptProjectSettingsDefaultVatRateBasisPointsChangedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final saved = await _projectsManager.saveCurrentProjectDefaultVatRateBasisPoints(
      event.basisPoints,
    );
    if (saved.isError) {
      return;
    }

    emitter(state.copyWithDefaultVatRate(defaultVatRateBasisPoints: event.basisPoints));
  }

  /// Write the newly committed meal price to the project, then reflects it in the state.
  Future<void> _onMealPriceCentsChanged(
    OcptProjectSettingsMealPriceCentsChangedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final saved = await _projectsManager.saveCurrentProjectMealPriceCents(event.cents);
    if (saved.isError) {
      return;
    }

    emitter(state.copyWithMealPrice(mealPriceCents: event.cents));
  }

  /// Write the newly committed buffet price to the project, then reflects it in the state —
  /// [_onMealPriceCentsChanged]'s sibling. Still written through
  /// `saveCurrentProjectSnackPriceCents`, the schema column's own name.
  Future<void> _onBuffetPriceCentsChanged(
    OcptProjectSettingsBuffetPriceCentsChangedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final saved = await _projectsManager.saveCurrentProjectSnackPriceCents(event.cents);
    if (saved.isError) {
      return;
    }

    emitter(state.copyWithBuffetPrice(buffetPriceCents: event.cents));
  }

  /// Write the newly picked screenplay language to the project, then reflects it in the state.
  ///
  /// `event.screenplayLanguage` is written whichever it is, "None" (null) included: it is what
  /// makes the checker's off switch for this screenplay actually reach the project file, the same
  /// reasoning [_onMinimumRestMinutesChanged] already follows for its own field.
  Future<void> _onScreenplayLanguageChanged(
    OcptProjectSettingsScreenplayLanguageChangedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final saved = await _projectsManager.saveCurrentProjectScreenplayLanguage(
      event.screenplayLanguage,
    );
    if (saved.isError) {
      return;
    }

    emitter(state.copyWithScreenplayLanguage(screenplayLanguage: event.screenplayLanguage));
  }

  /// Apply `OcptProjectDictionaryDialog`'s reported diff to the project's dictionary, then re-read
  /// the live word list so the section's count reflects what the database now holds.
  ///
  /// Every removed word is unlearned **before** any added word is learned — the ordering
  /// `OcptProjectDictionaryDialog._close`'s own doc comment relies on: it is what turns a
  /// case-only re-spelling (`marie` removed, `Marie` added) into
  /// `OcptProjectDictionaryService.learnWord` reviving the very row `unlearnWord` just
  /// tombstoned, rather than leaving a duplicate.
  ///
  /// A no-op, emitting nothing, when the dialog reported no change at all: closing it without
  /// touching anything must not mark the page changed.
  Future<void> _onDictionaryEdited(
    OcptProjectSettingsDictionaryEditedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    if (event.addedWords.isEmpty && event.removedWords.isEmpty) {
      return;
    }

    for (final word in event.removedWords) {
      final unlearned = await _projectsManager.projectDictionaryService.unlearnWord(
        database: _database,
        word: word,
      );
      if (unlearned.isError) {
        return;
      }
    }
    for (final word in event.addedWords) {
      final learned = await _projectsManager.projectDictionaryService.learnWord(
        database: _database,
        word: word,
      );
      if (learned.isError) {
        return;
      }
    }

    final dictionaryWords = await _projectsManager.projectDictionaryService.loadWords(
      database: _database,
    );
    if (dictionaryWords.isError) {
      return;
    }

    emitter(state.copyWithDictionaryWords(dictionaryWords: dictionaryWords.value!));
  }

  /// Append a new episode, numbered "last + 1" by `OcptScreenplayService.createEpisode` itself,
  /// then re-read the project's episodes so the card shows what the database now holds.
  ///
  /// The home card's episode badge is told about it right away
  /// ([OcptProjectsManager.recordCurrentProjectEpisodeCount]) rather than left to the project's
  /// close: an app quit from here would never reach that close, and the badge would go on saying
  /// what the project held when it was opened.
  Future<void> _onEpisodeAdded(
    OcptProjectSettingsEpisodeAddedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final created = await _projectsManager.screenplayService.createEpisode(database: _database);
    if (created.isError) {
      return;
    }

    final episodes = await _projectsManager.screenplayService.loadEpisodes(database: _database);
    if (episodes.isError) {
      return;
    }

    final recorded = await _projectsManager.recordCurrentProjectEpisodeCount();
    if (recorded.isError) {
      return;
    }

    emitter(state.copyWithEpisodeAdded(episodes: episodes.value!, isAdded: created.value != null));
  }

  /// Write the newly committed title of `event.screenplayId`, then re-read the project's
  /// episodes.
  Future<void> _onEpisodeTitleChanged(
    OcptProjectSettingsEpisodeTitleChangedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    // The card shows what the page read: that is what the title started from, whatever another
    // device wrote since.
    final shown = state.episodes.firstWhereOrNull((episode) => episode.id == event.screenplayId);
    final updated = await ocptRunWithEditBases(
      {
        if (shown != null) ('screenplays', event.screenplayId): {'title': shown.title},
      },
      () => _projectsManager.screenplayService.updateEpisode(
        database: _database,
        screenplayId: event.screenplayId,
        title: Value(event.title),
      ),
    );
    if (updated.isError) {
      return;
    }

    final episodes = await _projectsManager.screenplayService.loadEpisodes(database: _database);
    if (episodes.isError) {
      return;
    }

    emitter(state.copyWithEpisodesChanged(episodes: episodes.value!));
  }

  /// Write the newly committed printed number of `event.screenplayId`, then re-read the
  /// project's episodes.
  Future<void> _onEpisodeNumberChanged(
    OcptProjectSettingsEpisodeNumberChangedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final shown = state.episodes.firstWhereOrNull((episode) => episode.id == event.screenplayId);
    final updated = await ocptRunWithEditBases(
      {
        if (shown != null) ('screenplays', event.screenplayId): {'number': shown.number},
      },
      () => _projectsManager.screenplayService.updateEpisode(
        database: _database,
        screenplayId: event.screenplayId,
        number: Value(event.number),
      ),
    );
    if (updated.isError) {
      return;
    }

    final episodes = await _projectsManager.screenplayService.loadEpisodes(database: _database);
    if (episodes.isError) {
      return;
    }

    emitter(state.copyWithEpisodesChanged(episodes: episodes.value!));
  }

  /// Move `event.screenplayId` to [OcptProjectSettingsEpisodeMovedEvent.newPosition], then re-read
  /// the project's episodes in their freshly ordered `sortKey` order.
  Future<void> _onEpisodeMoved(
    OcptProjectSettingsEpisodeMovedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final moved = await _projectsManager.screenplayService.reorderEpisode(
      database: _database,
      screenplayId: event.screenplayId,
      newPosition: event.newPosition,
    );
    if (moved.isError) {
      return;
    }

    final episodes = await _projectsManager.screenplayService.loadEpisodes(database: _database);
    if (episodes.isError) {
      return;
    }

    emitter(state.copyWithEpisodesChanged(episodes: episodes.value!));
  }

  /// Count the takes of the episode whose deletion is asked for and hand both to the view, which
  /// asks for a confirmation or says why the episode stays. The count is read at each request: the
  /// page may have been open while another device was shooting.
  Future<void> _onEpisodeDeletionRequested(
    OcptProjectSettingsEpisodeDeletionRequestedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) => _promptEpisodeDeletion(event.screenplayId, emitter);

  /// Forget the deletion the view took over.
  void _onEpisodeDeletionPromptDismissed(
    OcptProjectSettingsEpisodeDeletionPromptDismissedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) => emitter(state.copyWithEpisodeDeletionPromptDismissed());

  /// Read how many takes the episode [screenplayId] has, and hand its deletion to the view.
  Future<void> _promptEpisodeDeletion(
    String screenplayId,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final takeCount = await _projectsManager.screenplayService.countTakesOfEpisode(
      database: _database,
      screenplayId: screenplayId,
    );
    if (takeCount.isError) {
      return;
    }

    emitter(
      state.copyWithEpisodeDeletionPrompt(screenplayId: screenplayId, takeCount: takeCount.value!),
    );
  }

  /// Delete `event.screenplayId` and its cascade, once the page's own `OcptConfirmDialog` confirmed
  /// it, then re-read the project's remaining episodes.
  ///
  /// `hasChanged` is only set when the deletion actually happened: the card already withholds the
  /// delete affordance on a project's last live episode, and the view asks nothing for an episode
  /// that has takes, but `OcptScreenplayService.deleteEpisode` itself refuses both writes too, and
  /// there is nothing to reload for a mode were this to somehow be reached anyway.
  ///
  /// The home card's episode badge is told about it right away, exactly as [_onEpisodeAdded] does.
  Future<void> _onEpisodeDeletionConfirmed(
    OcptProjectSettingsEpisodeDeletionConfirmedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final deleted = await _projectsManager.screenplayService.deleteEpisode(
      database: _database,
      screenplayId: event.screenplayId,
    );
    if (deleted.isError) {
      return;
    }

    final episodes = await _projectsManager.screenplayService.loadEpisodes(database: _database);
    if (episodes.isError) {
      return;
    }

    final recorded = await _projectsManager.recordCurrentProjectEpisodeCount();
    if (recorded.isError) {
      return;
    }

    emitter(state.copyWithEpisodeDeleted(episodes: episodes.value!, isDeleted: deleted.value!));
  }

  /// Append a new, blank mileage rate, then re-read the project's rates so the card shows what
  /// the database now holds.
  Future<void> _onMileageRateAdded(
    OcptProjectSettingsMileageRateAddedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final created = await _projectsManager.budgetFinancingService.createMileageRate(
      database: _database,
      label: "",
    );
    if (created.isError) {
      return;
    }

    final mileageRatesRead = await _projectsManager.budgetFinancingService.loadMileageRates(
      database: _database,
    );
    if (mileageRatesRead.isError) {
      return;
    }

    emitter(
      state.copyWithMileageRateAdded(
        mileageRates: mileageRatesRead.value!,
        isAdded: created.value != null,
      ),
    );
  }

  /// Write the newly committed label of mileage rate `event.rateId`, then re-read the project's
  /// rates.
  Future<void> _onMileageRateLabelChanged(
    OcptProjectSettingsMileageRateLabelChangedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final shown = state.mileageRates.firstWhereOrNull((rate) => rate.id == event.rateId);
    final updated = await ocptRunWithEditBases(
      {
        if (shown != null) ('budget_mileage_rates', event.rateId): {'label': shown.label},
      },
      () => _projectsManager.budgetFinancingService.updateMileageRate(
        database: _database,
        rateId: event.rateId,
        label: Value(event.label),
      ),
    );
    if (updated.isError) {
      return;
    }

    final mileageRatesRead = await _projectsManager.budgetFinancingService.loadMileageRates(
      database: _database,
    );
    if (mileageRatesRead.isError) {
      return;
    }

    emitter(state.copyWithMileageRatesChanged(mileageRates: mileageRatesRead.value!));
  }

  /// Write the newly committed per-kilometre rate of mileage rate `event.rateId`, then re-read
  /// the project's rates.
  Future<void> _onMileageRateAmountChanged(
    OcptProjectSettingsMileageRateAmountChangedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final shown = state.mileageRates.firstWhereOrNull((rate) => rate.id == event.rateId);
    final updated = await ocptRunWithEditBases(
      {
        if (shown != null)
          ('budget_mileage_rates', event.rateId): {
            'ratePerKmMilliCents': shown.ratePerKmMilliCents,
          },
      },
      () => _projectsManager.budgetFinancingService.updateMileageRate(
        database: _database,
        rateId: event.rateId,
        ratePerKmMilliCents: Value(event.ratePerKmMilliCents),
      ),
    );
    if (updated.isError) {
      return;
    }

    final mileageRatesRead = await _projectsManager.budgetFinancingService.loadMileageRates(
      database: _database,
    );
    if (mileageRatesRead.isError) {
      return;
    }

    emitter(state.copyWithMileageRatesChanged(mileageRates: mileageRatesRead.value!));
  }

  /// Delete `event.rateId`, once the page's own `OcptConfirmDialog` confirmed it, then re-read
  /// the project's remaining rates.
  ///
  /// `OcptBudgetFinancingService.deleteMileageRate` tombstones the row rather than erasing it
  /// (ADR 0010): a live person may still name it through `people.mileageRateId`, and that foreign
  /// key stays satisfied either way, since the row itself is still there — only marked deleted.
  Future<void> _onMileageRateDeletionConfirmed(
    OcptProjectSettingsMileageRateDeletionConfirmedEvent event,
    Emitter<OcptProjectSettingsState> emitter,
  ) async {
    final deleted = await _projectsManager.budgetFinancingService.deleteMileageRate(
      database: _database,
      rateId: event.rateId,
    );
    if (deleted.isError) {
      return;
    }

    final mileageRatesRead = await _projectsManager.budgetFinancingService.loadMileageRates(
      database: _database,
    );
    if (mileageRatesRead.isError) {
      return;
    }

    emitter(state.copyWithMileageRatesChanged(mileageRates: mileageRatesRead.value!));
  }

  /// Stop listening to the open project, then close the bloc.
  @override
  Future<void> close() {
    unawaited(_projectSubscription?.cancel());

    return super.close();
  }
}
