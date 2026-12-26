// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_episode.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_drawer_side.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_sheet_detent.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock_layout_controller.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_docks_row.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_keyboard_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_shell_toolbar.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_popup_sheet.dart';

/// The persistent application chrome around a production mode's own content: a toolbar, an
/// optional full-width [OcptWorkspaceShell.banner] under it, an optional pair of resizable side
/// docks around a centre area, and an optional status bar.
///
/// A mode contributes its own [OcptWorkspaceShell.toolbarActions]/
/// [OcptWorkspaceShell.overflowEntries] (mode-specific controls) and its
/// [OcptWorkspaceShell.leftPanel]/[OcptWorkspaceShell.centre]/[OcptWorkspaceShell.rightPanel]/
/// [OcptWorkspaceShell.statusBar] content; this widget only assembles the layout and the
/// dock-resizing mechanics shared by every mode.
///
/// The controls every mode ends its toolbar with are built here rather than handed in, so their
/// order is the shell's guarantee and no mode can break it: the `modeLabel`, the `Export` control
/// (`onExportRequested`), the dock toggles (`onToggleLeftDock`/`onToggleRightDock`), the save
/// control (`onSave`), the project settings action (`onProjectSettingsRequested`), then the `Help`
/// action (`onHelpRequested`) — each rendered only when the mode wired it, so a mode with nothing
/// to print, no dock, nothing to save, nothing to open there, or no help panel of its own simply
/// shows fewer of them. On a phone ([ocptIsPhoneWidth]) the export, settings and help controls fold
/// out of the toolbar into its `⋮` overflow instead, where the band has room for them. Below
/// [ocptCompactWidthBreakpoint] the title and mode label are dropped from the toolbar entirely
/// instead — both would be cropped noise at that width — and the episode control's single-episode
/// `Add an episode…` button is withheld the same way (the multi-episode selector, and its own
/// phone-width icon-only reduction, are unaffected).
///
/// The episode control sits at the *other* end of the toolbar, right after the title and its
/// dirty marker / `Read only` pill, since it qualifies *which content* is on screen — exactly what
/// the title says too. It is built here from `episodes`/`selectedEpisodeId`/`onEpisodeSelected`
/// rather than handed in as a widget, for the same reason the `Export` control is: so the gesture
/// can't drift from one mode to the next. Its last entry, `Manage episodes…`, reuses
/// `onProjectSettingsRequested` rather than a selector-specific callback — it leads to the very
/// same destination, and reusing it means the entry is withheld automatically while a project
/// version is being previewed, exactly like the toolbar's own settings action.
///
/// That one slot holds the selector for a project with several episodes, and
/// `onAddEpisodeRequested`'s `Add an episode…` button for a project that has a single one — the two
/// are never both drawn, and a mode wiring neither shows nothing at all there.
///
/// This widget knows nothing about any specific mode (the screenplay editor included) beyond the
/// moved `OcptWorkspaceDock`/`OcptWorkspaceDockDivider`/[OcptWorkspaceDockLayoutController]
/// primitives.
///
/// The docks row reuses the drag-doesn't-rebuild-the-centre pattern the screenplay editor
/// pioneered: `leftPanel`, `centre` and `rightPanel` are built once by the caller and handed in as
/// fixed widget instances, then referenced unchanged from inside the [ListenableBuilder] that
/// listens to `dockLayoutController`. A divider drag only ever calls
/// [OcptWorkspaceDockLayoutController.setLeftFraction]/`setRightFraction`, which notifies that
/// builder alone; since it references the very same widget instances on every rebuild, Flutter's
/// `Element.update` short-circuits on their identity and only re-lays-out the resolved widths —
/// the content underneath never rebuilds mid-drag.
///
/// Below [ocptCompactWidthBreakpoint] the two side docks no longer fit as persistent columns beside
/// the centre floor, so the row reduces to edge drawers: the centre fills the width and an open
/// panel slides over it, summoned by the same toolbar dock toggles (see `OcptWorkspaceDocksRow`).
/// This is a pure width reduction — the widget stays presentational and reads no platform.
///
/// On a phone a left drawer covers the whole centre, so the left panel is wrapped in an
/// `OcptWorkspaceDrawerScope` there, through which a choice made in it closes the drawer. A mode
/// whose list is its home screen ([isLeftPanelFirst]) has that drawer open while its centre is
/// empty ([isCentreEmpty]).
///
/// On a phone the right panel is a sheet at the bottom (`OcptWorkspacePhoneSheet`), at half of the
/// row when the mode opens it, as a selection does, and over all of it when the toolbar does (its
/// dock toggle, or the help that opens in the dock). While the keyboard is up there
/// ([OcptWorkspaceKeyboardScope]), the status bar is left out.
///
/// Below [ocptCompactWidthBreakpoint] the system back closes what is open before it leaves the
/// page: the right panel, then the left one. On a phone with [isLeftPanelFirst], the list is the
/// last level: back returns to it from the centre, and leaves from it. The toolbar's own back
/// button always leaves.
///
/// This is otherwise a **stateless slot widget with respect to a mode's own content**, exactly as
/// the rest of the app relies on it being: it holds no opinion about what a mode shows, only about
/// how its own chrome is laid out. The one piece of local state it keeps — which side drawer, if
/// any, is open at a compact width — is chrome too, not content: a mode's `isLeftDockOpen`/
/// `isRightDockOpen` flags keep driving the desktop side-by-side docks exactly as before, and the
/// compact reduction below is a presentation choice this widget makes entirely on its own (see
/// [_OcptWorkspaceShellState._compactDrawer]'s own doc comment). At a compact width it also turns
/// off, through the mode's by-width callbacks when it gives them and its toggle otherwise, a flag
/// no drawer shows, and turns it back on once the layout is wide again (see
/// [_OcptWorkspaceShellState._syncDockFlags]). That is the only reason this is a
/// [StatefulWidget] rather than the [StatelessWidget] it otherwise reads as.
class OcptWorkspaceShell extends StatefulWidget {
  /// The open project's name, shown in the toolbar.
  final String title;

  /// Whether there are unsaved changes, shown as a dot next to the title.
  final bool isDirty;

  /// Whether what the mode shows is a project version being previewed read-only.
  ///
  /// The shell's own answer to it is deliberately minimal — the toolbar shows the `Read only` pill
  /// in place of the unsaved-changes dot, since a preview has nothing to save — and every editing
  /// affordance beyond that is each mode's own to withhold: only the mode knows what its
  /// affordances are. The band naming the previewed version is handed in through [banner].
  final bool isReadOnly;

  /// The back action; the mode decides what flushing it implies.
  final VoidCallback onBack;

  /// The project's episodes, in their own order, or empty for a project that hasn't loaded any yet
  /// — a single-episode project included, [episodes] then holding that one episode too, exactly as
  /// [onEpisodeSelected] is what actually withholds the selector for it.
  final List<OcptEpisode> episodes;

  /// The id of the episode currently selected among [episodes], or null while none is.
  final String? selectedEpisodeId;

  /// Called when the toolbar's episode selector picks a different episode, or null when the mode
  /// withholds the selector outright — no control is rendered at all then, rather than a disabled
  /// one, even when [episodes] holds more than one. This is the schedule mode's own case: it reads
  /// every episode at once, so a selector would either do nothing or lie about what it shows.
  final ValueChanged<String>? onEpisodeSelected;

  /// Called when the toolbar's `Add an episode…` button is clicked, or null when the mode withholds
  /// it — which every mode but the screenplay one does.
  ///
  /// This button takes the episode selector's own place while the project holds a single episode,
  /// and is the only thing naming an episode on such a project: nothing else would ever say a
  /// project *can* hold several, the settings page's `Episodes` card being reachable only by
  /// someone already looking for it. It is the screenplay mode's alone because that is where an
  /// episode is written — a `screenplays` row *is* one — and because one such button in the whole
  /// app is what makes it a discovery rather than a recurring offer.
  ///
  /// A mode must withhold it while a project version is being previewed, exactly like
  /// [onProjectSettingsRequested], which is where it leads. Below [ocptCompactWidthBreakpoint] the
  /// shell withholds it on its own, regardless of this callback: there is no room for a discovery
  /// affordance at that width, and the episode selector — the button's only alternative in that
  /// slot — is unaffected.
  final VoidCallback? onAddEpisodeRequested;

  /// The active mode's own toolbar controls, right-aligned before the overflow menu.
  final List<Widget> toolbarActions;

  /// The active mode's name, shown muted in the toolbar between the mode's own [toolbarActions]
  /// and the chrome the shell builds itself, or null to show no label.
  final String? modeLabel;

  /// Called when the toolbar's `Export` control is clicked, or null when the mode prints nothing —
  /// no control is rendered at all then, rather than a disabled one.
  ///
  /// Carries the control's own screen `Rect` at the moment it was tapped — null from the phone
  /// overflow menu, where no control's own bounds are meaningful — which a mode threads down to
  /// whichever export it ends up dispatching, for `Share.shareXFiles`' iPad/Mac popover anchor
  /// (`OcptExportManager` sees no `BuildContext` to resolve one itself).
  final ValueSetter<Rect?>? onExportRequested;

  /// The `⋮` overflow menu's entries. An empty list renders no `⋮` button at all.
  final List<PopupMenuEntry<void>> overflowEntries;

  /// Whether the left dock is open, driving its toolbar toggle's selected state.
  ///
  /// Below [ocptCompactWidthBreakpoint], which drawer (if any) is visible is this shell's own local
  /// state, since both drawers start closed there regardless of this flag, but for the list of a
  /// list-first mode on a phone ([isLeftPanelFirst]): a flag that is on with
  /// no drawer showing is turned off through [onLeftDockHiddenByWidth] (or [onToggleLeftDock] when
  /// that is null), and turned back on through [onLeftDockRestoredByWidth] (or the toggle) once the
  /// layout is wide again (see the class doc comment).
  final bool isLeftDockOpen;

  /// Called when the toolbar's left dock toggle is clicked, or null when the mode has no left dock
  /// to toggle — no toggle is rendered at all then.
  ///
  /// Below [ocptCompactWidthBreakpoint], the toolbar's toggle drives this shell's own local drawer
  /// state instead (see the class doc comment), which calls this to keep the flag in step: when a
  /// drawer opens or closes. The shell's own turning of a flag off that no drawer shows, and back
  /// on once the layout is wide again, goes through [onLeftDockHiddenByWidth] and
  /// [onLeftDockRestoredByWidth] when they are given, and through this callback otherwise.
  final VoidCallback? onToggleLeftDock;

  /// Whether the right dock is open, driving its toolbar toggle's selected state.
  ///
  /// See [isLeftDockOpen]'s own doc comment, which holds for this flag too.
  final bool isRightDockOpen;

  /// Called when the toolbar's right dock toggle is clicked, or null when the mode has no right
  /// dock to toggle — no toggle is rendered at all then.
  ///
  /// See [onToggleLeftDock]'s own doc comment, which holds for this callback too.
  final VoidCallback? onToggleRightDock;

  /// Called when the shell hides the left dock because its width left no room for a drawer, or null
  /// to use [onToggleLeftDock] for it.
  ///
  /// A mode whose toggle is an explicit close that forgets what the dock showed (a tab it would
  /// reopen on, say) answers here with a close that keeps that memory.
  final VoidCallback? onLeftDockHiddenByWidth;

  /// Called when the shell gives the left dock back because the layout is wide again, or null to
  /// use [onToggleLeftDock] for it.
  ///
  /// The mode may leave the dock closed, when what it showed cannot be shown now: the shell then
  /// owes nothing more for that side.
  final VoidCallback? onLeftDockRestoredByWidth;

  /// Called when the shell hides the right dock because its width left no room for a drawer, or
  /// null to use [onToggleRightDock] for it. See [onLeftDockHiddenByWidth].
  final VoidCallback? onRightDockHiddenByWidth;

  /// Called when the shell gives the right dock back because the layout is wide again, or null to
  /// use [onToggleRightDock] for it. See [onLeftDockRestoredByWidth].
  final VoidCallback? onRightDockRestoredByWidth;

  /// Called when the toolbar's save action is clicked, or null when the mode has nothing to save —
  /// no save control is rendered at all then.
  final VoidCallback? onSave;

  /// Whether a save is in flight: the save control then shows a spinner in place of its button.
  final bool isSaving;

  /// Called when the toolbar's project settings action is clicked, or null when the mode withholds
  /// it — no control is rendered at all then, rather than a disabled one. A mode withholds it while
  /// a project version is being previewed, the same idiom every other affordance that writes
  /// follows (see `OcptOpenProjectModel.isReadOnly`).
  final VoidCallback? onProjectSettingsRequested;

  /// Called when the toolbar's `Help` action is clicked, or null when the mode has no help panel to
  /// open — no control is rendered at all then, rather than a disabled one.
  ///
  /// Unlike [onProjectSettingsRequested], this one is never withheld under a version preview: a
  /// help panel only reads, it never writes, so there is nothing about it a preview needs to
  /// protect. Only the budget mode wires it in today (`docs/architecture/budget.md`), opening its
  /// own right dock on its `Help` tab rather than a dialog.
  final VoidCallback? onHelpRequested;

  /// The full-width band shown between the toolbar and the docks row, or null when there is
  /// nothing to announce.
  ///
  /// `OcptWorkspaceReadOnlyBanner` is what fills it today, and the slot is deliberately a plain
  /// widget rather than that type: the shell announces whatever the mode hands it, and doesn't have
  /// to learn about project versions to lay a band out.
  final Widget? banner;

  /// The left dock's content, or null when the mode has no left dock (no divider is shown either).
  final Widget? leftPanel;

  /// The right dock's content, or null when the mode has no right dock.
  final Widget? rightPanel;

  /// The mode's own main area.
  final Widget centre;

  /// Whether the left panel is the mode's home screen on a phone.
  final bool isLeftPanelFirst;

  /// Whether the centre has nothing to show.
  final bool isCentreEmpty;

  /// The status band shown under the docks row, or null for no status band.
  final Widget? statusBar;

  /// The live dock fractions while a divider is being dragged, or null when the mode has no dock
  /// at all (in which case [leftPanel] and [rightPanel] must both be null too).
  final OcptWorkspaceDockLayoutController? dockLayoutController;

  /// Called once a drag gesture ends, reporting whichever side's fraction just changed. Only one
  /// of the record's fields is non-null per call, mirroring how the screenplay editor's own
  /// `OcptEditorDockFractionsChangedEvent` is shaped.
  final ValueChanged<({double? left, double? right})>? onDockFractionsChanged;

  /// Class constructor
  ///
  /// [dockLayoutController] must be given whenever [leftPanel] or [rightPanel] is, since resolving
  /// their widths needs the live drag fractions.
  const OcptWorkspaceShell({
    super.key,
    required this.title,
    required this.isDirty,
    this.isReadOnly = false,
    required this.onBack,
    this.episodes = const [],
    this.selectedEpisodeId,
    this.onEpisodeSelected,
    this.onAddEpisodeRequested,
    this.toolbarActions = const [],
    this.modeLabel,
    this.onExportRequested,
    this.overflowEntries = const [],
    this.isLeftDockOpen = false,
    this.onToggleLeftDock,
    this.isRightDockOpen = false,
    this.onToggleRightDock,
    this.onLeftDockHiddenByWidth,
    this.onLeftDockRestoredByWidth,
    this.onRightDockHiddenByWidth,
    this.onRightDockRestoredByWidth,
    this.onSave,
    this.isSaving = false,
    this.onProjectSettingsRequested,
    this.onHelpRequested,
    this.banner,
    this.leftPanel,
    this.rightPanel,
    required this.centre,
    this.isLeftPanelFirst = false,
    this.isCentreEmpty = false,
    this.statusBar,
    this.dockLayoutController,
    this.onDockFractionsChanged,
  }) : assert(
         (leftPanel == null && rightPanel == null) || dockLayoutController != null,
         "dockLayoutController must be given when leftPanel or rightPanel is",
       );

  /// Create the [_OcptWorkspaceShellState] holding the state of the workspace shell.
  @override
  State<OcptWorkspaceShell> createState() => _OcptWorkspaceShellState();
}

/// State of [OcptWorkspaceShell]: tracks which compact drawer, if any, is open, and keeps the
/// mode's dock flags in step with it.
class _OcptWorkspaceShellState extends State<OcptWorkspaceShell> {
  /// Which side drawer, if any, is open below [ocptCompactWidthBreakpoint].
  ///
  /// This is the shell's own **chrome** state, not a mode's content: above the breakpoint the
  /// side-by-side docks keep reading [OcptWorkspaceShell.isLeftDockOpen]/
  /// [OcptWorkspaceShell.isRightDockOpen] exactly as before, and this field is simply unused. Below
  /// it, honouring those mode-owned flags for visibility would mean a mode that defaults to open
  /// (most do) covers the whole centre with a drawer the moment it mounts on a phone — so
  /// visibility is driven from here instead, starting closed regardless of what the mode's own
  /// flags say, but for the list of a list-first mode on a phone (see [_uncoverList]). A fresh mode
  /// mount (a mode switch, an episode switch) creates a fresh [State] and so a fresh `none`, which
  /// is what "starts closed" means in practice — there is no reset to write by hand.
  OcptWorkspaceDrawerSide _compactDrawer = OcptWorkspaceDrawerSide.none;

  /// The key of the right panel, wherever the width puts it.
  final GlobalKey _rightPanelKey = GlobalKey(debugLabel: 'workspaceRightPanel');

  /// The sides whose dock flag the shell turned off because no drawer showed them at a compact
  /// width, and which it turns back on once the layout is wide again.
  ///
  /// A mode that defaults a dock to open (most do) would otherwise be left with a flag on and a
  /// drawer shut: its own next opening of that dock changes nothing, so nothing shows. A side
  /// leaves this set when it is restored, or when a false→true transition of its flag is seen — a
  /// mode or the user opened it, so what follows is theirs.
  final Set<OcptWorkspaceDrawerSide> _sidesToRestore = {};

  /// Whether the last layout was at a compact width, read by [didUpdateWidget] and, after the
  /// frame, by [_syncDockFlags].
  bool _isCompactLayout = false;

  /// Whether the last layout was at a phone width.
  bool _isPhoneLayout = false;

  /// Whether a [_syncDockFlags] call is already scheduled for the end of the frame.
  bool _isDockSyncScheduled = false;

  /// Whether the list still has to be shown at the end of the frame (see [_showOwedList]).
  bool _isListOwed = false;

  /// The height the phone sheet of the right panel rests at, chosen as it opens.
  OcptWorkspaceSheetDetent _sheetDetent = OcptWorkspaceSheetDetent.half;

  /// Whether the dock the mode is about to open was asked for from the toolbar, and so opens whole.
  bool _isFullSheetOwed = false;

  /// Tell whether the left panel is the home screen of the mode in the last layout.
  bool get _isListHome =>
      _isPhoneLayout && widget.isLeftPanelFirst && widget.onToggleLeftDock != null;

  /// Tell whether the system back has a level of the compact layout to act on.
  bool get _takesSystemBack => switch (_compactDrawer) {
    OcptWorkspaceDrawerSide.none => _isListHome,
    OcptWorkspaceDrawerSide.left => !_isListHome,
    OcptWorkspaceDrawerSide.right => true,
  };

  /// Open or close the compact drawer of a side when its dock opens or closes programmatically.
  @override
  void didUpdateWidget(OcptWorkspaceShell oldWidget) {
    super.didUpdateWidget(oldWidget);

    // A dock opened from now on is the mode's or the user's own doing: forget any restoring owed.
    // The shell's own restoring flips a flag on too, which is harmless: [_syncDockFlags] forgets
    // the side before it calls the mode.
    if (!oldWidget.isLeftDockOpen && widget.isLeftDockOpen) {
      _sidesToRestore.remove(OcptWorkspaceDrawerSide.left);
    }
    if (!oldWidget.isRightDockOpen && widget.isRightDockOpen) {
      _sidesToRestore.remove(OcptWorkspaceDrawerSide.right);
    }

    // A mode opens a dock programmatically as well as by the toolbar's toggle — the budget detail
    // panel opens the right dock the moment a line is created or selected, say. Below the
    // breakpoint that open has to reach [_compactDrawer], the sole driver of drawer visibility
    // there; left unsynced it would be swallowed and the drawer stay shut. Only a false→true
    // transition opens (a flag that merely *starts* on opens nothing — this never runs on the
    // first build — and [_syncDockFlags] turns it off instead, so that the mode's own first opening
    // is such a transition), and a true→false one closes that side when it is the one showing.
    // Assigning a single enum value keeps the drawers mutually exclusive here too.
    // Above the breakpoint an opening is a column and assigns nothing: a later narrowing finds the
    // flag on with no drawer showing, which [_syncDockFlags] hides and restores like any other.
    // No `setState` is needed, the rebuild that follows `didUpdateWidget` reads the field as it
    // now stands.
    if (_isCompactLayout && !oldWidget.isLeftDockOpen && widget.isLeftDockOpen) {
      _compactDrawer = OcptWorkspaceDrawerSide.left;
    } else if (oldWidget.isLeftDockOpen &&
        !widget.isLeftDockOpen &&
        _compactDrawer == OcptWorkspaceDrawerSide.left) {
      _compactDrawer = OcptWorkspaceDrawerSide.none;
    }

    if (_isCompactLayout && !oldWidget.isRightDockOpen && widget.isRightDockOpen) {
      // A dock already showing was opened by the toolbar, which chose its height itself.
      if (_compactDrawer != OcptWorkspaceDrawerSide.right) {
        _sheetDetent = _isFullSheetOwed
            ? OcptWorkspaceSheetDetent.full
            : OcptWorkspaceSheetDetent.half;
      }
      _isFullSheetOwed = false;
      _compactDrawer = OcptWorkspaceDrawerSide.right;
    } else if (oldWidget.isRightDockOpen &&
        !widget.isRightDockOpen &&
        _compactDrawer == OcptWorkspaceDrawerSide.right) {
      _compactDrawer = OcptWorkspaceDrawerSide.none;
      _uncoverList();
    }

    // A list-first mode shows its list when the centre empties, and leaves it when the centre gets
    // something to show by another way than a choice in the list. An open right drawer stays: the
    // list shows once it closes.
    if (_isListHome && oldWidget.isCentreEmpty != widget.isCentreEmpty) {
      if (widget.isCentreEmpty) {
        if (_compactDrawer != OcptWorkspaceDrawerSide.right) {
          _owe();
        }
      } else {
        _isListOwed = false;
        if (_compactDrawer == OcptWorkspaceDrawerSide.left) {
          _compactDrawer = OcptWorkspaceDrawerSide.none;
        }
      }
    }
  }

  /// Build the workspace shell as a [LayoutBuilder].
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // On a phone the toolbar has no room for its secondary actions beside the mode's own, so the
      // export, project-settings and help controls fold from their toolbar slots into the `⋮`
      // overflow instead (see [OcptWorkspaceShellToolbar]). Above a phone they stay toolbar
      // controls, exactly as before.
      final isPhone = ocptIsPhoneWidth(constraints.maxWidth);
      // Below this width the title, the mode label and the single-episode `Add an episode…`
      // button are dropped from the toolbar entirely, and the docks row reduces to drawers (see
      // [OcptWorkspaceDocksRow]).
      final isCompact = ocptIsCompactWidth(constraints.maxWidth);
      _isCompactLayout = isCompact;
      final isKeyboardUp = OcptWorkspaceKeyboardScope.isOpenOf(context);
      final isEnteringPhone = isPhone && !_isPhoneLayout;
      _isPhoneLayout = isPhone;
      // A drawer is a compact presentation: once wide, the docks are columns and none is left
      // open, so that narrowing again finds the flags on with no drawer showing.
      if (!isCompact) {
        _compactDrawer = OcptWorkspaceDrawerSide.none;
      }
      // Set here rather than after the frame, so that the very first one already shows the list.
      if (isEnteringPhone) {
        _uncoverList();
      }
      _scheduleDockSync();

      final column = Column(
        children: [
          OcptWorkspaceShellToolbar(
            shell: widget,
            isPhone: isPhone,
            isCompact: isCompact,
            isLeftDockToggledOn: isCompact
                ? _compactDrawer == OcptWorkspaceDrawerSide.left
                : widget.isLeftDockOpen,
            isRightDockToggledOn: isCompact
                ? _compactDrawer == OcptWorkspaceDrawerSide.right
                : widget.isRightDockOpen,
            onLeftDockToggled: widget.onToggleLeftDock == null
                ? null
                : isCompact
                ? () => _toggleCompactDrawer(OcptWorkspaceDrawerSide.left)
                : widget.onToggleLeftDock,
            onRightDockToggled: widget.onToggleRightDock == null
                ? null
                : isCompact
                ? () => _toggleCompactDrawer(OcptWorkspaceDrawerSide.right)
                : widget.onToggleRightDock,
            onHelpRequested: widget.onHelpRequested == null
                ? null
                : isPhone
                ? _requestHelpInSheet
                : widget.onHelpRequested,
          ),
          if (widget.banner != null) widget.banner!,
          Expanded(
            child: OcptWorkspaceDocksRow(
              shell: widget,
              isCompact: isCompact,
              compactDrawer: _compactDrawer,
              rightPanelKey: _rightPanelKey,
              onCompactDrawerClosed: _closeCompactDrawer,
              onEntryPicked: _onEntryPicked,
              sheetDetent: _sheetDetent,
              onSheetDetentChanged: (detent) => setState(() => _sheetDetent = detent),
            ),
          ),
          if (widget.statusBar != null && !(isPhone && isKeyboardUp)) widget.statusBar!,
        ],
      );

      return PopScope(
        canPop: !isCompact || !_takesSystemBack,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && isCompact) {
            _onSystemBack();
          }
        },
        child: column,
      );
    },
  );

  /// Close the open drawer, or show the list of a list-first mode when none is open.
  ///
  /// The list itself is left alone: back leaves the page from it. Nothing is done either when the
  /// pop was refused by another widget of the page and the shell has no level of its own.
  void _onSystemBack() {
    // A sheet over the page takes the back first, and closes itself.
    if (!_takesSystemBack || OcptPopupSheet.isOverlayOpen) {
      return;
    }

    if (_compactDrawer == OcptWorkspaceDrawerSide.none) {
      _toggleCompactDrawer(OcptWorkspaceDrawerSide.left);
    } else {
      _closeCompactDrawer();
    }
  }

  /// Ask the mode for its help, whose dock opens over the whole row, or grows to it when it is
  /// already showing.
  void _requestHelpInSheet() {
    if (_compactDrawer == OcptWorkspaceDrawerSide.right) {
      setState(() => _sheetDetent = OcptWorkspaceSheetDetent.full);
    } else {
      _isFullSheetOwed = true;
    }
    widget.onHelpRequested?.call();
  }

  /// Show the list of a list-first mode when no drawer is open over an empty centre, which would
  /// otherwise be all there is to see.
  ///
  /// The drawer is set at once, so that the frame being built already shows the list, and the dock
  /// flag of the mode follows after the frame.
  void _uncoverList() {
    if (_isListHome && widget.isCentreEmpty && _compactDrawer == OcptWorkspaceDrawerSide.none) {
      _compactDrawer = OcptWorkspaceDrawerSide.left;
      _owe();
    }
  }

  /// Ask for the list to be shown once the frame is built.
  void _owe() {
    if (_isListOwed) {
      return;
    }

    _isListOwed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _showOwedList());
  }

  /// Show the list a list-first mode is owed, turning its dock flag on when it is off.
  void _showOwedList() {
    if (!mounted || !_isListOwed) {
      return;
    }

    _isListOwed = false;
    if (!_isListHome) {
      return;
    }

    if (_compactDrawer != OcptWorkspaceDrawerSide.left) {
      _toggleCompactDrawer(OcptWorkspaceDrawerSide.left);
    } else if (!widget.isLeftDockOpen) {
      widget.onToggleLeftDock?.call();
    }
  }

  /// Close the phone drawer of the left panel after a choice made in it.
  ///
  /// The dock is hidden for want of room, not closed by the user: it comes back as a column once
  /// the layout is wide again.
  void _onEntryPicked() {
    if (_compactDrawer != OcptWorkspaceDrawerSide.left) {
      return;
    }

    setState(() => _compactDrawer = OcptWorkspaceDrawerSide.none);
    if (widget.isLeftDockOpen) {
      _sidesToRestore.add(OcptWorkspaceDrawerSide.left);
      _dockHiddenByWidth(OcptWorkspaceDrawerSide.left)?.call();
    }
  }

  /// Tell whether the dock flag of [side] is on.
  bool _isDockOpen(OcptWorkspaceDrawerSide side) =>
      side == OcptWorkspaceDrawerSide.left ? widget.isLeftDockOpen : widget.isRightDockOpen;

  /// Get the callback toggling the dock flag of [side], or null when the mode has no such dock.
  VoidCallback? _dockToggle(OcptWorkspaceDrawerSide side) =>
      side == OcptWorkspaceDrawerSide.left ? widget.onToggleLeftDock : widget.onToggleRightDock;

  /// Get the callback hiding the dock of [side] for want of width: the mode's own, or its toggle.
  VoidCallback? _dockHiddenByWidth(OcptWorkspaceDrawerSide side) =>
      side == OcptWorkspaceDrawerSide.left
      ? widget.onLeftDockHiddenByWidth ?? widget.onToggleLeftDock
      : widget.onRightDockHiddenByWidth ?? widget.onToggleRightDock;

  /// Get the callback giving the dock of [side] back once the layout is wide: the mode's own, or
  /// its toggle.
  VoidCallback? _dockRestoredByWidth(OcptWorkspaceDrawerSide side) =>
      side == OcptWorkspaceDrawerSide.left
      ? widget.onLeftDockRestoredByWidth ?? widget.onToggleLeftDock
      : widget.onRightDockRestoredByWidth ?? widget.onToggleRightDock;

  /// Tell whether the dock flags and the drawers are out of step for the layout last built.
  ///
  /// At a compact width, a side whose flag is on while its drawer is not the one showing is stale.
  /// At a wide width, a side turned off by [_syncDockFlags] is still owed its restoring.
  bool _needsDockSync() {
    if (!_isCompactLayout) {
      return _sidesToRestore.isNotEmpty;
    }

    return _staleSides().isNotEmpty;
  }

  /// Get the sides whose flag is on at a compact width with no drawer showing them.
  List<OcptWorkspaceDrawerSide> _staleSides() => [
    for (final side in [OcptWorkspaceDrawerSide.left, OcptWorkspaceDrawerSide.right])
      if (_isDockOpen(side) && _compactDrawer != side && _dockToggle(side) != null) side,
  ];

  /// Schedule one [_syncDockFlags] at the end of the frame when the flags need it.
  ///
  /// A flag is the mode's own state, which cannot be changed while the tree is being built.
  void _scheduleDockSync() {
    if (_isDockSyncScheduled || !_needsDockSync()) {
      return;
    }

    _isDockSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncDockFlags());
  }

  /// Keep the dock flags in step with the drawers.
  ///
  /// At a compact width, a flag on with no drawer showing its side is turned off through the mode's
  /// by-width callback (its toggle when there is none), and the side remembered: the mode's next
  /// opening of that dock is then a change, which [didUpdateWidget] turns into a drawer. Once the
  /// layout is wide again, each remembered side still off is turned back on the same way, so a
  /// window widened (a phone turned to landscape) gets back the column the mode gave it by default.
  /// Everything is read afresh here, as the frame that scheduled this may have changed it.
  void _syncDockFlags() {
    _isDockSyncScheduled = false;
    if (!mounted) {
      return;
    }

    if (_isCompactLayout) {
      for (final side in _staleSides()) {
        _sidesToRestore.add(side);
        _dockHiddenByWidth(side)?.call();
      }

      return;
    }

    for (final side in _sidesToRestore.toList()) {
      _sidesToRestore.remove(side);
      final restore = _dockRestoredByWidth(side);
      if (!_isDockOpen(side) && restore != null) {
        restore();
      }
    }
  }

  /// Open [side], or close it back to [OcptWorkspaceDrawerSide.none] when it is already the open
  /// one — the compact dock toggle's own tap handler. Assigning a single enum value is what keeps
  /// the two drawers mutually exclusive: opening one always replaces whatever the other held.
  ///
  /// A side's drawer only shows once the mode has actually built that side's panel, and a mode
  /// builds a panel gated on its own dock flag — the right dock's tabbed inspector is null until
  /// the dock is opened, say. So opening a side whose mode dock is still closed also fires the
  /// mode's own toggle callback, exactly the tap the desktop dock button makes, to get the panel
  /// built; [didUpdateWidget] then re-syncs [_compactDrawer] to the flag that just flipped (already
  /// this side). Without it the right toggle looked dead on a phone: the drawer had nothing to
  /// show.
  ///
  /// Opening a side over the other closes the other one's dock too, for the same reason.
  ///
  /// Closing the open side closes the mode's dock as well ([_closeCompactDrawer]): a mode that went
  /// on reading its dock as open would see no change the next time it opens that dock (a press on
  /// a shot list row, say), and the drawer would stay shut.
  void _toggleCompactDrawer(OcptWorkspaceDrawerSide side) {
    final isOpening = _compactDrawer != side;
    if (!isOpening) {
      _closeCompactDrawer();

      return;
    }

    final replaced = _compactDrawer;
    setState(() {
      _compactDrawer = side;
      if (side == OcptWorkspaceDrawerSide.right) {
        _sheetDetent = OcptWorkspaceSheetDetent.full;
      }
    });
    // The side the drawer replaces is closed as it would be by its scrim: its dock flag follows,
    // or the mode's next opening of that dock would be a change of nothing. The list of a
    // list-first mode is only covered, not closed: its column comes back on a wide layout.
    if (replaced == OcptWorkspaceDrawerSide.left && widget.isLeftDockOpen) {
      if (_isListHome) {
        _sidesToRestore.add(OcptWorkspaceDrawerSide.left);
        _dockHiddenByWidth(OcptWorkspaceDrawerSide.left)?.call();
      } else {
        widget.onToggleLeftDock?.call();
      }
    } else if (replaced == OcptWorkspaceDrawerSide.right && widget.isRightDockOpen) {
      widget.onToggleRightDock?.call();
    }
    if (side == OcptWorkspaceDrawerSide.left && !widget.isLeftDockOpen) {
      widget.onToggleLeftDock?.call();
    } else if (side == OcptWorkspaceDrawerSide.right && !widget.isRightDockOpen) {
      widget.onToggleRightDock?.call();
    }
  }

  /// Close whichever drawer is open, and the dock of the mode behind it — the scrim's own tap
  /// handler, and the toolbar toggle's when it closes the drawer showing.
  ///
  /// A mode reads its dock flags above the breakpoint and opens a dock by turning its flag on, so
  /// the flag has to follow the drawer: left open, the flag would make the mode's next opening a
  /// change of nothing, and a window widened afterwards would show a dock the user had closed.
  ///
  /// Closing the right drawer of a list-first mode over an empty centre shows the list.
  void _closeCompactDrawer() {
    final side = _compactDrawer;
    setState(() {
      _compactDrawer = OcptWorkspaceDrawerSide.none;
      if (side == OcptWorkspaceDrawerSide.right) {
        _uncoverList();
      }
    });

    if (side == OcptWorkspaceDrawerSide.left && widget.isLeftDockOpen) {
      widget.onToggleLeftDock?.call();
    } else if (side == OcptWorkspaceDrawerSide.right && widget.isRightDockOpen) {
      widget.onToggleRightDock?.call();
    }
  }
}
