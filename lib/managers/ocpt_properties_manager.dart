// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_intl/act_intl.dart';
import 'package:act_local_storage_manager/act_local_storage_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_themes_manager/act_themes_manager.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:open_cine_prod_tools/managers/legacy_app_data/ocpt_legacy_app_data_manager.dart';
import 'package:open_cine_prod_tools/managers/logging/ocpt_logs_helper_builder.dart';
import 'package:open_cine_prod_tools/managers/mixin_ocpt_joined_projects_properties.dart';
import 'package:open_cine_prod_tools/managers/ocpt_storage_item_extension.dart';
import 'package:open_cine_prod_tools/models/ocpt_recent_project_model.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_page_zoom.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_editor_mode.dart';
import 'package:open_cine_prod_tools/types/ocpt_first_weekday.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_role.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_text_size.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_production_zoom.dart';
import 'package:open_cine_prod_tools/types/ocpt_schedule_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_centre_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_column.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:uuid/uuid.dart';

/// This is the builder for the properties manager of the app
class OcptPropertiesManagerBuilder extends AbstractPropertiesBuilder<OcptPropertiesManager> {
  /// Class constructor
  const OcptPropertiesManagerBuilder() : super(OcptPropertiesManager.new);

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  ///
  /// The legacy application data migration comes first: the preferences file is cached on its
  /// first read, so nothing may read it before the migration has written it.
  @override
  Iterable<Type> dependsOn() => [...super.dependsOn(), OcptLegacyAppDataManager];
}

/// This is the properties manager of the app.
///
/// On top of the [MixinLocaleProperties] wanted locale and the [MixinThemesProperties] theme and
/// brightness, it stores the list of recently opened projects, the preferred editor mode, the
/// app-wide page margins preference, the editor's dock width fractions, its scene-number
/// visibility preference, its spell-check visibility preference, the shot list mode's own dock
/// fractions, visible table columns and last right dock tab, the
/// resources mode's own dock fractions, the breakdown mode's own dock fractions and last right
/// dock tab, the schedule mode's own dock fractions and last right dock tab, the budget mode's own
/// right dock fraction and last right dock tab, the production mode's own dock, view and zoom,
/// whether a mode's help opens by itself and which
/// modes showed it already, the id identifying this replica of the app ([loadOrCreateDeviceId]),
/// each project's own "host on launch" flag ([loadHostOnLaunch]), and the projects this device
/// joined ([MixinOcptJoinedProjects]).
class OcptPropertiesManager extends AbstractPropertiesManager
    with MixinLocaleProperties, MixinThemesProperties, MixinOcptJoinedProjects {
  /// The logger category linked to this manager.
  static const _loggerCategory = "properties";

  /// The separator joining the [OcptShotListColumn] names stored for [shotListVisibleColumns].
  static const _shotListColumnsSeparator = ",";

  /// The separator joining the [OcptWorkspaceMode] names stored for [modeHelpSeenModes].
  static const _modeHelpSeparator = ",";

  /// The separator joining the [OcptWorkspaceMode] names stored for [phoneModeOrder].
  static const _phoneModeOrderSeparator = ",";

  /// This is the key used to stringify or parse the [FountainPageMargins.leftInches] from/to the
  /// JSON object stored for [pageMargins].
  static const _marginLeftKey = "leftInches";

  /// This is the key used to stringify or parse the [FountainPageMargins.rightInches] from/to the
  /// JSON object stored for [pageMargins].
  static const _marginRightKey = "rightInches";

  /// This is the key used to stringify or parse the [FountainPageMargins.topInches] from/to the
  /// JSON object stored for [pageMargins].
  static const _marginTopKey = "topInches";

  /// This is the key used to stringify or parse the [FountainPageMargins.bottomInches] from/to the
  /// JSON object stored for [pageMargins].
  static const _marginBottomKey = "bottomInches";

  /// The logger the stored-value parsers write to. Static: the parsers are handed to the items
  /// below before this manager exists.
  static final LogsHelper _logger = buildOcptLogsHelper(_loggerCategory);

  /// This is the key used to store the recently opened projects in the local storage.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to an empty
  /// list; prefer [addRecentProject] and [removeRecentProject] over storing to this item
  /// directly.
  final SharedPrefsItemWithParser<List<OcptRecentProjectModel>, String> recentProjects;

  /// This is the key used to store the preferred editor mode in the local storage.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to
  /// [OcptEditorMode.styled].
  final SharedPrefsItemWithParser<OcptEditorMode, String> editorMode;

  /// This is the key used to store the size of the on-set mode's text, on this device only.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to
  /// [OcptOnSetTextSize.normal].
  final SharedPrefsItemWithParser<OcptOnSetTextSize, String> onSetTextSize;

  /// This is the key used to store the role the on-set mode is shown for, on this device only.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to
  /// [OcptOnSetRole.scriptSupervisor].
  final SharedPrefsItemWithParser<OcptOnSetRole, String> onSetRole;

  /// This is the key used to store whether a mode's help opens by itself the first time the mode
  /// is opened, on this device only.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to `true`.
  final SharedPreferencesItem<bool> modeHelpAutomatic;

  /// This is the key used to store the modes whose help this device already showed by itself.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to no mode. An
  /// empty set is a meaningful value apart from "nothing stored yet". A stored name no longer
  /// matching any [OcptWorkspaceMode] is dropped, so removing a mode in a later version can never
  /// make this preference unreadable.
  final SharedPrefsItemWithParser<Set<OcptWorkspaceMode>, String> modeHelpSeenModes;

  /// This is the key used to store the order of the modes in the bottom bar of a phone, on this
  /// device only.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to the classic
  /// order. A stored name no longer matching any [OcptWorkspaceMode] is dropped, and so is a
  /// repeated one.
  final SharedPrefsItemWithParser<List<OcptWorkspaceMode>, String> phoneModeOrder;

  /// This is the key used to store which day a week starts on, app-wide.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to
  /// [OcptFirstWeekday.monday].
  final SharedPrefsItemWithParser<OcptFirstWeekday, String> firstWeekday;

  /// This is the key used to store whether the editor's "Word-like" page simulation is enabled.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to `true`
  /// (page simulation is on by default).
  final SharedPreferencesItem<bool> isPageSimulationEnabled;

  /// This is the key used to store whether the styled editor shows every scene heading's number
  /// (explicit or computed) in its left gutter.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to `true` (scene
  /// numbers are shown by default).
  final SharedPreferencesItem<bool> styledSceneNumbersVisible;

  /// This is the key used to store how the screenplay page is zoomed (the styled page and the raw
  /// mode's paper preview): one of the [OcptPageZoom.steps], or the "fit to width" mode.
  ///
  /// Loading it returns null if nothing has been stored yet (or what is stored is no zoom), which
  /// is equivalent to the 100 % step. A stored percentage outside the bounds is brought back to
  /// the nearest step. It is a preference of the user, whatever the project.
  final SharedPrefsItemWithParser<OcptPageZoom, String> styledPageZoom;

  /// This is the key used to store whether this machine shows the spell-check underlines, in
  /// either editing mode.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to `true`.
  final SharedPreferencesItem<bool> spellCheckVisible;

  /// This is the key used to store the left (scenes) dock's width, as a fraction of the editor's
  /// editing row width.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to
  /// `OcptWorkspaceDock.leftDefaultFraction`, applied at the call site.
  final SharedPreferencesItem<double> editorLeftDockFraction;

  /// This is the key used to store the right (preview / syntax) dock's width, as a fraction of
  /// the editor's editing row width.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to
  /// `OcptWorkspaceDock.rightDefaultFraction`, applied at the call site.
  final SharedPreferencesItem<double> editorRightDockFraction;

  /// This is the key used to store the shot list mode's left (sequences) dock width, as a
  /// fraction of its editing row width.
  ///
  /// Kept separate from [editorLeftDockFraction]: the two modes show different panels in that
  /// dock, so a width that suits one has no reason to suit the other. Loading it returns null if
  /// nothing has been stored yet, which is equivalent to `OcptWorkspaceDock.leftDefaultFraction`,
  /// applied at the call site.
  final SharedPreferencesItem<double> shotListLeftDockFraction;

  /// This is the key used to store the shot list mode's right (inspector) dock width, as a
  /// fraction of its editing row width.
  ///
  /// Kept separate from [editorRightDockFraction] for the same reason
  /// [shotListLeftDockFraction] is. Loading it returns null if nothing has been stored yet, which
  /// is equivalent to `OcptWorkspaceDock.rightDefaultFraction`, applied at the call site.
  final SharedPreferencesItem<double> shotListRightDockFraction;

  /// This is the key used to store the resources mode's left (list) dock width, as a fraction of
  /// its editing row width.
  ///
  /// Kept separate from [editorLeftDockFraction] and [shotListLeftDockFraction] for the same reason
  /// the two are kept apart from each other. Loading it returns null if nothing has been stored
  /// yet, which is equivalent to `OcptWorkspaceDock.leftDefaultFraction`, applied at the call site.
  final SharedPreferencesItem<double> resourcesLeftDockFraction;

  /// This is the key used to store the resources mode's right (versions) dock width, as a fraction
  /// of its editing row width.
  ///
  /// Kept separate from [editorRightDockFraction] and [shotListRightDockFraction] for the same
  /// reason. Loading it returns null if nothing has been stored yet, which is equivalent to
  /// `OcptWorkspaceDock.rightDefaultFraction`, applied at the call site.
  final SharedPreferencesItem<double> resourcesRightDockFraction;

  /// This is the key used to store the breakdown mode's left (scenes) dock width, as a fraction of
  /// its editing row width.
  ///
  /// Kept separate from [editorLeftDockFraction], [shotListLeftDockFraction] and
  /// [resourcesLeftDockFraction] for the same reason the three are kept apart from each other.
  /// Loading it returns null if nothing has been stored yet, which is equivalent to
  /// `OcptWorkspaceDock.leftDefaultFraction`, applied at the call site.
  final SharedPreferencesItem<double> breakdownLeftDockFraction;

  /// This is the key used to store the breakdown mode's right (versions) dock width, as a fraction
  /// of its editing row width.
  ///
  /// Kept separate from [editorRightDockFraction], [shotListRightDockFraction] and
  /// [resourcesRightDockFraction] for the same reason. Loading it returns null if nothing has been
  /// stored yet, which is equivalent to `OcptWorkspaceDock.rightDefaultFraction`, applied at the
  /// call site.
  final SharedPreferencesItem<double> breakdownRightDockFraction;

  /// This is the key used to store the tab the breakdown mode's right dock last showed, so
  /// reopening the dock brings it back where the user left it.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to
  /// [OcptBreakdownRightDockTab.inspector].
  final SharedPrefsItemWithParser<OcptBreakdownRightDockTab, String> breakdownLastRightDockTab;

  /// This is the key used to store the schedule mode's left (days) dock width, as a fraction of
  /// its editing row width.
  ///
  /// Kept separate from [editorLeftDockFraction], [shotListLeftDockFraction],
  /// [resourcesLeftDockFraction] and [breakdownLeftDockFraction] for the same reason the four are
  /// kept apart from each other. Loading it returns null if nothing has been stored yet, which is
  /// equivalent to `OcptWorkspaceDock.leftDefaultFraction`, applied at the call site.
  final SharedPreferencesItem<double> scheduleLeftDockFraction;

  /// This is the key used to store the schedule mode's right (inspector/versions) dock width, as a
  /// fraction of its editing row width.
  ///
  /// Kept separate from [editorRightDockFraction], [shotListRightDockFraction],
  /// [resourcesRightDockFraction] and [breakdownRightDockFraction] for the same reason. Loading it
  /// returns null if nothing has been stored yet, which is equivalent to
  /// `OcptWorkspaceDock.rightDefaultFraction`, applied at the call site.
  final SharedPreferencesItem<double> scheduleRightDockFraction;

  /// This is the key used to store the tab the schedule mode's right dock last showed, so
  /// reopening the dock brings it back where the user left it.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to
  /// [OcptScheduleRightDockTab.inspector].
  final SharedPrefsItemWithParser<OcptScheduleRightDockTab, String> scheduleLastRightDockTab;

  /// This is the key used to store the budget mode's right (inspector/versions) dock width, as a
  /// fraction of its editing row width.
  ///
  /// Kept separate from every other mode's own dock-fraction key for the same reason those are
  /// kept apart from each other. Loading it returns null if nothing has been stored yet, which is
  /// equivalent to `OcptWorkspaceDock.rightDefaultFraction`, applied at the call site.
  final SharedPreferencesItem<double> budgetRightDockFraction;

  /// This is the key used to store the tab the budget mode's right dock last showed, so reopening
  /// the dock brings it back where the user left it.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to
  /// [OcptBudgetRightDockTab.inspector].
  final SharedPrefsItemWithParser<OcptBudgetRightDockTab, String> budgetLastRightDockTab;

  /// This is the key used to store the production mode's right dock width, as a fraction of its
  /// content row width. Loading it returns null if nothing has been stored yet, which is
  /// equivalent to `OcptWorkspaceDock.rightDefaultFraction`, applied at the call site.
  final SharedPreferencesItem<double> productionRightDockFraction;

  /// This is the key used to store the tab the production mode's right dock last showed.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to
  /// [OcptProductionRightDockTab.inspector].
  final SharedPrefsItemWithParser<OcptProductionRightDockTab, String> productionLastRightDockTab;

  /// This is the key used to store the central view the production mode last showed.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to
  /// [OcptProductionView.timeline].
  final SharedPrefsItemWithParser<OcptProductionView, String> productionLastView;

  /// This is the key used to store the zoom of the production mode's timeline.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to
  /// [OcptProductionZoom.weeks].
  final SharedPrefsItemWithParser<OcptProductionZoom, String> productionZoom;

  /// This is the key used to store which optional columns of the shot list table are visible, as
  /// the [OcptShotListColumn] names joined by [_shotListColumnsSeparator].
  ///
  /// An empty stored string is a meaningful value (every optional column hidden) and is kept
  /// apart from "nothing stored yet", which loads as null and is equivalent to
  /// [OcptShotListColumn.defaultVisibleColumns], applied at the call site. A stored name no
  /// longer matching any enum value is dropped, so removing a column in a later version can never
  /// make this preference unreadable.
  final SharedPrefsItemWithParser<Set<OcptShotListColumn>, String> shotListVisibleColumns;

  /// This is the key used to store the tab the shot list mode's right dock last showed, so
  /// reopening the dock brings it back where the user left it.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to
  /// [OcptShotListRightDockTab.inspector].
  final SharedPrefsItemWithParser<OcptShotListRightDockTab, String> shotListLastRightDockTab;

  /// This is the key used to store which of the shot list mode's centre views was last shown, so
  /// reopening the mode restores it.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to
  /// [OcptShotListCentreView.table]. A value of [OcptShotListCentreView.floorPlans] stored by a
  /// later build that offers that segment is a value this one's switch simply doesn't reach —
  /// [OcptShotListCentreView]'s own doc comment.
  final SharedPrefsItemWithParser<OcptShotListCentreView, String> shotListLastCentreView;

  /// This is the key used to store the id identifying this replica of the app.
  ///
  /// Prefer [loadOrCreateDeviceId] over reading this item directly: loading it returns null until
  /// something has asked for the id once, and every caller wants the id, not the absence of one.
  final SharedPreferencesItem<String> deviceId;

  /// This is the key used to store the name this person gave this device, once per app: what the
  /// people they share a project with see on their edits, instead of a short identifier.
  ///
  /// Loading it returns null if nothing has been stored yet, which is equivalent to no name: the
  /// presence label stands in. Prefer [loadDeviceName] and [storeDeviceName], which trim it.
  final SharedPreferencesItem<String> deviceName;

  /// This is the key used to store the folder the native save dialog for a new project (or a moved
  /// one) last used, so it opens there again next time instead of
  /// `OcptProjectsManager.getDefaultProjectsDirectory` every time.
  ///
  /// Loading it returns null if nothing has been stored yet, or if the folder it names has since
  /// been deleted — `OcptProjectsManager.suggestedProjectsDirectory` is what falls back to the
  /// default directory in either case.
  final SharedPreferencesItem<String> lastProjectsDirectory;

  /// This is the key used to store the app-wide page margins preference in the local storage.
  ///
  /// Margins are a rendering preference shared by every project (unlike the page format, which is
  /// stored per project in `project_info.pageFormat`). Loading it returns null if nothing has been
  /// stored yet, which is equivalent to `FountainPageMargins.standard()`, applied at the call site.
  final SharedPrefsItemWithParser<FountainPageMargins, String> pageMargins;

  /// The device id minted while the stored one couldn't be read, kept for the whole session and
  /// never stored: see [loadOrCreateDeviceId].
  String? _unsavedDeviceId;

  /// Class constructor
  OcptPropertiesManager()
    : recentProjects = const SharedPrefsItemWithParser<List<OcptRecentProjectModel>, String>(
        "RECENT_PROJECTS",
        parser: _parseRecentProjects,
        castTo: _castRecentProjects,
      ),
      editorMode = SharedPrefsItemWithParser<OcptEditorMode, String>(
        "EDITOR_MODE",
        parser: _parseEditorMode,
        castTo: (value) => value.name,
      ),
      onSetTextSize = SharedPrefsItemWithParser<OcptOnSetTextSize, String>(
        "ON_SET_TEXT_SIZE",
        parser: _parseOnSetTextSize,
        castTo: (value) => value.name,
      ),
      onSetRole = SharedPrefsItemWithParser<OcptOnSetRole, String>(
        "ON_SET_ROLE",
        parser: _parseOnSetRole,
        castTo: (value) => value.name,
      ),
      modeHelpAutomatic = const SharedPreferencesItem<bool>("MODE_HELP_AUTOMATIC"),
      modeHelpSeenModes = const SharedPrefsItemWithParser<Set<OcptWorkspaceMode>, String>(
        "MODE_HELP_SEEN_MODES",
        parser: _parseModeHelpSeenModes,
        castTo: _castModeHelpSeenModes,
      ),
      phoneModeOrder = const SharedPrefsItemWithParser<List<OcptWorkspaceMode>, String>(
        "PHONE_MODE_ORDER",
        parser: _parsePhoneModeOrder,
        castTo: _castPhoneModeOrder,
      ),
      firstWeekday = SharedPrefsItemWithParser<OcptFirstWeekday, String>(
        "FIRST_WEEKDAY",
        parser: _parseFirstWeekday,
        castTo: (value) => value.name,
      ),
      isPageSimulationEnabled = const SharedPreferencesItem<bool>("PAGE_SIMULATION_ENABLED"),
      styledSceneNumbersVisible = const SharedPreferencesItem<bool>("STYLED_SCENE_NUMBERS_VISIBLE"),
      styledPageZoom = SharedPrefsItemWithParser<OcptPageZoom, String>(
        "STYLED_PAGE_ZOOM",
        parser: OcptPageZoom.tryParse,
        castTo: (value) => value.serialized,
      ),
      spellCheckVisible = const SharedPreferencesItem<bool>("SPELL_CHECK_VISIBLE"),
      editorLeftDockFraction = const SharedPreferencesItem<double>("EDITOR_LEFT_DOCK_FRACTION"),
      editorRightDockFraction = const SharedPreferencesItem<double>("EDITOR_RIGHT_DOCK_FRACTION"),
      shotListLeftDockFraction = const SharedPreferencesItem<double>(
        "SHOT_LIST_LEFT_DOCK_FRACTION",
      ),
      shotListRightDockFraction = const SharedPreferencesItem<double>(
        "SHOT_LIST_RIGHT_DOCK_FRACTION",
      ),
      resourcesLeftDockFraction = const SharedPreferencesItem<double>(
        "RESOURCES_LEFT_DOCK_FRACTION",
      ),
      resourcesRightDockFraction = const SharedPreferencesItem<double>(
        "RESOURCES_RIGHT_DOCK_FRACTION",
      ),
      breakdownLeftDockFraction = const SharedPreferencesItem<double>(
        "BREAKDOWN_LEFT_DOCK_FRACTION",
      ),
      breakdownRightDockFraction = const SharedPreferencesItem<double>(
        "BREAKDOWN_RIGHT_DOCK_FRACTION",
      ),
      breakdownLastRightDockTab = SharedPrefsItemWithParser<OcptBreakdownRightDockTab, String>(
        "BREAKDOWN_LAST_RIGHT_DOCK_TAB",
        parser: _parseBreakdownRightDockTab,
        castTo: (value) => value.name,
      ),
      scheduleLeftDockFraction = const SharedPreferencesItem<double>("SCHEDULE_LEFT_DOCK_FRACTION"),
      scheduleRightDockFraction = const SharedPreferencesItem<double>(
        "SCHEDULE_RIGHT_DOCK_FRACTION",
      ),
      scheduleLastRightDockTab = SharedPrefsItemWithParser<OcptScheduleRightDockTab, String>(
        "SCHEDULE_LAST_RIGHT_DOCK_TAB",
        parser: _parseScheduleRightDockTab,
        castTo: (value) => value.name,
      ),
      budgetRightDockFraction = const SharedPreferencesItem<double>("BUDGET_RIGHT_DOCK_FRACTION"),
      budgetLastRightDockTab = SharedPrefsItemWithParser<OcptBudgetRightDockTab, String>(
        "BUDGET_LAST_RIGHT_DOCK_TAB",
        parser: _parseBudgetRightDockTab,
        castTo: (value) => value.name,
      ),
      productionRightDockFraction = const SharedPreferencesItem<double>(
        "PRODUCTION_RIGHT_DOCK_FRACTION",
      ),
      productionLastRightDockTab = SharedPrefsItemWithParser<OcptProductionRightDockTab, String>(
        "PRODUCTION_LAST_RIGHT_DOCK_TAB",
        parser: (value) => _parseProductionName(OcptProductionRightDockTab.values, value),
        castTo: (value) => value.name,
      ),
      productionLastView = SharedPrefsItemWithParser<OcptProductionView, String>(
        "PRODUCTION_LAST_VIEW",
        parser: (value) => _parseProductionName(OcptProductionView.values, value),
        castTo: (value) => value.name,
      ),
      productionZoom = SharedPrefsItemWithParser<OcptProductionZoom, String>(
        "PRODUCTION_ZOOM",
        parser: (value) => _parseProductionName(OcptProductionZoom.values, value),
        castTo: (value) => value.name,
      ),
      shotListVisibleColumns = const SharedPrefsItemWithParser<Set<OcptShotListColumn>, String>(
        "SHOT_LIST_VISIBLE_COLUMNS",
        parser: _parseShotListColumns,
        castTo: _castShotListColumns,
      ),
      shotListLastRightDockTab = SharedPrefsItemWithParser<OcptShotListRightDockTab, String>(
        "SHOT_LIST_LAST_RIGHT_DOCK_TAB",
        parser: _parseShotListRightDockTab,
        castTo: (value) => value.name,
      ),
      shotListLastCentreView = SharedPrefsItemWithParser<OcptShotListCentreView, String>(
        "SHOT_LIST_LAST_CENTRE_VIEW",
        parser: _parseShotListCentreView,
        castTo: (value) => value.name,
      ),
      deviceId = const SharedPreferencesItem<String>("DEVICE_ID"),
      deviceName = const SharedPreferencesItem<String>("DEVICE_NAME"),
      lastProjectsDirectory = const SharedPreferencesItem<String>("LAST_PROJECTS_DIRECTORY"),
      pageMargins = const SharedPrefsItemWithParser<FountainPageMargins, String>(
        "PAGE_MARGINS",
        parser: _parsePageMargins,
        castTo: _castPageMargins,
      );

  /// Get the id identifying this replica of the app, minting and storing one the first time it is
  /// asked for and returning the very same one on every later call and every later launch.
  ///
  /// A device id is what tells one replica of a project from another
  /// (`docs/adr/0010-sync-ready-data-model-prerequisites.md`): it stamps the per-column versions a
  /// merge resolves conflicts with, and identifies the queue of changes still waiting to be sent.
  /// It is a plain UUID and names a *machine's copy of the app*, never a person: the app has no
  /// accounts, and nothing here should ever be shown as one.
  ///
  /// When the stored id can't be read, an id is minted for the session only and never stored: it
  /// would overwrite the one this device is known by. The edits of that session which are not
  /// pushed before the app closes then stay on this device, since a push only sends the changes
  /// stamped with the current id.
  Future<String> loadOrCreateDeviceId() async {
    final unsaved = _unsavedDeviceId;
    if (unsaved != null) {
      return unsaved;
    }

    final result = await deviceId.load();
    if (result.isError) {
      _logger.w("The device id couldn't be read, an unsaved one is used for this session");
      return _unsavedDeviceId ??= const Uuid().v4();
    }

    final stored = result.value;
    if (stored != null && stored.isNotEmpty) {
      return stored;
    }

    final minted = const Uuid().v4();
    await deviceId.store(minted);

    return minted;
  }

  /// Get the name this person gave this device, or null when they gave none (or a blank one).
  Future<String?> loadDeviceName() async {
    final stored = (await deviceName.loadOrNull())?.trim();

    return stored == null || stored.isEmpty ? null : stored;
  }

  /// Store [name], trimmed, as the name of this device; a blank [name] forgets it.
  Future<void> storeDeviceName(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      await deviceName.delete();
    } else {
      await deviceName.store(trimmed);
    }
  }

  /// Tell whether the project identified by [projectId] should start hosting its own relay again
  /// automatically the next time it is opened — the local, per-device, never-synchronised
  /// "réhéberger ce projet au démarrage" preference the hosting panel's checkbox toggles.
  ///
  /// Returns false when nothing has been stored yet (unchecked by default). It is keyed by the
  /// project's own relay-side id, the same id every replica of the project shares, so the choice
  /// is per project; it is a local `SharedPreferences` value, per device, and is never written to
  /// any synchronised table — a device that never hosted a project simply never has it set.
  Future<bool> loadHostOnLaunch(String projectId) =>
      SharedPreferencesItem<bool>(_hostOnLaunchKey(projectId)).loadOr(false);

  /// Store whether [projectId] should auto-host on the next open — see [loadHostOnLaunch].
  Future<void> setHostOnLaunch({required String projectId, required bool value}) =>
      SharedPreferencesItem<bool>(_hostOnLaunchKey(projectId)).store(value);

  /// Add [project] to [recentProjects], or move it to the front if it's already there.
  ///
  /// The list is kept sorted with the most recently opened project first and capped at
  /// [ocptMaxRecentProjects] entries; the oldest entries are dropped past that cap.
  Future<void> addRecentProject(OcptRecentProjectModel project) =>
      _rewriteRecentProjects((current) {
        final withoutDuplicate = current.where((element) => element.path != project.path);

        return [project, ...withoutDuplicate].take(ocptMaxRecentProjects).toList();
      });

  /// Remove the project at [path] from [recentProjects], if it's present.
  Future<void> removeRecentProject(String path) => _rewriteRecentProjects(
    (current) => current.where((element) => element.path != path).toList(),
  );

  /// Update the entry at [oldPath] to [newPath], keeping its name, `lastOpenedAt` and episode
  /// count, and its position in the list — a move is a change of address, not a fresh open. Does
  /// nothing if [oldPath] isn't in [recentProjects] at all.
  Future<void> updateRecentProjectPath({required String oldPath, required String newPath}) =>
      _updateRecentProject(oldPath, (entry) => entry.copyWith(path: newPath));

  /// Update the entry at [path] to [name], keeping its `lastOpenedAt`, episode count and position
  /// in the list — a rename is not a fresh open. Does nothing if [path] isn't in [recentProjects]
  /// at all.
  Future<void> updateRecentProjectName({required String path, required String name}) =>
      _updateRecentProject(path, (entry) => entry.copyWith(name: name));

  /// Update the entry at [path] to carry [episodeCount]. Does nothing if [path] isn't in
  /// [recentProjects] at all.
  Future<void> updateRecentProjectEpisodeCount({required String path, required int episodeCount}) =>
      _updateRecentProject(path, (entry) => entry.copyWith(episodeCount: episodeCount));

  /// Add [mode] to [modeHelpSeenModes].
  ///
  /// When the stored modes can't be read, nothing is written: it would forget the other modes.
  Future<void> addModeHelpSeenMode(OcptWorkspaceMode mode) async {
    final result = await modeHelpSeenModes.load();
    if (result.isError) {
      _logger.w("The modes whose help was shown couldn't be read, they are left as they are");
      return;
    }

    await modeHelpSeenModes.store({...?result.value, mode});
  }

  /// Store what [rewrite] makes of the recent projects, or nothing when it answers null.
  ///
  /// When the list can't be read, nothing is written: it would replace the stored list with one
  /// built from nothing.
  Future<void> _rewriteRecentProjects(
    List<OcptRecentProjectModel>? Function(List<OcptRecentProjectModel> current) rewrite,
  ) async {
    final result = await recentProjects.load();
    if (result.isError) {
      _logger.w("The recent projects couldn't be read, the list is left as it is");
      return;
    }

    final updated = rewrite(result.value ?? const []);
    if (updated != null) {
      await recentProjects.store(updated);
    }
  }

  /// Replace the entry of [recentProjects] at [path] with what [update] makes of it, keeping its
  /// position. Does nothing if [path] isn't in the list at all.
  Future<void> _updateRecentProject(
    String path,
    OcptRecentProjectModel Function(OcptRecentProjectModel entry) update,
  ) => _rewriteRecentProjects((current) {
    final index = current.indexWhere((entry) => entry.path == path);
    if (index == -1) {
      return null;
    }

    final updated = [...current];
    updated[index] = update(updated[index]);

    return updated;
  });

  /// Get the local-storage key [projectId]'s own "host on launch" flag is stored under.
  static String _hostOnLaunchKey(String projectId) => 'HOST_ON_LAUNCH_$projectId';

  /// Parse the [value] stored in the local storage to the list of recent projects.
  ///
  /// Returns an empty list if the [value] isn't a valid JSON array of recent projects: a damaged
  /// list is read as empty rather than as a failure, so that the next write heals it.
  static List<OcptRecentProjectModel> _parseRecentProjects(String value) {
    // Decoded here rather than through the shared helper: on a failure that one logs the whole
    // body, which holds every project's path and name.
    List<Map<String, dynamic>>? jsonList;
    try {
      jsonList = List<Map<String, dynamic>>.from(jsonDecode(value) as List<dynamic>);
    } catch (error) {
      _logger.w(
        "The recent projects stored in the local storage isn't a JSON array, we "
        "can't convert it (${error.runtimeType})",
      );
    }

    final projects = <OcptRecentProjectModel>[];
    for (final jsonEntry in jsonList ?? const <Map<String, dynamic>>[]) {
      final project = OcptRecentProjectModel.fromJson(jsonEntry);
      if (project != null) {
        projects.add(project);
      }
    }

    return projects;
  }

  /// Cast the list of recent projects to the string representation stored in the local storage.
  static String? _castRecentProjects(List<OcptRecentProjectModel> value) =>
      jsonEncode(value.map((project) => project.toJson()).toList());

  /// Parse the [value] stored in the local storage to the wanted [OcptEditorMode].
  ///
  /// Returns null if the [value] doesn't match any of the [OcptEditorMode] values.
  static OcptEditorMode? _parseEditorMode(String value) {
    for (final mode in OcptEditorMode.values) {
      if (mode.name == value) {
        return mode;
      }
    }

    _logger.w(
      "The editor mode stored in the local storage: $value, isn't a known editor "
      "mode, we can't convert it",
    );
    return null;
  }

  /// Parse the [value] stored in the local storage to the wanted [OcptOnSetRole].
  ///
  /// Returns null if the [value] doesn't match any of the [OcptOnSetRole] values.
  static OcptOnSetRole? _parseOnSetRole(String value) {
    for (final role in OcptOnSetRole.values) {
      if (role.name == value) {
        return role;
      }
    }

    _logger.w(
      "The on-set role stored in the local storage: $value, isn't a known role, can't convert it",
    );
    return null;
  }

  /// Parse the [value] stored in the local storage to the wanted [OcptOnSetTextSize].
  ///
  /// Returns null if the [value] doesn't match any of the [OcptOnSetTextSize] values.
  static OcptOnSetTextSize? _parseOnSetTextSize(String value) {
    for (final size in OcptOnSetTextSize.values) {
      if (size.name == value) {
        return size;
      }
    }

    _logger.w(
      "The on-set text size stored in the local storage: $value, isn't a known size, we can't "
      "convert it",
    );
    return null;
  }

  /// Parse the [value] stored in the local storage to the wanted [OcptFirstWeekday].
  ///
  /// Returns null if the [value] doesn't match any of the [OcptFirstWeekday] values.
  static OcptFirstWeekday? _parseFirstWeekday(String value) {
    for (final weekday in OcptFirstWeekday.values) {
      if (weekday.name == value) {
        return weekday;
      }
    }

    _logger.w(
      "The first weekday stored in the local storage: $value, isn't a known first "
      "weekday, we can't convert it",
    );
    return null;
  }

  /// Parse the [value] stored in the local storage to the modes whose help was shown.
  ///
  /// Never returns null: an unknown name is simply skipped.
  static Set<OcptWorkspaceMode>? _parseModeHelpSeenModes(String value) {
    final names = value.split(_modeHelpSeparator);

    return {
      for (final mode in OcptWorkspaceMode.values)
        if (names.contains(mode.name)) mode,
    };
  }

  /// Cast the modes whose help was shown to the string representation stored in the local storage.
  static String? _castModeHelpSeenModes(Set<OcptWorkspaceMode> value) =>
      value.map((mode) => mode.name).join(_modeHelpSeparator);

  /// Parse the [value] stored in the local storage to the order of the modes on a phone.
  ///
  /// Never returns null: an unknown or repeated name is simply skipped.
  static List<OcptWorkspaceMode>? _parsePhoneModeOrder(String value) {
    final modes = <OcptWorkspaceMode>{};
    for (final name in value.split(_phoneModeOrderSeparator)) {
      for (final mode in OcptWorkspaceMode.values) {
        if (mode.name == name) {
          modes.add(mode);
        }
      }
    }

    return modes.toList(growable: false);
  }

  /// Cast the order of the modes on a phone to the string representation stored in the local
  /// storage.
  static String? _castPhoneModeOrder(List<OcptWorkspaceMode> value) =>
      value.map((mode) => mode.name).join(_phoneModeOrderSeparator);

  /// Parse the [value] stored in the local storage to the visible shot list table columns.
  ///
  /// Never returns null: an unknown name is simply skipped, so a preference written by a version
  /// knowing a column this one doesn't still yields the columns both versions agree on rather
  /// than falling back to the defaults wholesale.
  static Set<OcptShotListColumn>? _parseShotListColumns(String value) {
    final names = value.split(_shotListColumnsSeparator);
    final columns = <OcptShotListColumn>{};

    for (final name in names) {
      for (final column in OcptShotListColumn.values) {
        if (column.name == name) {
          columns.add(column);
        }
      }
    }

    return columns;
  }

  /// Cast the visible shot list table columns to the string representation stored in the local
  /// storage.
  static String? _castShotListColumns(Set<OcptShotListColumn> value) =>
      value.map((column) => column.name).join(_shotListColumnsSeparator);

  /// Parse the [value] stored in the local storage to the wanted [OcptShotListRightDockTab].
  ///
  /// Returns null if the [value] doesn't match any of the [OcptShotListRightDockTab] values.
  static OcptShotListRightDockTab? _parseShotListRightDockTab(String value) {
    for (final tab in OcptShotListRightDockTab.values) {
      if (tab.name == value) {
        return tab;
      }
    }

    _logger.w(
      "The shot list right dock tab stored in the local storage: $value, isn't a "
      "known tab, we can't convert it",
    );
    return null;
  }

  /// Parse the [value] stored in the local storage to the wanted [OcptShotListCentreView].
  ///
  /// Returns null if the [value] doesn't match any of the [OcptShotListCentreView] values.
  static OcptShotListCentreView? _parseShotListCentreView(String value) {
    for (final view in OcptShotListCentreView.values) {
      if (view.name == value) {
        return view;
      }
    }

    _logger.w(
      "The shot list centre view stored in the local storage: $value, isn't a "
      "known view, we can't convert it",
    );
    return null;
  }

  /// Parse the [value] stored in the local storage to the wanted [OcptBreakdownRightDockTab].
  ///
  /// Returns null if the [value] doesn't match any of the [OcptBreakdownRightDockTab] values.
  static OcptBreakdownRightDockTab? _parseBreakdownRightDockTab(String value) {
    for (final tab in OcptBreakdownRightDockTab.values) {
      if (tab.name == value) {
        return tab;
      }
    }

    _logger.w(
      "The breakdown right dock tab stored in the local storage: $value, isn't a "
      "known tab, we can't convert it",
    );
    return null;
  }

  /// Parse the [value] stored in the local storage to the wanted [OcptScheduleRightDockTab].
  ///
  /// Returns null if the [value] doesn't match any of the [OcptScheduleRightDockTab] values.
  static OcptScheduleRightDockTab? _parseScheduleRightDockTab(String value) {
    for (final tab in OcptScheduleRightDockTab.values) {
      if (tab.name == value) {
        return tab;
      }
    }

    _logger.w(
      "The schedule right dock tab stored in the local storage: $value, isn't a "
      "known tab, we can't convert it",
    );
    return null;
  }

  /// Parse the [value] stored in the local storage to the wanted [OcptBudgetRightDockTab].
  ///
  /// Returns null if the [value] doesn't match any of the [OcptBudgetRightDockTab] values.
  static OcptBudgetRightDockTab? _parseBudgetRightDockTab(String value) {
    for (final tab in OcptBudgetRightDockTab.values) {
      if (tab.name == value) {
        return tab;
      }
    }

    _logger.w(
      "The budget right dock tab stored in the local storage: $value, isn't a "
      "known tab, we can't convert it",
    );
    return null;
  }

  /// Parse the [value] stored in the local storage to the one of [values] bearing that name.
  ///
  /// Returns null if the [value] doesn't match any of them.
  static T? _parseProductionName<T extends Enum>(List<T> values, String value) {
    for (final candidate in values) {
      if (candidate.name == value) {
        return candidate;
      }
    }

    _logger.w("The production choice stored in the local storage: $value, isn't a known one");
    return null;
  }

  /// Parse the [value] stored in the local storage to the app-wide page margins.
  ///
  /// Returns null if the [value] isn't a valid JSON object holding the four margins.
  static FountainPageMargins? _parsePageMargins(String value) {
    final json = JsonUtility.parseJsonBodyToObj(value, logger: _logger);
    if (json == null) {
      _logger.w(
        "The page margins stored in the local storage isn't a JSON object, we can't "
        "convert it",
      );
      return null;
    }

    final leftResult = JsonUtility.getOnePrimaryElement<double>(
      json: json,
      key: _marginLeftKey,
      logger: _logger,
    );
    final rightResult = JsonUtility.getOnePrimaryElement<double>(
      json: json,
      key: _marginRightKey,
      logger: _logger,
    );
    final topResult = JsonUtility.getOnePrimaryElement<double>(
      json: json,
      key: _marginTopKey,
      logger: _logger,
    );
    final bottomResult = JsonUtility.getOnePrimaryElement<double>(
      json: json,
      key: _marginBottomKey,
      logger: _logger,
    );

    if (leftResult.isError || rightResult.isError || topResult.isError || bottomResult.isError) {
      _logger.w("A problem occurred when tried to get the page margins from the given JSON");
      return null;
    }

    return FountainPageMargins(
      leftInches: leftResult.value!,
      rightInches: rightResult.value!,
      topInches: topResult.value!,
      bottomInches: bottomResult.value!,
    );
  }

  /// Cast the page margins to the JSON string representation stored in the local storage.
  static String? _castPageMargins(FountainPageMargins value) => jsonEncode({
    _marginLeftKey: value.leftInches,
    _marginRightKey: value.rightInches,
    _marginTopKey: value.topInches,
    _marginBottomKey: value.bottomInches,
  });
}
