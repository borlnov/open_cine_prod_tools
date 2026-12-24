// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_episode.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_responsive.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock_divider.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_dock_layout_controller.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_drawer_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_shell_toolbar.dart';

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
/// moved [OcptWorkspaceDock]/[OcptWorkspaceDockDivider]/[OcptWorkspaceDockLayoutController]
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
/// Below [ocptCompactWidthBreakpoint] the two side docks no longer fit as persistent columns
/// beside the centre floor, so the row reduces to edge drawers: the centre fills the width and an
/// open panel slides over it, summoned by the same toolbar dock toggles (see
/// [_OcptWorkspaceCompactDrawers]). This is a pure width reduction — the widget
/// stays presentational and reads no platform.
///
/// On a phone a drawer covers the whole centre, so the left panel is wrapped in an
/// [OcptWorkspaceDrawerScope] there, through which a choice made in it closes the drawer. A mode
/// whose list is its home screen ([isLeftPanelFirst]) has that drawer open while its centre is
/// empty ([isCentreEmpty]).
///
/// Below [ocptCompactWidthBreakpoint] the system back closes what is open before it leaves the page:
/// the right drawer, then the left one. On a phone with [isLeftPanelFirst], the list is the last
/// level: back returns to it from the centre, and leaves from it. The toolbar's own back button
/// always leaves.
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
  /// state, since both drawers start closed there regardless of this flag: a flag that is on with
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

/// Which side drawer, if any, [_OcptWorkspaceShellState] shows below [ocptCompactWidthBreakpoint].
///
/// A single value rather than two independent booleans is what makes the two drawers mutually
/// exclusive *by construction* — there is no state this enum can hold in which both sides are
/// open at once.
enum _OcptCompactDrawerSide {
  /// Neither drawer is open — the starting state every time a mode mounts at a compact width.
  none,

  /// The left drawer is open.
  left,

  /// The right drawer is open.
  right,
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
  /// flags say. A fresh mode mount (a mode switch, an episode switch) creates a fresh [State] and
  /// so a fresh `none`, which is what "starts closed" means in practice — there is no reset to
  /// write by hand.
  _OcptCompactDrawerSide _compactDrawer = _OcptCompactDrawerSide.none;

  /// The sides whose dock flag the shell turned off because no drawer showed them at a compact
  /// width, and which it turns back on once the layout is wide again.
  ///
  /// A mode that defaults a dock to open (most do) would otherwise be left with a flag on and a
  /// drawer shut: its own next opening of that dock changes nothing, so nothing shows. A side
  /// leaves this set when it is restored, or when a false→true transition of its flag is seen — a
  /// mode or the user opened it, so what follows is theirs.
  final Set<_OcptCompactDrawerSide> _sidesToRestore = {};

  /// Whether the last layout was at a compact width, read by [didUpdateWidget] and, after the
  /// frame, by [_syncDockFlags].
  bool _isCompactLayout = false;

  /// Whether the last layout was at a phone width.
  bool _isPhoneLayout = false;

  /// Whether a [_syncDockFlags] call is already scheduled for the end of the frame.
  bool _isDockSyncScheduled = false;

  /// Whether the list still has to be shown at the end of the frame (see [_showOwedList]).
  bool _isListOwed = false;

  /// Tell whether the left panel is the home screen of the mode in the last layout.
  bool get _isListHome =>
      _isPhoneLayout && widget.isLeftPanelFirst && widget.onToggleLeftDock != null;

  /// Open or close the compact drawer of a side when its dock opens or closes programmatically.
  @override
  void didUpdateWidget(OcptWorkspaceShell oldWidget) {
    super.didUpdateWidget(oldWidget);

    // A dock opened from now on is the mode's or the user's own doing: forget any restoring owed.
    // The shell's own restoring flips a flag on too, which is harmless: [_syncDockFlags] forgets
    // the side before it calls the mode.
    if (!oldWidget.isLeftDockOpen && widget.isLeftDockOpen) {
      _sidesToRestore.remove(_OcptCompactDrawerSide.left);
    }
    if (!oldWidget.isRightDockOpen && widget.isRightDockOpen) {
      _sidesToRestore.remove(_OcptCompactDrawerSide.right);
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
      _compactDrawer = _OcptCompactDrawerSide.left;
    } else if (oldWidget.isLeftDockOpen &&
        !widget.isLeftDockOpen &&
        _compactDrawer == _OcptCompactDrawerSide.left) {
      _compactDrawer = _OcptCompactDrawerSide.none;
    }

    if (_isCompactLayout && !oldWidget.isRightDockOpen && widget.isRightDockOpen) {
      _compactDrawer = _OcptCompactDrawerSide.right;
    } else if (oldWidget.isRightDockOpen &&
        !widget.isRightDockOpen &&
        _compactDrawer == _OcptCompactDrawerSide.right) {
      _compactDrawer = _OcptCompactDrawerSide.none;
    }

    // A list-first mode shows its list when the centre empties, and leaves it when the centre gets
    // something to show by another way than a choice in the list.
    if (_isListHome && oldWidget.isCentreEmpty != widget.isCentreEmpty) {
      if (widget.isCentreEmpty) {
        _owe();
      } else {
        _isListOwed = false;
        if (_compactDrawer == _OcptCompactDrawerSide.left) {
          _compactDrawer = _OcptCompactDrawerSide.none;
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
      // [_OcptWorkspaceDocksRow]).
      final isCompact = ocptIsCompactWidth(constraints.maxWidth);
      _isCompactLayout = isCompact;
      final isEnteringPhone = isPhone && !_isPhoneLayout;
      _isPhoneLayout = isPhone;
      // A drawer is a compact presentation: once wide, the docks are columns and none is left
      // open, so that narrowing again finds the flags on with no drawer showing.
      if (!isCompact) {
        _compactDrawer = _OcptCompactDrawerSide.none;
      }
      // Set here rather than after the frame, so that the very first one already shows the list.
      if (isEnteringPhone &&
          _isListHome &&
          widget.isCentreEmpty &&
          _compactDrawer == _OcptCompactDrawerSide.none) {
        _compactDrawer = _OcptCompactDrawerSide.left;
        _owe();
      }
      _scheduleDockSync();

      final column = Column(
        children: [
          OcptWorkspaceShellToolbar(
            shell: widget,
            isPhone: isPhone,
            isCompact: isCompact,
            isLeftDockToggledOn: isCompact
                ? _compactDrawer == _OcptCompactDrawerSide.left
                : widget.isLeftDockOpen,
            isRightDockToggledOn: isCompact
                ? _compactDrawer == _OcptCompactDrawerSide.right
                : widget.isRightDockOpen,
            onLeftDockToggled: widget.onToggleLeftDock == null
                ? null
                : isCompact
                ? () => _toggleCompactDrawer(_OcptCompactDrawerSide.left)
                : widget.onToggleLeftDock,
            onRightDockToggled: widget.onToggleRightDock == null
                ? null
                : isCompact
                ? () => _toggleCompactDrawer(_OcptCompactDrawerSide.right)
                : widget.onToggleRightDock,
          ),
          if (widget.banner != null) widget.banner!,
          Expanded(
            child: _OcptWorkspaceDocksRow(
              shell: widget,
              isCompact: isCompact,
              compactDrawer: _compactDrawer,
              onCompactDrawerClosed: _closeCompactDrawer,
              onEntryPicked: _onEntryPicked,
            ),
          ),
          if (widget.statusBar != null) widget.statusBar!,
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

  /// Tell whether the system back has a level of the compact layout to act on.
  bool get _takesSystemBack => switch (_compactDrawer) {
    _OcptCompactDrawerSide.none => _isListHome,
    _OcptCompactDrawerSide.left => !_isListHome,
    _OcptCompactDrawerSide.right => true,
  };

  /// Close the open drawer, or show the list of a list-first mode when none is open.
  ///
  /// The list itself is left alone: back leaves the page from it. Nothing is done either when the
  /// pop was refused by another widget of the page and the shell has no level of its own.
  void _onSystemBack() {
    if (!_takesSystemBack) {
      return;
    }

    if (_compactDrawer == _OcptCompactDrawerSide.none) {
      _toggleCompactDrawer(_OcptCompactDrawerSide.left);
    } else {
      _closeCompactDrawer();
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

    if (_compactDrawer != _OcptCompactDrawerSide.left) {
      _toggleCompactDrawer(_OcptCompactDrawerSide.left);
    } else if (!widget.isLeftDockOpen) {
      widget.onToggleLeftDock?.call();
    }
  }

  /// Close the phone drawer of the left panel after a choice made in it.
  ///
  /// The dock is hidden for want of room, not closed by the user: it comes back as a column once
  /// the layout is wide again.
  void _onEntryPicked() {
    if (_compactDrawer != _OcptCompactDrawerSide.left) {
      return;
    }

    setState(() => _compactDrawer = _OcptCompactDrawerSide.none);
    if (widget.isLeftDockOpen) {
      _sidesToRestore.add(_OcptCompactDrawerSide.left);
      _dockHiddenByWidth(_OcptCompactDrawerSide.left)?.call();
    }
  }

  /// Tell whether the dock flag of [side] is on.
  bool _isDockOpen(_OcptCompactDrawerSide side) =>
      side == _OcptCompactDrawerSide.left ? widget.isLeftDockOpen : widget.isRightDockOpen;

  /// Get the callback toggling the dock flag of [side], or null when the mode has no such dock.
  VoidCallback? _dockToggle(_OcptCompactDrawerSide side) =>
      side == _OcptCompactDrawerSide.left ? widget.onToggleLeftDock : widget.onToggleRightDock;

  /// Get the callback hiding the dock of [side] for want of width: the mode's own, or its toggle.
  VoidCallback? _dockHiddenByWidth(_OcptCompactDrawerSide side) =>
      side == _OcptCompactDrawerSide.left
      ? widget.onLeftDockHiddenByWidth ?? widget.onToggleLeftDock
      : widget.onRightDockHiddenByWidth ?? widget.onToggleRightDock;

  /// Get the callback giving the dock of [side] back once the layout is wide: the mode's own, or
  /// its toggle.
  VoidCallback? _dockRestoredByWidth(_OcptCompactDrawerSide side) =>
      side == _OcptCompactDrawerSide.left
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
  List<_OcptCompactDrawerSide> _staleSides() => [
    for (final side in [_OcptCompactDrawerSide.left, _OcptCompactDrawerSide.right])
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

  /// Open [side], or close it back to [_OcptCompactDrawerSide.none] when it is already the open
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
  void _toggleCompactDrawer(_OcptCompactDrawerSide side) {
    final isOpening = _compactDrawer != side;
    if (!isOpening) {
      _closeCompactDrawer();

      return;
    }

    final replaced = _compactDrawer;
    setState(() => _compactDrawer = side);
    // The side the drawer replaces is closed as it would be by its scrim: its dock flag follows,
    // or the mode's next opening of that dock would be a change of nothing.
    if (replaced == _OcptCompactDrawerSide.left && widget.isLeftDockOpen) {
      widget.onToggleLeftDock?.call();
    } else if (replaced == _OcptCompactDrawerSide.right && widget.isRightDockOpen) {
      widget.onToggleRightDock?.call();
    }
    if (side == _OcptCompactDrawerSide.left && !widget.isLeftDockOpen) {
      widget.onToggleLeftDock?.call();
    } else if (side == _OcptCompactDrawerSide.right && !widget.isRightDockOpen) {
      widget.onToggleRightDock?.call();
    }
  }

  /// Close whichever drawer is open, and the dock of the mode behind it — the scrim's own tap
  /// handler, and the toolbar toggle's when it closes the drawer showing.
  ///
  /// A mode reads its dock flags above the breakpoint and opens a dock by turning its flag on, so
  /// the flag has to follow the drawer: left open, the flag would make the mode's next opening a
  /// change of nothing, and a window widened afterwards would show a dock the user had closed.
  void _closeCompactDrawer() {
    final side = _compactDrawer;
    setState(() => _compactDrawer = _OcptCompactDrawerSide.none);

    if (side == _OcptCompactDrawerSide.left && widget.isLeftDockOpen) {
      widget.onToggleLeftDock?.call();
    } else if (side == _OcptCompactDrawerSide.right && widget.isRightDockOpen) {
      widget.onToggleRightDock?.call();
    }
  }
}

/// Build the left dock / centre / right dock row, wiring the dividers to
/// [OcptWorkspaceShell.dockLayoutController] and reporting drag ends through
/// [OcptWorkspaceShell.onDockFractionsChanged].
///
/// Skips the [LayoutBuilder]/[ListenableBuilder]/dock-width machinery entirely when
/// [OcptWorkspaceShell.dockLayoutController] is null (a mode with no dock at all): `centre` then
/// simply fills the row.
///
/// Below [ocptCompactWidthBreakpoint] ([isCompact], resolved once by the caller from the very
/// same width [build] already reads for the toolbar) the two side docks can no longer coexist
/// with the centre floor as persistent columns, so the row reduces to
/// [_OcptWorkspaceCompactDrawers]: `centre` fills the whole width and at most one panel slides over
/// it as an edge drawer, summoned by the toolbar's own dock toggles. Above the breakpoint the row
/// keeps its persistent side columns unchanged.
class _OcptWorkspaceDocksRow extends StatelessWidget {
  /// The shell whose panels and callbacks the row lays out.
  final OcptWorkspaceShell shell;

  /// Whether the window is below [ocptCompactWidthBreakpoint].
  final bool isCompact;

  /// Which compact drawer, if any, is open.
  final _OcptCompactDrawerSide compactDrawer;

  /// Called when the scrim closes the open compact drawer.
  final VoidCallback onCompactDrawerClosed;

  /// Called when an entry is chosen in the left panel of a phone drawer.
  final VoidCallback onEntryPicked;

  /// Class constructor
  const _OcptWorkspaceDocksRow({
    required this.shell,
    required this.isCompact,
    required this.compactDrawer,
    required this.onCompactDrawerClosed,
    required this.onEntryPicked,
  });

  /// Build the workspace docks row as a [LayoutBuilder].
  @override
  Widget build(BuildContext context) {
    final controller = shell.dockLayoutController;
    if (controller == null) {
      return shell.centre;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final rowWidth = constraints.maxWidth;

        if (isCompact) {
          return _OcptWorkspaceCompactDrawers(
            shell: shell,
            compactDrawer: compactDrawer,
            rowWidth: rowWidth,
            onCompactDrawerClosed: onCompactDrawerClosed,
            onEntryPicked: onEntryPicked,
          );
        }

        return ListenableBuilder(
          listenable: controller,
          builder: (context, child) {
            final widths = OcptWorkspaceDock.resolveDockWidths(
              rowWidth: rowWidth,
              leftFraction: controller.leftFraction,
              rightFraction: controller.rightFraction,
              isLeftDockVisible: shell.leftPanel != null,
              isRightDockVisible: shell.rightPanel != null,
            );

            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (shell.leftPanel != null) ...[
                  OcptWorkspaceDock(width: widths.left, child: shell.leftPanel!),
                  OcptWorkspaceDockDivider(
                    onDragUpdate: (deltaX) => controller.setLeftFraction(
                      OcptWorkspaceDock.clampLeftFraction(
                        controller.leftFraction + deltaX / rowWidth,
                        rowWidth,
                      ),
                    ),
                    onDragEnd: () => shell.onDockFractionsChanged?.call((
                      left: controller.leftFraction,
                      right: null,
                    )),
                  ),
                ],
                Expanded(child: shell.centre),
                if (shell.rightPanel != null) ...[
                  OcptWorkspaceDockDivider(
                    onDragUpdate: (deltaX) => controller.setRightFraction(
                      OcptWorkspaceDock.clampRightFraction(
                        controller.rightFraction - deltaX / rowWidth,
                        rowWidth,
                      ),
                    ),
                    onDragEnd: () => shell.onDockFractionsChanged?.call((
                      left: null,
                      right: controller.rightFraction,
                    )),
                  ),
                  OcptWorkspaceDock(width: widths.right, child: shell.rightPanel!),
                ],
              ],
            );
          },
        );
      },
    );
  }
}

/// Build the compact-width presentation of the docks row: [OcptWorkspaceShell.centre] fills the
/// whole row of [rowWidth], and at most one side panel — [compactDrawer]'s own choice — slides
/// over it as an edge drawer, dimming the centre behind a scrim that closes the drawer when
/// tapped.
///
/// The drawers are summoned by the toolbar's own dock toggles (`OcptWorkspaceShellToolbar`), but
/// their visibility here is [compactDrawer] alone — never
/// [OcptWorkspaceShell.isLeftDockOpen]/[OcptWorkspaceShell.isRightDockOpen] — which is what keeps
/// both closed the moment a mode mounts and keeps the two mutually exclusive no matter what a
/// mode's own flags say. A side whose panel the mode never built
/// ([OcptWorkspaceShell.leftPanel]/[OcptWorkspaceShell.rightPanel] null) still has no drawer at
/// all regardless of [compactDrawer], exactly as it has no column at an expanded width.
///
/// A tablet-width drawer ([ocptIsPhoneWidth] false — a tablet in portrait, a narrow desktop
/// window) opens to its dock's own fraction of the row and carries the same
/// [OcptWorkspaceDockDivider] a persistent column has on its centre-facing edge, so it can be
/// resized by touch just as a column is by mouse; the drag reuses the very same
/// [OcptWorkspaceShell.dockLayoutController] fraction, so a width set in portrait carries over to
/// the landscape columns and back. A phone-width drawer fills the whole row instead — there is no
/// centre left to keep in view, so there is nothing to resize against and no divider is drawn.
/// The whole thing is wrapped in a [ListenableBuilder] on the controller so a resize drag
/// re-lays-out the drawer without rebuilding the centre underneath, the same pattern the
/// persistent columns use.
class _OcptWorkspaceCompactDrawers extends StatelessWidget {
  /// The shell whose panels and callbacks the row lays out.
  final OcptWorkspaceShell shell;

  /// Which compact drawer, if any, is open.
  final _OcptCompactDrawerSide compactDrawer;

  /// The width of the docks row.
  final double rowWidth;

  /// Called when the scrim closes the open drawer.
  final VoidCallback onCompactDrawerClosed;

  /// Called when an entry is chosen in the left panel of a phone drawer.
  final VoidCallback onEntryPicked;

  /// Class constructor
  const _OcptWorkspaceCompactDrawers({
    required this.shell,
    required this.compactDrawer,
    required this.rowWidth,
    required this.onCompactDrawerClosed,
    required this.onEntryPicked,
  });

  /// Build the workspace compact drawers as a [ListenableBuilder].
  @override
  Widget build(BuildContext context) {
    // Non-null in this branch: [_OcptWorkspaceDocksRow] returns the bare centre when the controller
    // is null.
    final controller = shell.dockLayoutController!;
    final leftPanel = shell.leftPanel;
    final rightPanel = shell.rightPanel;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final colorScheme = Theme.of(context).colorScheme;
        final isLeftDrawerOpen = leftPanel != null && compactDrawer == _OcptCompactDrawerSide.left;
        final isRightDrawerOpen =
            rightPanel != null && compactDrawer == _OcptCompactDrawerSide.right;

        return Stack(
          children: [
            Positioned.fill(child: shell.centre),
            if (isLeftDrawerOpen || isRightDrawerOpen)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onCompactDrawerClosed,
                  child: ColoredBox(color: colorScheme.scrim.withValues(alpha: 0.46)),
                ),
              ),
            if (isLeftDrawerOpen)
              _OcptWorkspaceCompactDrawer(
                controller: controller,
                rowWidth: rowWidth,
                isLeft: true,
                panel: ocptIsPhoneWidth(rowWidth)
                    ? OcptWorkspaceDrawerScope(onEntryPicked: onEntryPicked, child: leftPanel)
                    : leftPanel,
                onDockFractionsChanged: shell.onDockFractionsChanged,
              ),
            if (isRightDrawerOpen)
              _OcptWorkspaceCompactDrawer(
                controller: controller,
                rowWidth: rowWidth,
                isLeft: false,
                panel: rightPanel,
                onDockFractionsChanged: shell.onDockFractionsChanged,
              ),
          ],
        );
      },
    );
  }
}

/// Build one open compact drawer, anchored to [isLeft]'s edge of the row of [rowWidth].
///
/// On a phone ([ocptIsPhoneWidth]) it fills the whole row and is not resizable. On a wider
/// compact row it opens to [controller]'s clamped fraction and carries an
/// [OcptWorkspaceDockDivider] on its centre-facing edge, wired exactly like the matching
/// persistent column's — the left drawer's handle on its right, the right drawer's on its left —
/// so the drag sign and the persistence through [OcptWorkspaceShell.onDockFractionsChanged] are
/// identical.
class _OcptWorkspaceCompactDrawer extends StatelessWidget {
  /// The controller holding the dock fractions.
  final OcptWorkspaceDockLayoutController controller;

  /// The width of the docks row.
  final double rowWidth;

  /// Whether the drawer is anchored to the left edge.
  final bool isLeft;

  /// The panel the drawer shows.
  final Widget panel;

  /// Called with the fractions a resize drag ended on.
  final ValueChanged<({double? left, double? right})>? onDockFractionsChanged;

  /// Class constructor
  const _OcptWorkspaceCompactDrawer({
    required this.controller,
    required this.rowWidth,
    required this.isLeft,
    required this.panel,
    required this.onDockFractionsChanged,
  });

  /// Build the workspace compact drawer as a [Positioned].
  @override
  Widget build(BuildContext context) {
    if (ocptIsPhoneWidth(rowWidth)) {
      return Positioned(
        top: 0,
        bottom: 0,
        left: isLeft ? 0 : null,
        right: isLeft ? null : 0,
        width: rowWidth,
        child: OcptWorkspaceDock(width: rowWidth, child: panel),
      );
    }

    final fraction = isLeft
        ? OcptWorkspaceDock.clampLeftFraction(controller.leftFraction, rowWidth)
        : OcptWorkspaceDock.clampRightFraction(controller.rightFraction, rowWidth);
    final drawerWidth = fraction * rowWidth;

    final divider = OcptWorkspaceDockDivider(
      onDragUpdate: (deltaX) => isLeft
          ? controller.setLeftFraction(
              OcptWorkspaceDock.clampLeftFraction(
                controller.leftFraction + deltaX / rowWidth,
                rowWidth,
              ),
            )
          : controller.setRightFraction(
              OcptWorkspaceDock.clampRightFraction(
                controller.rightFraction - deltaX / rowWidth,
                rowWidth,
              ),
            ),
      onDragEnd: () => onDockFractionsChanged?.call(
        isLeft
            ? (left: controller.leftFraction, right: null)
            : (left: null, right: controller.rightFraction),
      ),
    );
    final dock = OcptWorkspaceDock(width: drawerWidth, child: panel);

    return Positioned(
      top: 0,
      bottom: 0,
      left: isLeft ? 0 : null,
      right: isLeft ? null : 0,
      width: drawerWidth + OcptWorkspaceDock.dividerHitWidth,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: isLeft ? [dock, divider] : [divider, dock],
      ),
    );
  }
}
