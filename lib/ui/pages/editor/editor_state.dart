// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:fountain_kit/fountain_kit.dart';
import 'package:open_cine_prod_tools/models/ocpt_page_setup.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_notice.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_report.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_package_target.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_version.dart';
import 'package:open_cine_prod_tools/models/ocpt_project_working_copy_state.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_page_zoom.dart';
import 'package:open_cine_prod_tools/types/ocpt_editor_mode.dart';
import 'package:open_cine_prod_tools/types/ocpt_editor_reload_cause.dart';
import 'package:open_cine_prod_tools/types/ocpt_editor_right_dock_tab.dart';
import 'package:open_cine_prod_tools/types/ocpt_page_format.dart';
import 'package:open_cine_prod_tools/types/ocpt_project_version_notice_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_screenplay_language.dart';
import 'package:open_cine_prod_tools/ui/pages/editor/editor_jump_request.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mixin_ocpt_mode_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mixin_ocpt_project_package_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/blocs/mixin_ocpt_project_versions_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_current_scene_index.dart';

export 'package:open_cine_prod_tools/ui/pages/editor/editor_jump_request.dart';

/// The state of `OcptEditorBloc`.
///
/// Mixes in [MixinOcptProjectVersionsState], the slice every production mode shares: the project's
/// versions belong to the project, not to the screenplay, so the fields the `Versions` dock tab
/// reads come from there rather than being declared here.
class OcptEditorState extends BlocStateForMixin<OcptEditorState>
    with
        MixinOcptModeState<OcptEditorState>,
        MixinOcptProjectVersionsState<OcptEditorState>,
        MixinOcptProjectPackageState<OcptEditorState> {
  /// Whether the screenplay is still being loaded from the project database.
  final bool isLoading;

  /// The title shown in the toolbar: the name of the project currently open.
  @override
  final String title;

  /// The full source text as last reported to the bloc (the text controller owns the live text).
  final String text;

  /// The text [text] derives from: what the project stored when the buffer was last loaded or
  /// saved. A save hands it to the service, which merges the buffer with what is stored now when
  /// another replica's text arrived in between, instead of writing the buffer over it.
  final String baseText;

  /// The last parsed document, or null while nothing has been parsed yet.
  ///
  /// The document lags [text] by the parse debounce delay: it always corresponds to some recent
  /// value of [text], not necessarily the latest one.
  final FountainDocument? document;

  /// Whether [text] holds changes that haven't been saved to the project database yet.
  final bool isDirty;

  /// Whether a save is currently in progress.
  final bool isSaving;

  /// The time of the last successful save, or null if nothing was saved in this session yet.
  final DateTime? lastSavedAt;

  /// Whether the last save attempt failed; shown as a transient SnackBar then dismissed.
  final bool hasSaveError;

  /// The 0-based source line the editor caret is currently on.
  final int currentLine;

  /// Whether the scene panel is shown.
  final bool isScenePanelVisible;

  /// Whether the window is at a compact width, as the page last told the bloc
  /// (`OcptEditorCompactLayoutChangedEvent`); false until it does.
  final bool isCompactLayout;

  /// The right dock's currently active tab, or null if the dock is closed.
  ///
  /// Session-local, like [isScenePanelVisible]: it always starts on [OcptEditorRightDockTab
  /// .preview] when the editor opens, then only changes through explicit user action (the
  /// toolbar's tab buttons, or the dock's own close button) or the raw/styled mode-switch
  /// transition documented on [autoClosedRightDockTab].
  final OcptEditorRightDockTab? rightDockTab;

  /// The tab the right dock last showed, kept even while the dock is closed so the toolbar's own
  /// right dock toggle can reopen it where the user left it.
  ///
  /// Unlike [rightDockTab], this never goes back to null: it starts on
  /// [OcptEditorRightDockTab.preview] and then follows every tab the user selects, whether that
  /// selection opened the dock, switched it or closed it. Reopening the dock still applies the
  /// styled mode's own rule on top of it (that mode has no preview tab at all), see
  /// `OcptEditorBloc`'s right dock toggle handler.
  final OcptEditorRightDockTab lastRightDockTab;

  /// The tab a raw → styled mode switch auto-closed while it was the active [rightDockTab],
  /// restored the next time the mode switches back to raw (and this cleared back to null in the
  /// process).
  ///
  /// Any explicit user action on the dock (selecting a tab from the toolbar, or closing the dock
  /// by hand) also clears this immediately, so a dock the user closed on purpose never reopens
  /// behind their back on a later mode switch.
  final OcptEditorRightDockTab? autoClosedRightDockTab;

  /// The left (scenes) dock's width, as a fraction of the editing row's width.
  ///
  /// Persisted through `OcptPropertiesManager.editorLeftDockFraction`, loaded once on entry and
  /// updated (debounced to the end of a drag, never per-frame) on every resize.
  final double leftDockFraction;

  /// The right (preview / syntax) dock's width, as a fraction of the editing row's width.
  ///
  /// Persisted through `OcptPropertiesManager.editorRightDockFraction`, loaded once on entry and
  /// updated (debounced to the end of a drag, never per-frame) on every resize.
  final double rightDockFraction;

  /// The current editing mode: the styled block editor or the raw text source.
  ///
  /// Persisted through `OcptPropertiesManager.editorMode`, loaded once on entry and updated on
  /// every toggle.
  final OcptEditorMode mode;

  /// The page setup (format and margins) of the project, driving the preview's and the styled
  /// page editor's layout metrics.
  final OcptPageSetup pageSetup;

  /// Whether the "Word-like" page simulation (distinct paper sheets, real page size and
  /// margins) is enabled, in both the raw preview and the styled editor.
  ///
  /// Persisted through `OcptPropertiesManager.isPageSimulationEnabled`, loaded once on entry and
  /// updated on every toggle; on by default.
  final bool isPageSimulationEnabled;

  /// Whether the styled editor shows every scene heading's number (explicit or computed) in its
  /// left gutter.
  ///
  /// Persisted through `OcptPropertiesManager.styledSceneNumbersVisible`, loaded once on entry and
  /// updated on every toggle; on by default.
  final bool areStyledSceneNumbersVisible;

  /// How the screenplay page is zoomed, in the styled editor and in the raw mode's paper preview:
  /// one of the [OcptPageZoom.steps], or the "fit to width" mode.
  ///
  /// Persisted through `OcptPropertiesManager.styledPageZoom`, loaded once on entry and updated on
  /// every change; 100 % by default. Use [pageZoomFactor] for the factor the page is typeset at.
  final OcptPageZoom styledPageZoom;

  /// The factor the "fit to width" mode resolves to, as last measured by the area the page is
  /// shown in (bounded to [OcptPageZoom.minFactor]–[OcptPageZoom.maxFactor]).
  ///
  /// Never persisted: it only follows the window. It is what the status bar shows and what a step
  /// starts from while [styledPageZoom] is the "fit to width" mode.
  final double measuredFitPageZoomFactor;

  /// Whether this machine wants the spell-check underlines shown, in either editing mode.
  ///
  /// Persisted through `OcptPropertiesManager.spellCheckVisible`, loaded once on entry and updated
  /// on every toggle; on by default. This is one of the two independent on/off switches
  /// (`docs/architecture/screenplay.md`) — the other is [screenplayLanguage] — and
  /// nothing is checked while either is off: `OcptEditorBloc` only loads a dictionary into
  /// `OcptSpellCheckManager` and only requests a check when both are satisfied.
  final bool isSpellCheckVisible;

  /// The language the open project's screenplays are written in, or null if nobody has said (or no
  /// project is open) — see [OcptScreenplayLanguage]'s own doc comment.
  ///
  /// Read from `OcptProjectsManager.loadCurrentProjectScreenplayLanguage` on entry and re-read
  /// whenever the project settings page might have changed it; this is the second of the two
  /// on/off switches (see [isSpellCheckVisible]'s own doc comment).
  final OcptScreenplayLanguage? screenplayLanguage;

  /// The pending caret jump request, or null if none was ever made.
  ///
  /// The page keeps track of the last [OcptEditorJumpRequest.id] it applied, so this doesn't
  /// need to be cleared once handled.
  final OcptEditorJumpRequest? jumpRequest;

  /// {@macro open_cine_prod_tools.MixinOcptModeState.reloadEpoch}
  ///
  /// In this mode: a whole load, a screenplay text replaced by an action (an import, a title page
  /// rewrite) and a page setup change. Typing moves nothing, it is what the parse debounce is for.
  @override
  final int reloadEpoch;

  /// {@macro open_cine_prod_tools.MixinOcptModeState.selectionEpoch}
  ///
  /// In this mode the only selection a command moves is the scene a jump request names; the caret
  /// itself is [currentLine], read straight off the state.
  @override
  final int selectionEpoch;

  /// What moved [reloadEpoch] the last time it advanced.
  final OcptEditorReloadCause reloadCause;

  /// {@macro open_cine_prod_tools.MixinOcptProjectVersionsState.projectVersions}
  @override
  final List<OcptProjectVersion> projectVersions;

  /// {@macro open_cine_prod_tools.MixinOcptProjectVersionsState.previewedVersionId}
  @override
  final String? previewedVersionId;

  /// {@macro open_cine_prod_tools.MixinOcptProjectVersionsState.workingCopy}
  @override
  final OcptProjectWorkingCopyState? workingCopy;

  /// {@macro open_cine_prod_tools.MixinOcptProjectVersionsState.versionPendingDeletionId}
  @override
  final String? versionPendingDeletionId;

  /// {@macro open_cine_prod_tools.MixinOcptProjectVersionsState.versionPendingRestoreId}
  @override
  final String? versionPendingRestoreId;

  /// {@macro open_cine_prod_tools.MixinOcptProjectVersionsState.versionPendingRenameId}
  @override
  final String? versionPendingRenameId;

  /// {@macro open_cine_prod_tools.MixinOcptProjectVersionsState.projectVersionNotice}
  @override
  final OcptProjectVersionNoticeKind? projectVersionNotice;

  /// {@macro open_cine_prod_tools.MixinOcptProjectPackageState.projectPackagePendingExport}
  @override
  final OcptProjectPackagePreflight? projectPackagePendingExport;

  /// {@macro open_cine_prod_tools.MixinOcptProjectPackageState.projectPackageNotice}
  @override
  final OcptProjectPackageNotice? projectPackageNotice;

  /// {@macro open_cine_prod_tools.MixinOcptProjectPackageState.projectPackagePendingExportTarget}
  @override
  final OcptProjectPackageTarget? projectPackagePendingExportTarget;

  /// Tell whether the right dock's formatted-preview tab exists at all right now.
  ///
  /// Two states have no use for it, for the same reason: what the centre already shows *is* the
  /// formatted screenplay — the styled block editor, and the read-only preview a project version is
  /// shown through. `OcptEditorBloc` applies the same predicate to the mode it is about to switch
  /// to, through [isPreviewTabAvailableFor], so an open preview tab is auto-closed (and remembered)
  /// rather than left showing nothing.
  bool get isPreviewTabAvailable =>
      isPreviewTabAvailableFor(mode: mode, isReadOnly: isPreviewingVersion);

  /// Get the factor the screenplay page is typeset at: the step of [styledPageZoom], or the
  /// [measuredFitPageZoomFactor] while it is the "fit to width" mode.
  double get pageZoomFactor => styledPageZoom.factorFor(measuredFitPageZoomFactor);

  /// Get the scene headings of [document], in source order (empty while nothing is parsed).
  List<FountainSceneHeading> get scenes => document?.scenes ?? const [];

  /// Get the index, in [scenes], of the scene containing [currentLine], or null while nothing is
  /// parsed yet or the caret precedes every scene. Cheap to derive live from state already
  /// tracked, unlike the scene statistics `OcptEditorStatisticsBloc` computes.
  int? get currentSceneIndex => currentSceneIndexFor(scenes, currentLine);

  /// Class constructor
  const OcptEditorState({
    required this.isLoading,
    required this.title,
    required this.text,
    required this.baseText,
    required this.document,
    required this.isDirty,
    required this.isSaving,
    required this.lastSavedAt,
    required this.hasSaveError,
    required this.currentLine,
    required this.isScenePanelVisible,
    required this.isCompactLayout,
    required this.rightDockTab,
    required this.lastRightDockTab,
    required this.autoClosedRightDockTab,
    required this.leftDockFraction,
    required this.rightDockFraction,
    required this.mode,
    required this.pageSetup,
    required this.isPageSimulationEnabled,
    required this.areStyledSceneNumbersVisible,
    required this.styledPageZoom,
    required this.measuredFitPageZoomFactor,
    required this.isSpellCheckVisible,
    required this.screenplayLanguage,
    required this.jumpRequest,
    required this.reloadEpoch,
    required this.selectionEpoch,
    required this.reloadCause,
    required this.projectVersions,
    required this.previewedVersionId,
    required this.workingCopy,
    required this.versionPendingDeletionId,
    required this.versionPendingRestoreId,
    required this.versionPendingRenameId,
    required this.projectVersionNotice,
    required this.projectPackagePendingExport,
    required this.projectPackageNotice,
    required this.projectPackagePendingExportTarget,
  });

  /// Init class constructor
  const OcptEditorState.init()
    : isLoading = true,
      title = "",
      text = "",
      baseText = "",
      document = null,
      isDirty = false,
      isSaving = false,
      lastSavedAt = null,
      hasSaveError = false,
      currentLine = 0,
      isScenePanelVisible = true,
      isCompactLayout = false,
      rightDockTab = OcptEditorRightDockTab.preview,
      lastRightDockTab = OcptEditorRightDockTab.preview,
      autoClosedRightDockTab = null,
      leftDockFraction = OcptWorkspaceDock.leftDefaultFraction,
      rightDockFraction = OcptWorkspaceDock.rightDefaultFraction,
      mode = OcptEditorMode.styled,
      pageSetup = const OcptPageSetup.standard(),
      isPageSimulationEnabled = true,
      areStyledSceneNumbersVisible = true,
      styledPageZoom = const OcptPageZoom.actualSize(),
      measuredFitPageZoomFactor = 1,
      isSpellCheckVisible = true,
      screenplayLanguage = null,
      jumpRequest = null,
      reloadEpoch = 0,
      selectionEpoch = 0,
      reloadCause = OcptEditorReloadCause.none,
      projectVersions = const [],
      previewedVersionId = null,
      workingCopy = null,
      versionPendingDeletionId = null,
      versionPendingRestoreId = null,
      versionPendingRenameId = null,
      projectVersionNotice = null,
      projectPackagePendingExport = null,
      projectPackageNotice = null,
      projectPackagePendingExportTarget = null;

  /// {@macro act_flutter_utility.BlocStateForMixin.copyWith}
  ///
  /// [document], [lastSavedAt] and [jumpRequest] are only replaced when a new value is given: they
  /// never go back to null once set, so no force flag is needed for them. [rightDockTab],
  /// [autoClosedRightDockTab] and [screenplayLanguage] are only replaced when a new value is given
  /// or their force flag is true ([forceRightDockTabValue], [forceAutoClosedRightDockTabValue],
  /// [forceScreenplayLanguageValue]): all three legitimately go back to null during the editor's
  /// lifetime (closing the dock, restoring it on a mode switch, a project's language being unset),
  /// so the "never goes back to null" shortcut used above doesn't apply to them.
  @override
  OcptEditorState copyWith({
    bool? isLoading,
    String? title,
    String? text,
    String? baseText,
    FountainDocument? document,
    bool forceDocumentValue = false,
    bool? isDirty,
    bool? isSaving,
    DateTime? lastSavedAt,
    bool forceLastSavedAtValue = false,
    bool? hasSaveError,
    int? currentLine,
    bool? isScenePanelVisible,
    bool? isCompactLayout,
    OcptEditorRightDockTab? rightDockTab,
    bool forceRightDockTabValue = false,
    OcptEditorRightDockTab? lastRightDockTab,
    OcptEditorRightDockTab? autoClosedRightDockTab,
    bool forceAutoClosedRightDockTabValue = false,
    double? leftDockFraction,
    double? rightDockFraction,
    OcptEditorMode? mode,
    OcptPageSetup? pageSetup,
    bool? isPageSimulationEnabled,
    bool? areStyledSceneNumbersVisible,
    OcptPageZoom? styledPageZoom,
    double? measuredFitPageZoomFactor,
    bool? isSpellCheckVisible,
    OcptScreenplayLanguage? screenplayLanguage,
    bool forceScreenplayLanguageValue = false,
    OcptEditorJumpRequest? jumpRequest,
    bool forceJumpRequestValue = false,
    int? reloadEpoch,
    int? selectionEpoch,
    OcptEditorReloadCause? reloadCause,
    List<OcptProjectVersion>? projectVersions,
    String? previewedVersionId,
    bool forcePreviewedVersionIdValue = false,
    OcptProjectWorkingCopyState? workingCopy,
    bool forceWorkingCopyValue = false,
    String? versionPendingDeletionId,
    bool forceVersionPendingDeletionIdValue = false,
    String? versionPendingRestoreId,
    bool forceVersionPendingRestoreIdValue = false,
    String? versionPendingRenameId,
    bool forceVersionPendingRenameIdValue = false,
    OcptProjectVersionNoticeKind? projectVersionNotice,
    bool forceProjectVersionNoticeValue = false,
    OcptProjectPackagePreflight? projectPackagePendingExport,
    bool forceProjectPackagePendingExportValue = false,
    OcptProjectPackageNotice? projectPackageNotice,
    bool forceProjectPackageNoticeValue = false,
    OcptProjectPackageTarget? projectPackagePendingExportTarget,
    bool forceProjectPackagePendingExportTargetValue = false,
  }) => OcptEditorState(
    isLoading: isLoading ?? this.isLoading,
    title: title ?? this.title,
    text: text ?? this.text,
    baseText: baseText ?? this.baseText,
    document: document ?? (forceDocumentValue ? null : this.document),
    isDirty: isDirty ?? this.isDirty,
    isSaving: isSaving ?? this.isSaving,
    lastSavedAt: lastSavedAt ?? (forceLastSavedAtValue ? null : this.lastSavedAt),
    hasSaveError: hasSaveError ?? this.hasSaveError,
    currentLine: currentLine ?? this.currentLine,
    isScenePanelVisible: isScenePanelVisible ?? this.isScenePanelVisible,
    isCompactLayout: isCompactLayout ?? this.isCompactLayout,
    rightDockTab: rightDockTab ?? (forceRightDockTabValue ? null : this.rightDockTab),
    lastRightDockTab: lastRightDockTab ?? this.lastRightDockTab,
    autoClosedRightDockTab:
        autoClosedRightDockTab ??
        (forceAutoClosedRightDockTabValue ? null : this.autoClosedRightDockTab),
    leftDockFraction: leftDockFraction ?? this.leftDockFraction,
    rightDockFraction: rightDockFraction ?? this.rightDockFraction,
    mode: mode ?? this.mode,
    pageSetup: pageSetup ?? this.pageSetup,
    isPageSimulationEnabled: isPageSimulationEnabled ?? this.isPageSimulationEnabled,
    areStyledSceneNumbersVisible: areStyledSceneNumbersVisible ?? this.areStyledSceneNumbersVisible,
    styledPageZoom: styledPageZoom ?? this.styledPageZoom,
    measuredFitPageZoomFactor: measuredFitPageZoomFactor ?? this.measuredFitPageZoomFactor,
    isSpellCheckVisible: isSpellCheckVisible ?? this.isSpellCheckVisible,
    screenplayLanguage:
        screenplayLanguage ?? (forceScreenplayLanguageValue ? null : this.screenplayLanguage),
    jumpRequest: jumpRequest ?? (forceJumpRequestValue ? null : this.jumpRequest),
    reloadEpoch: reloadEpoch ?? this.reloadEpoch,
    selectionEpoch: selectionEpoch ?? this.selectionEpoch,
    reloadCause: reloadCause ?? this.reloadCause,
    projectVersions: projectVersions ?? this.projectVersions,
    previewedVersionId:
        previewedVersionId ?? (forcePreviewedVersionIdValue ? null : this.previewedVersionId),
    workingCopy: workingCopy ?? (forceWorkingCopyValue ? null : this.workingCopy),
    versionPendingDeletionId:
        versionPendingDeletionId ??
        (forceVersionPendingDeletionIdValue ? null : this.versionPendingDeletionId),
    versionPendingRestoreId:
        versionPendingRestoreId ??
        (forceVersionPendingRestoreIdValue ? null : this.versionPendingRestoreId),
    versionPendingRenameId:
        versionPendingRenameId ??
        (forceVersionPendingRenameIdValue ? null : this.versionPendingRenameId),
    projectVersionNotice:
        projectVersionNotice ?? (forceProjectVersionNoticeValue ? null : this.projectVersionNotice),
    projectPackagePendingExport:
        projectPackagePendingExport ??
        (forceProjectPackagePendingExportValue ? null : this.projectPackagePendingExport),
    projectPackageNotice:
        projectPackageNotice ?? (forceProjectPackageNoticeValue ? null : this.projectPackageNotice),
    projectPackagePendingExportTarget:
        projectPackagePendingExportTarget ??
        (forceProjectPackagePendingExportTargetValue
            ? null
            : this.projectPackagePendingExportTarget),
  );

  /// {@macro open_cine_prod_tools.MixinOcptProjectVersionsState.copyProjectVersionsState}
  @override
  OcptEditorState copyProjectVersionsState({
    List<OcptProjectVersion>? projectVersions,
    String? previewedVersionId,
    bool forcePreviewedVersionIdValue = false,
    OcptProjectWorkingCopyState? workingCopy,
    bool forceWorkingCopyValue = false,
    String? versionPendingDeletionId,
    bool forceVersionPendingDeletionIdValue = false,
    String? versionPendingRestoreId,
    bool forceVersionPendingRestoreIdValue = false,
    String? versionPendingRenameId,
    bool forceVersionPendingRenameIdValue = false,
    OcptProjectVersionNoticeKind? projectVersionNotice,
    bool forceProjectVersionNoticeValue = false,
  }) => copyWith(
    projectVersions: projectVersions,
    previewedVersionId: previewedVersionId,
    forcePreviewedVersionIdValue: forcePreviewedVersionIdValue,
    workingCopy: workingCopy,
    forceWorkingCopyValue: forceWorkingCopyValue,
    versionPendingDeletionId: versionPendingDeletionId,
    forceVersionPendingDeletionIdValue: forceVersionPendingDeletionIdValue,
    versionPendingRestoreId: versionPendingRestoreId,
    forceVersionPendingRestoreIdValue: forceVersionPendingRestoreIdValue,
    versionPendingRenameId: versionPendingRenameId,
    forceVersionPendingRenameIdValue: forceVersionPendingRenameIdValue,
    projectVersionNotice: projectVersionNotice,
    forceProjectVersionNoticeValue: forceProjectVersionNoticeValue,
  );

  /// {@macro open_cine_prod_tools.MixinOcptProjectPackageState.copyProjectPackageState}
  @override
  OcptEditorState copyProjectPackageState({
    OcptProjectPackagePreflight? projectPackagePendingExport,
    bool forceProjectPackagePendingExportValue = false,
    OcptProjectPackageNotice? projectPackageNotice,
    bool forceProjectPackageNoticeValue = false,
    OcptProjectPackageTarget? projectPackagePendingExportTarget,
    bool forceProjectPackagePendingExportTargetValue = false,
  }) => copyWith(
    projectPackagePendingExport: projectPackagePendingExport,
    forceProjectPackagePendingExportValue: forceProjectPackagePendingExportValue,
    projectPackageNotice: projectPackageNotice,
    forceProjectPackageNoticeValue: forceProjectPackageNoticeValue,
    projectPackagePendingExportTarget: projectPackagePendingExportTarget,
    forceProjectPackagePendingExportTargetValue: forceProjectPackagePendingExportTargetValue,
  );

  /// Copy this state with [title] as the name of the project, and everything else untouched.
  @override
  OcptEditorState copyWithTitle({required String title}) => copyWith(title: title);

  /// Copy this state as loaded when no project is open: the document and the display preferences
  /// read, no version previewed, and the reload epoch moved with the cause
  /// [OcptEditorReloadCause.load].
  OcptEditorState copyToLoadedWithoutProject({
    required FountainDocument document,
    required OcptEditorMode mode,
    required bool isPageSimulationEnabled,
    required bool areStyledSceneNumbersVisible,
    required OcptPageZoom styledPageZoom,
    required bool isSpellCheckVisible,
    required OcptScreenplayLanguage? screenplayLanguage,
    required double leftDockFraction,
    required double rightDockFraction,
    required OcptEditorRightDockTab? rightDockTab,
    required bool forceRightDockTabValue,
    required OcptEditorRightDockTab? autoClosedRightDockTab,
    required bool forceAutoClosedRightDockTabValue,
  }) => copyWith(
    isLoading: false,
    document: document,
    mode: mode,
    forcePreviewedVersionIdValue: true,
    isPageSimulationEnabled: isPageSimulationEnabled,
    areStyledSceneNumbersVisible: areStyledSceneNumbersVisible,
    styledPageZoom: styledPageZoom,
    isSpellCheckVisible: isSpellCheckVisible,
    screenplayLanguage: screenplayLanguage,
    forceScreenplayLanguageValue: screenplayLanguage == null,
    leftDockFraction: leftDockFraction,
    rightDockFraction: rightDockFraction,
    rightDockTab: rightDockTab,
    forceRightDockTabValue: forceRightDockTabValue,
    autoClosedRightDockTab: autoClosedRightDockTab,
    forceAutoClosedRightDockTabValue: forceAutoClosedRightDockTabValue,
    reloadEpoch: reloadEpoch + 1,
    reloadCause: OcptEditorReloadCause.load,
  );

  /// Copy this state as loaded from the open project: its [title], [text] and [document], the
  /// version being previewed if any ([previewedVersionId] null when none is), and the display
  /// preferences read, with the reload epoch moved and the cause [OcptEditorReloadCause.load].
  OcptEditorState copyToLoaded({
    required String title,
    required OcptEditorMode mode,
    required String? previewedVersionId,
    required String text,
    required FountainDocument document,
    required OcptPageSetup pageSetup,
    required bool isPageSimulationEnabled,
    required bool areStyledSceneNumbersVisible,
    required OcptPageZoom styledPageZoom,
    required bool isSpellCheckVisible,
    required OcptScreenplayLanguage? screenplayLanguage,
    required double leftDockFraction,
    required double rightDockFraction,
    required OcptEditorRightDockTab? rightDockTab,
    required bool forceRightDockTabValue,
    required OcptEditorRightDockTab? autoClosedRightDockTab,
    required bool forceAutoClosedRightDockTabValue,
  }) => copyWith(
    isLoading: false,
    title: title,
    mode: mode,
    previewedVersionId: previewedVersionId,
    forcePreviewedVersionIdValue: previewedVersionId == null,
    text: text,
    baseText: text,
    document: document,
    pageSetup: pageSetup,
    isPageSimulationEnabled: isPageSimulationEnabled,
    areStyledSceneNumbersVisible: areStyledSceneNumbersVisible,
    styledPageZoom: styledPageZoom,
    isSpellCheckVisible: isSpellCheckVisible,
    screenplayLanguage: screenplayLanguage,
    forceScreenplayLanguageValue: screenplayLanguage == null,
    leftDockFraction: leftDockFraction,
    rightDockFraction: rightDockFraction,
    rightDockTab: rightDockTab,
    forceRightDockTabValue: forceRightDockTabValue,
    autoClosedRightDockTab: autoClosedRightDockTab,
    forceAutoClosedRightDockTabValue: forceAutoClosedRightDockTabValue,
    reloadEpoch: reloadEpoch + 1,
    reloadCause: OcptEditorReloadCause.load,
  );

  /// Copy this state with the [text] the user just typed, which makes it dirty.
  OcptEditorState copyWithTypedText({required String text}) => copyWith(text: text, isDirty: true);

  /// Copy this state with the [document] parsed from the current text.
  OcptEditorState copyWithParsedDocument({required FountainDocument document}) =>
      copyWith(document: document);

  /// Copy this state with a save under way.
  OcptEditorState copyWithSaving() => copyWith(isSaving: true);

  /// Copy this state with the save done at [lastSavedAt], [isDirty] telling whether the text moved
  /// on meanwhile.
  OcptEditorState copyWithSaved({
    required bool isDirty,
    required DateTime lastSavedAt,
    required String baseText,
  }) => copyWith(isSaving: false, isDirty: isDirty, lastSavedAt: lastSavedAt, baseText: baseText);

  /// Copy this state with the save ended on an error.
  OcptEditorState copyWithSaveFailed() => copyWith(isSaving: false, hasSaveError: true);

  /// Copy this state with the save error dismissed.
  OcptEditorState copyWithSaveErrorDismissed() => copyWith(hasSaveError: false);

  /// Copy this state with the caret on [currentLine].
  OcptEditorState copyWithCurrentLine({required int currentLine}) =>
      copyWith(currentLine: currentLine);

  /// Copy this state with a jump request for the editing surface to move the caret to
  /// [charOffset], which moves the selection epoch.
  ///
  /// The request is given the id after the last one made, so two requests for the same offset still
  /// differ and the page applies both: [jumpRequest] is never cleared once set, so the state itself
  /// is the counter.
  OcptEditorState copyWithSceneJumpRequested({required int charOffset}) => copyWith(
    jumpRequest: OcptEditorJumpRequest(charOffset: charOffset, id: (jumpRequest?.id ?? -1) + 1),
    selectionEpoch: selectionEpoch + 1,
  );

  /// Copy this state with the scene panel shown or hidden.
  OcptEditorState copyWithScenePanelVisibility({required bool isScenePanelVisible}) =>
      copyWith(isScenePanelVisible: isScenePanelVisible);

  /// Copy this state with the right dock showing [tab], or closed when [isClosing]; the tab is
  /// remembered and the tab the dock was auto-closed from is forgotten.
  OcptEditorState copyWithRightDockTabSelected({
    required OcptEditorRightDockTab tab,
    bool isClosing = false,
  }) => copyWith(
    rightDockTab: isClosing ? null : tab,
    forceRightDockTabValue: isClosing,
    lastRightDockTab: tab,
    forceAutoClosedRightDockTabValue: true,
  );

  /// Copy this state with the right dock closed, and the tab it was auto-closed from forgotten.
  OcptEditorState copyWithRightDockClosed() =>
      copyWith(forceRightDockTabValue: true, forceAutoClosedRightDockTabValue: true);

  /// Copy this state knowing whether the window is at a compact width, [isCompactLayout].
  OcptEditorState copyWithCompactLayout({required bool isCompactLayout}) =>
      copyWith(isCompactLayout: isCompactLayout);

  /// Copy this state with the right dock closed for want of width, remembering [tab] as the one to
  /// reopen on; the last tab selected is left as it was.
  OcptEditorState copyWithRightDockHiddenByWidth({required OcptEditorRightDockTab tab}) =>
      copyWith(forceRightDockTabValue: true, autoClosedRightDockTab: tab);

  /// Copy this state with the right dock reopened on [tab] now that there is width again, and the
  /// tab it was auto-closed from forgotten.
  OcptEditorState copyWithRightDockRestoredByWidth({required OcptEditorRightDockTab tab}) =>
      copyWith(rightDockTab: tab, forceAutoClosedRightDockTabValue: true);

  /// Copy this state with the right dock reopened on [rightDockTab], and the tab it was
  /// auto-closed from forgotten.
  OcptEditorState copyWithRightDockReopened({required OcptEditorRightDockTab? rightDockTab}) =>
      copyWith(rightDockTab: rightDockTab, forceAutoClosedRightDockTabValue: true);

  /// Copy this state with the docks' widths set to [leftDockFraction] and [rightDockFraction].
  OcptEditorState copyWithDockFractions({
    required double? leftDockFraction,
    required double? rightDockFraction,
  }) => copyWith(leftDockFraction: leftDockFraction, rightDockFraction: rightDockFraction);

  /// Copy this state switched to [mode], with the right dock moved as that switch requires.
  OcptEditorState copyWithMode({
    required OcptEditorMode mode,
    required OcptEditorRightDockTab? rightDockTab,
    required bool forceRightDockTabValue,
    required OcptEditorRightDockTab? autoClosedRightDockTab,
    required bool forceAutoClosedRightDockTabValue,
  }) => copyWith(
    mode: mode,
    rightDockTab: rightDockTab,
    forceRightDockTabValue: forceRightDockTabValue,
    autoClosedRightDockTab: autoClosedRightDockTab,
    forceAutoClosedRightDockTabValue: forceAutoClosedRightDockTabValue,
  );

  /// Copy this state with the page simulation switched on or off.
  OcptEditorState copyWithPageSimulation({required bool isPageSimulationEnabled}) =>
      copyWith(isPageSimulationEnabled: isPageSimulationEnabled);

  /// Copy this state with the styled scene numbers shown or hidden.
  OcptEditorState copyWithStyledSceneNumbers({required bool areStyledSceneNumbersVisible}) =>
      copyWith(areStyledSceneNumbersVisible: areStyledSceneNumbersVisible);

  /// Copy this state with the page zoom moved to [styledPageZoom].
  OcptEditorState copyWithPageZoom({required OcptPageZoom styledPageZoom}) =>
      copyWith(styledPageZoom: styledPageZoom);

  /// Copy this state with the factor the "fit to width" mode resolves to measured as [factor].
  OcptEditorState copyWithMeasuredFitPageZoomFactor({required double factor}) =>
      copyWith(measuredFitPageZoomFactor: factor);

  /// Copy this state with the spell-check underlines shown or hidden.
  OcptEditorState copyWithSpellCheckVisibility({required bool isSpellCheckVisible}) =>
      copyWith(isSpellCheckVisible: isSpellCheckVisible);

  /// Copy this state with the [pageSetup] replaced, which moves the reload epoch with the cause
  /// [OcptEditorReloadCause.pageSetup].
  OcptEditorState copyWithPageSetup({required OcptPageSetup pageSetup}) => copyWith(
    pageSetup: pageSetup,
    reloadEpoch: reloadEpoch + 1,
    reloadCause: OcptEditorReloadCause.pageSetup,
  );

  /// Copy this state with the page setup moved to [pageFormat], which moves the reload epoch with
  /// the cause [OcptEditorReloadCause.pageSetup].
  OcptEditorState copyWithPageFormat({required OcptPageFormat pageFormat}) => copyWith(
    pageSetup: pageSetup.copyWith(format: pageFormat),
    reloadEpoch: reloadEpoch + 1,
    reloadCause: OcptEditorReloadCause.pageSetup,
  );

  /// Copy this state with the project's [screenplayLanguage], null when it is unset.
  OcptEditorState copyWithScreenplayLanguage({
    required OcptScreenplayLanguage? screenplayLanguage,
  }) => copyWith(
    screenplayLanguage: screenplayLanguage,
    forceScreenplayLanguageValue: screenplayLanguage == null,
  );

  /// Copy this state with the [text] an import just wrote: clean, with the caret back on the first
  /// line.
  OcptEditorState copyWithImportedText({required String text}) =>
      copyWith(text: text, baseText: text, isDirty: false, currentLine: 0);

  /// Copy this state with the [text] another replica's changes brought: clean, as the project
  /// stores it, with the caret line left where it was and the surfaces told to reload the text.
  OcptEditorState copyWithStoredText({required String text}) => copyWith(
    text: text,
    baseText: text,
    isDirty: false,
    reloadEpoch: reloadEpoch + 1,
    reloadCause: OcptEditorReloadCause.storedText,
  );

  /// Copy this state with the [text] a title-page change just wrote.
  OcptEditorState copyWithTitlePageText({required String text}) => copyWith(text: text);

  /// Copy this state with the surfaces told to reload the text, through the reload epoch and the
  /// cause [OcptEditorReloadCause.textReplaced].
  OcptEditorState copyWithTextReplaced() =>
      copyWith(reloadEpoch: reloadEpoch + 1, reloadCause: OcptEditorReloadCause.textReplaced);

  /// Get the prospective form of [isPreviewTabAvailable]: whether the preview tab would exist in
  /// [mode], with [isReadOnly] telling whether a project version is being previewed.
  static bool isPreviewTabAvailableFor({required OcptEditorMode mode, required bool isReadOnly}) =>
      mode == OcptEditorMode.raw && !isReadOnly;

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [
    ...super.props,
    isLoading,
    title,
    text,
    baseText,
    document,
    isDirty,
    isSaving,
    lastSavedAt,
    hasSaveError,
    currentLine,
    isScenePanelVisible,
    isCompactLayout,
    rightDockTab,
    lastRightDockTab,
    autoClosedRightDockTab,
    leftDockFraction,
    rightDockFraction,
    mode,
    pageSetup,
    isPageSimulationEnabled,
    areStyledSceneNumbersVisible,
    styledPageZoom,
    measuredFitPageZoomFactor,
    isSpellCheckVisible,
    screenplayLanguage,
    jumpRequest,
    reloadEpoch,
    selectionEpoch,
    reloadCause,
  ];
}
