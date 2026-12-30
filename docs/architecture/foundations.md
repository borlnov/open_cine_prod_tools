<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# Architecture — the foundations

The layers every task crosses: the managers, the routing, the BLoC pattern, the workspace
shell and the episode it shows, the app-wide look, the spell-checking, the packaging, how a project
file travels and how one from another build is opened, and the four things every mode inherits —
the persistence, the project versions, the sync-ready data model and the read-only preview.

- `OcptGlobalManager extends AbsUiGlobalManager` owns every manager; managers are
  `AbsWithLifeCycle` classes registered with builder factories (`dependsOn` ordering) and
  resolved via `globalGetIt()`.
- Services: every `Ocpt…Service` (`lib/managers/{projects,export,sync}/services/`) extends
  `AbsOcptService` (`lib/managers/abs_ocpt_service.dart`), an `AbsWithLifeCycle` with a `const`
  constructor taking the service's logger (see Logging, below) whose `initLifeCycle()` and
  `disposeLifeCycle()` do nothing, so a service holding nothing to set up or release stays `const`
  and a test building one directly never has to call either. A service is built by its owner,
  never by the UI and never registered in `globalGetIt()`,
  and its life cycle is its owner's, not a project's: `OcptProjectsManager` initialises its 23
  services in `initLifeCycle()` and disposes them in reverse after closing the open project (they
  are built by `OcptProjectsServices`, and the manager's create, open, move, preview, close and
  project-settings operations are `OcptProject*Ops` classes it forwards to), and
  `OcptExportManager` and `OcptSyncManager` do the same for theirs. A service that builds services
  of its own (`OcptScreenplayService`, `OcptShotListService`, `OcptPeopleService`…) owns them and
  drives theirs the same way; one it is only handed (the screenplay service
  `OcptScreenplayMergeService` borrows from the projects manager) is left to its real owner. A
  service created per session (`OcptPresenceService`) is initialised and disposed by whoever starts
  and stops that session, and `OcptRowStampService`, created by the dozen inside one transaction
  through `seed`, holds only an in-memory list `flush` writes out, so its life cycle is not driven
  and it is not an `AbsOcptService`: it extends `AbsWithLifeCycle` directly, with no logger, having
  nothing to log.
- **A service answers a result, and a call site reads it.** A public method of a project service
  (and of the projects manager's operations) that touches the project database hands its whole body
  to `guardResult` or `guardOutcome` (`AbsOcptService`) and answers an `OcptDatabaseResult<T>` or an
  `OcptDatabaseOutcome`: `ok` with its value (null for a write the read-only preview refuses, which
  is a logged no-op, not a failure), or `databaseError` with **the type** of what failed as its
  `extraInfo`, never the exception. The exception's text stays out of every log and out of every
  answer. Every method carries `@useResult`, and `unused_result` is an error in the analyser, so a
  dropped answer does not compile. The rule for a call site is one: `if (result.isError)` leaves
  **exactly where the exception used to leave, with exactly the action of the `catch` that covered
  it, or nothing if none did** — it does not read again, emit, log or improve. The exit is read in
  the code as it stood, never from the idiom. Each private helper an exception used to cross now
  carries the stop to its caller (a result, a status or a `bool`, with `@useResult`), because a
  `Future<void>` helper that merely returns is a bug no tool sees.
  - **Inside the boundary a failure still throws**, so that a transaction rolls back: a method
    taking the caller's `stamps` runs in the caller's transaction, and `OcptRowStampService`, the
    `stamps` participants, the static `Ops` and `Rows` and the private abort exceptions raise. A
    converted service called from inside a `transaction` is wrapped by `okOrAbort` or
    `valueOrAbort`, which raise `OcptDatabaseAbort`; only the boundary catches it, and answers its
    failure as a `databaseError` without logging it again, since whoever answered it has logged it.
    A transaction is never opened just to carry a failure out.
  - **What stays as it is is listed**, with its reason, in `permanentServiceExceptions`
    (`restoreVersion` and the package read and write answer their own status, the merge answers
    its own status and lets a failure of the database itself raise for the sync session to settle).
    The sync services that still raise on a database failure and leave their caller to settle —
    `OcptChangesetService`'s reads and cursor writes, `OcptPairingService`, `OcptSyncManager`'s
    relay pairing — are the other half.
  - **The guard is `test/service_result_*`.** It parses `lib/` and fails on a public service
    method that returns a `Future` without a result, a call whose answer is dropped, read before
    `isError` was, returned by an expression closure or torn off, a call in a `transaction` that is
    not wrapped by an abort helper, a `catch` outside the permanent list, and a double that throws
    in place of a failure status. An abort wrapped outside a transaction is accepted only in the
    methods `abortInGuardBodyMethods` names, each with its reason. The helpers that carry a stop
    without declaring a result in their type are listed in `_stopCarriers` and must say
    `@useResult`.

- Logging (`act_logger_manager`). **Who owns a logger**: a manager, a BLoC, a project mixin or any
  other class with a `catch` owns exactly one `LogsHelper`, built by `buildOcptLogsHelper`
  (`lib/managers/logging/ocpt_logs_helper_builder.dart`) from its own `static const
  _loggerCategory`; a manager's builder lists `LoggerManager` in `dependsOn()`. A service never
  builds one: its owner hands it a sub-logger (`createSubLogger`) through the constructor
  `AbsOcptService` requires, so a line reads `projects / assets`. `OcptConfigManager` (which the
  logger manager itself depends on) and `OcptSecretsManager` (nothing to log) own none, and
  `lib/models/` may not import the manager layer, so a model that must log builds a `LogsHelper`
  under its own category on each use.
  **Which level**: `e` for a failure a `catch` handles, `w` for a recoverable or unexpected
  situation (another `catch`, or a silent fall-back), `i` for a life-cycle event at a human
  frequency (a manager started or disposed, a project opened or closed, a version captured or
  restored, an export saved, a sync session started or stopped), `d` for detail that helps a
  developer. Every `catch` logs unless it is a deliberate control-flow exit (a parse that answers
  `null`, a field edit the user mistyped), which says so in a comment. A log call never changes
  what its `catch` returns and never throws. **What never gets logged**: a secret, a token, an
  enrolment secret or the contents of an invite; screenplay text or any other content a user
  wrote; a person's data (name, email, phone, address, notes); a project's, a version's or a
  character's title or name; a network address; a full path, and an export's or a package's file
  name, which holds the user's name or a project's title (a named call sheet's holds a person's
  full name), so a project is named by its screenplay's id (or by a generic word where none is
  known) and a file by nothing. An exception's `toString` can quote any of these (a file error the
  path, a JSON error the text around the fault, a network error the host), so a `catch` logs the
  error's `runtimeType` and passes the stack trace, never `$error`; and a shared helper that logs
  the text it parsed is not handed the logger when that text can hold any of the above. Nothing is
  logged per keystroke, frame, row, drag step or sync ping, and nothing in `build()`.
  **A failure of the project database is logged once, at `e`, in the service that met it** (the
  boundary of `guardResult` and `guardOutcome`: the operation's name and the type of what failed,
  with the stack trace): the bloc or manager that gets the failed answer logs nothing more, or the
  same failure would be written twice. A caller that acts on the failure with something worth
  saying that the service cannot know (a version creation that failed, a project that cannot be
  closed) logs its own line, by type.
  `OcptDiagnosticsManager` keeps the in-app buffer, which its
  own user reads, intact and forwards each entry to its logger: an entry whose text carries one of
  the above passes a `logMessage` without it, and an entry repeating on a timer is `isRoutine`,
  forwarded at debug. The "Diagnostics log" screen lists that buffer and, beside its entries, every
  warning and error the whole app logs during the session: `OcptDiagnosticsManager` registers an
  `OcptDiagnosticsExternalLogger` on the logger manager, which hands each such line over as an
  `application` entry (its level, and the logger it came from, in the line; the first line of the
  message, never the stack trace, which stays in the file). A line logged under the manager's own
  `diagnostics` category is skipped, since it is an entry coming back, and a site that records into
  the buffer does not also log the same event at warning or above: it hands
  `OcptDiagnosticsManager.log` the stack trace, which goes to the logger alone (a sync session already
  offline logs a repeated failure at debug, the first one being the buffer's entry).

- Routes: `enum OcptRoute with MixinRoute { home, workspace, settings, licenses }` +
  `OcptRouterManager extends AbstractRouterManager<OcptRoute>` (go_router underneath).
  **Never use `Navigator` directly** — all navigation, including closing dialogs, goes through
  `globalGetIt().get<OcptRouterManager>()` (`push`, `pop`, `pop<T>(result)`…). The workspace
  route is guarded: it redirects to home when no project is open.

- BLoC: ACT pattern (`BlocForMixin`, `BlocStateForMixin`, sealed events registered with
  `registerMixinEvents()` / `on<>`), pages split UI/bloc/state/event files. A page owns one bloc; a
  production mode owns a **mode bloc and one bloc per view** (below, ADR 0034).
- **A bloc that loads when it is built loads in `initAsyncBloc`.** It mixes in `MixinAsyncInitBloc`
  (last in the `with` list, so the other mixins' first events keep their order) and overrides
  `initAsyncBloc({required emit})`, calling `super.initAsyncBloc(emit: emit)` first: the mixin
  adds `AsyncInitEvent` itself, and the `await` on `super` lets the constructor finish before the
  first read. A reload is `add(const AsyncInitEvent())`; a hook that already holds an emitter (a
  version preview, `reloadFromProjectDatabase`) calls the private load method the init calls. A
  load that carries a parameter, or reacts to the mode's state rather than initialises the bloc,
  stays a named event (`OcptShotListFloorPlanPropsLoadRequestedEvent`, the versions mixin's
  refresh). A bloc with nothing asynchronous to read at startup does not mix it in.

- **A production mode is one mode bloc and one bloc per view** (ADR 0034;
  `lib/ui/pages/workspace/blocs/` holds the shared machinery, and its doc comments are the rules for
  writing the next bloc). A *view* is a surface with its own selection or its own writes: a central
  view, a dock tab, a group of the inspector, the export panel, a function that cuts across views.
  A rendering of the same data with neither (a recap, a read-only table) has no bloc, and a mode
  whose surfaces are cut by function rather than by central view follows the same definition. The
  shot list is the reference (`shot-list.md`); the schedule, the resources, the breakdown, the
  budget, the screenplay editor and the production mode are split the same way (`schedule.md`,
  `resources.md`, `breakdown.md`, `budget.md`, `screenplay.md`, `production.md`), so no mode owns a
  single bloc any more.
  - **The mode bloc** (`OcptShotListBloc`, mixing in `MixinOcptModeBloc<State, Scope>` beside the
    two project mixins) owns **all the data** — every snapshot, the title, the page setup, the
    catalogues — and loads it; the **shared selection** (the chain a sequence, a shot and a set
    form); the **chrome** (docks, tabs, columns, the centre view); and the pending-writes contract.
    It answers `MixinOcptProjectVersionsBloc`'s and `MixinOcptProjectPackageBloc`'s hooks, which
    are therefore hosted by the mode bloc alone: `flushPendingProjectWrites` is
    `flushAllPendingWrites`, and `reloadFromProjectDatabase` is the full load.
  - **A view bloc** (`AbsOcptViewBloc<State, ModeState, ModeBloc>`) takes the mode bloc as a
    constructor dependency and holds only its view's own state: its selection, tool, preferences,
    the question it is waiting for an answer to, the edits typed into it and its `hasWriteError`.
    It reads the shared data from `modeBloc.state` at the moment it needs it and never copies it.
    **It never references a sibling, and the mode bloc never references a view bloc** except as the
    `OcptPendingWritesFlusher` the view registered. If two views need to coordinate, the mode's
    state carries it (a selection cause, an epoch), never one view reading the other.
    **One view is not a view of one mode**: the `Conflicts` dock tab is hosted by the seven modes
    that have docks (every mode but the on-set one, which has none), and its
    bloc (`OcptConflictsBloc`, `lib/ui/pages/workspace/conflicts/`) is provided by the workspace
    page instead, takes no mode bloc, and is read by the tab of every mode, the mode switcher's
    dots and the sync indicator alike (see [`sync.md`](sync.md)). Its widgets mount without it and
    then show no conflict (`OcptConflictsBuilder`), so a mode's own widget test needs none. A mode
    that shows an object a conflict can be about mounts `OcptConflictRowMark` on its rows and
    `OcptConflictInspectorGroup` at the top of the content its inspector or sheet scrolls, both read
    from the state by `openFor(table, rowId[, column])`.
    **The `Alerts` dock tab is the same case.** The shot list, breakdown, resources, budget and
    production docks gain an `alerts` value in their `…RightDockTab` enum (before `versions`, as in
    the schedule), hosting `OcptConsistencyPanel`; the schedule keeps its own `Alerts` tab and gets
    an `OcptConsistencySection` below its own alerts, which change in nothing (a `footer` of
    `OcptScheduleAlertsPanel`). Their bloc, `OcptConsistencyBloc`
    (`lib/ui/pages/workspace/consistency/`), is provided by the workspace page beside the conflicts
    bloc for the same reason: one list of alerts, filtered by mode when read (`alertsOf(mode)`). It
    reads `OcptConsistencyService.load` with the fingerprint of the last report, so a sync, a save
    or the project opening costs one aggregate query and no computation unless a row the rules read
    moved (`alone`/`paired` is part of the fingerprint, so a sharing session starting reads again);
    nothing is read while a person types. The tab is **offered only while the project is paired and
    some rule can raise an alert in the mode** (`ocptModeHasConsistencyAlerts`, a pure function over
    `ocptConsistencyRuleTables`, an exhaustive switch on the rules, and `ocpt_conflict_mode.dart`:
    today the resources, the budget and the production mode; a new rule brings its mode's tab by
    itself, and the other docks and the schedule's footer draw nothing), and a tab remembered from a
    shared project falls back to `versions`. Its count is neutral
    (`OcptRightDockTabLabel.neutralBadgeCount`): never the conflict amber, never added to a conflict
    count, with no dot on the mode switcher and no notice. A merge of roles is asked of the page
    (`OcptConsistencyMergeConfirmation`, `ocptConfirmConsistencyMerge`, an `OcptConfirmDialog`) and
    a read-only preview withholds both actions. The widgets mount without the bloc
    (`OcptConsistencyBuilder`) and then show nothing.
  - **The epochs.** `MixinOcptModeState` makes the mode's state carry `reloadEpoch`, moved by every
    emit that replaces data a view can read, and `selectionEpoch`, moved by every emit that
    changes the selection **even to the same row** (selecting the shown sequence again must still
    clear what is scoped to it), with a cause (`OcptShotListSelectionCause`: `sequence`,
    `sequenceReselected`, `shot`, `shotCreated`, `shotDeleted`, `set`, `setAdded`, `setRemoved`,
    `load`, and the three that name a row, `symbolRemoved`, `symbolHidden`, `arrowRemoved`, with
    `selectionTargetId`). The base view bloc subscribes to the mode's stream in its constructor,
    **seeded with the mode's current epochs** (a state stream does not replay), and dispatches
    `OcptViewModeStateChangedEvent` to itself when one of them *rises*; `onModeStateChanged` is
    where a view clears what was scoped to the previous selection (read the cause in
    `event.modeState`) and prunes the typed edits whose row is gone from the new data
    (`modeBloc.state`). That handler **waits for nothing before it emits**, so the mode's change
    and the view's reaction land in the same turn of the event loop and no frame is drawn between
    them. Each view decides its reaction from what the code did before the split: read what the old
    selection handler cleared or kept, do not invent it.
  - **Writes.** The service, then `await modeBloc.reload({OcptShotListReloadScope…})`, then the
    view's own emit, in that order, so the mode's state already holds the row the view is about to
    select. The scope is a value of the mode's own enum, named by the view and read by an
    exhaustive `switch` in the mode's `reloadScopesIn` hook — a scope nobody reads, or a part of
    the data nobody can ask for, does not compile. `reload` completes once the mode's state holds
    what was read, and answers whether it did: a view stops on false, before it selects or
    forgets anything (`MixinOcptAwaitedEvent`, a completer carried by the event and excluded from
    its `props`). A write that moves the shared selection asks the mode through
    `addToModeAndWait` for an event the mode registered with `onAwaited`, and emits its own
    selection **after**: a plain `add` would land the view's emit before the mode started, and the
    view's reaction to the move would then clear it. Everything else the view asks of the mode
    goes through `addToMode`, which is safe on a mode that is closing.
  - **Changes applied by the sync.** `MixinOcptModeBloc` listens, from the moment the bloc is
    built, to `OcptSyncManager.appliedChanges` (what a sync run applied from another replica,
    `OcptAppliedChanges`; none when no sync manager is registered), and calls
    `onAppliedChanges`, which reloads the scopes `reloadScopesForAppliedChanges` names: every scope
    of the five data modes. The editor has no scope; it overrides `onAppliedChanges` to read its
    screenplay's text again and replace a clean buffer with it, silently.
  - **Files arriving.** The mixin listens too to `OcptSyncManager.assetArrivals`, and reads again
    the scopes `reloadScopesForArrivedAssets` names, none by default. It is not a `reload`: a file
    arriving is no edit of this replica, and is not announced as one.
  - **The serial queue.** Every read of the shared data that ends in an emit — a view's reload,
    the read half of a flush, the full load — goes through `runSerially`, one at a time: two writers
    finishing together each read, and a slower read finishing after a newer one would put older
    data in the state. Queue only the read-and-emit half of a flush, never the flush as a whole,
    which waits on the views' own reloads.
  - **Flush.** A view holding typed edits keeps them as a pending map, starts its debounce with
    `restartDebounce` (never a `Timer` of its own: the base class owns and cancels it) and
    overrides `onFlushRequested` (write, empty the map, emit) and `flushPendingWritesWithoutState`
    (the same write with nothing to emit, for a widget leaving the tree or a bloc closing; a failure
    is logged by the service that failed and goes no further). After a write it forgets only the
    keys whose value still equals what was written (`ocptPendingEditsAfterWrite`): emitting an
    empty map loses the keystroke typed during the write. The mode asks every registered flusher,
    in order, before anything that needs the database up to date — a selection, a creation, the
    way back, an export, a version preview — and reads the data again if any of them wrote. **Each
    view has its own debounce**: two edits typed in two views a second apart are written two
    seconds after each one.
  - **A flush can fail, and each mode decides what that stops.** `flushPendingWrites` answers
    an `OcptPendingWritesStatus`, `ok`, `nothingToWrite` or `failed`, and answers `failed` when its
    write failed,
    keeping the edit pending: an answer of "nothing to write" would let a preview, a restore or an
    export go on over a database missing the edit, and the reload that follows would drop it.
    `runPendingWritesFlushers` asks every flusher even after one failed and answers
    `(hasWritten, hasFailed)`;
    `flushAllPendingWritesIn` turns that into the answer of `flushAllPendingWrites`, and
    `flushPendingProjectWrites` into whether the version or package action may go on. The two
    modes differ because their old code did. The schedule and the budget had no `catch`, so a failed
    write stopped the handler, and the answer now carries that stop: their hooks answer false on
    `hasFailed`, and the preview, the
    restore, a saved version, the package export, the dock tab change and each of the exports (and,
    in the budget, every selection or view change that flushes) stop with the edit still pending.
    The same goes for a write that landed whose re-read failed: the old handlers stopped there
    too, so those two modes' views answer `failed` when `reload` answers false
    after their write, rather than answering that all went well over a snapshot from before it.
    The edit stays pending, and the next flush writes it again.
    The resources mode joins them: its views raise the mode's write error
    (`OcptResourcesWriteFailedEvent`), answer `failed` and keep the edit pending, and its hooks
    answer false on `hasFailed`.
    The shot list's views catch their own failure (`hasWriteError`, the edit dropped) and carry
    on: its hooks always answer true, and the action goes ahead on the value the database still
    holds. A new mode copies whichever of the two its old handlers did, and a
    view that wants the action to go on catches its failure itself. The other modes' hooks answer
    true, unchanged.
  - **A stateless flush is written once.** The flush without state leaves the pending map full, as
    it cannot emit, so the close that follows it would write the same edits again: two
    transactions and two row stamps, which sync sees as two changes. A view writes through
    `flushEditsWithoutState`, whose callback answers an `OcptDatabaseOutcome` (so that a write
    answering nothing cannot be handed in and marked as written) and which hands it only the
    entries not already written with
    the same value; an edit changed in between, a write that failed, and every edit once the mode
    read its data again or flushed the view with state, are written again. The widget leaving the
    tree and the bloc closing come in the same frame, so the second call starts while the first
    write is still running: the entries are remembered **before** the write runs and forgotten
    only if it fails, and a call that finds a write in flight waits for it. A test of this
    starts the flush, closes the view, and only then awaits the flush: awaiting the flush first is
    a sequence the widget tree never produces. The old shot list wrote twice here too; the old
    schedule did not flush at close at all.
  - **A typed edit remembers what it started from.** `rememberEditBase` stores, when the first
    keystroke of a pending edit arrives, the value the field showed (read from the mode's data);
    the write goes through `withEditBases`, so that `OcptRowStampService.writeAndStamp` knows the
    base (see "What a save started from" in `sync.md`) and tells a peer's text it replaces. A
    write made at once (a card row, a pick) goes through `writeImmediately`, which the view's flush
    awaits and whose failure it reports. Every shot list, breakdown, resources, schedule and
    budget view that buffers text does both; a numeric field parsed before it is written keeps no
    base.
  - **What flushes is each mode's own.** The shot list flushes on every selection move; the
    schedule flushes on none (a day or block selection, a centre view switch, going back) and only
    ahead of a dock tab change, a version preview, a package export and an export. The flush sites
    are read off the old handlers, never assumed from the idiom. A mode whose every write must
    refresh the `Versions` card does it once, in its reload hook, rather than in every view.
  - **Never `state.copyWithX(y: await …)`**: Dart evaluates the receiver before the `await`, so a
    reload landing meanwhile is overwritten with the old state, epochs included. Await into a
    local first. A view never reads `modeBloc.state` across an `await` and trusts it afterwards.
  - **A bloc never calls `copyWith`, nor a state mixin's generic copy.** It calls a named method
    of the state, `copyWith<Intent>` or `copyTo<WantedState>`, which takes the change's values as
    `required` parameters and sets every field the change affects, `force…Value` flags included.
    The two state mixins that serve every mode (versions and package) declare their named methods
    themselves, built on the generic copy each mode's state implements. A state whose file would
    grow too long keeps its named methods in an extension beside it, as the schedule does in
    `schedule_state_copies.dart`. The rule holds for every bloc of the app, not for the modes
    alone: `mode_copy_method_test.dart` scans each `*_bloc.dart` and `mixin_*bloc*.dart` under
    `lib/` and fails on a direct call.
  - **The widgets.** The mode builds the mode bloc, then every view bloc with `lazy: false`
    (`create: (context) => OcptShotListStoryboardBloc(modeBloc: context.read<OcptShotListBloc>())`):
    a view bloc registers its flusher when it is built, so one that no widget has read yet would
    lose a typed edit. The children are closed before the parent, so the subscription is gone
    before the mode's stream ends. A `MultiBlocListener` shows each bloc's `hasWriteError` and
    notices as a SnackBar. A widget of a view reads the mode and its view (`context.watch` on both,
    in the widget that draws that view, never wider) and its confirmation dialogs stay the mode's:
    the widget only *asks*, through a nullable `on…Requested` callback. Typing in a field must
    never rebuild a wider tree than it did, or the field loses its focus and its caret.
  - **How to split a mode.** (1) Write a suite of scenarios that drives the mode widget from the
    outside, over the real blocs and the real services on a temporary project, and keep it green
    and untouched through every step — it is the contract. (2) Give the mode bloc the epochs, the
    cause, the reload scopes and their hook, and the flush contract, and nothing else moves. (3)
    Extract the views one at a time, the least coupled first (the exports, then the simplest
    central view, then the inspector, then the rest), one commit each: the events of its
    hierarchy, its state with `.init`, its bloc with a handler for every event, its tests moved with
    it. (4) For each, list what the old selection and load handlers cleared and kept, and write the
    reaction from that list. (5) Give every new bloc a test dispatching every event of its
    hierarchy (a dispatched event no handler registered is ignored silently) and two hand-made
    mutations proving its tests can fail. (6) Last, split the mode's widget file by view, a public
    widget per view in its own file under `widgets/`, a private widget for what is used once; a
    `_buildX` method returning a widget becomes a widget.

- Workspace shell (`lib/ui/pages/workspace/`): `OcptWorkspacePage` mounts `OcptWorkspaceBloc`, whose
  state is `{ OcptWorkspaceMode mode, bool isLoading, OcptWorkspaceRevealRequest? revealRequest,
  List<OcptEpisode> episodes, String? selectedEpisodeId }` — it owns *which* production mode is
  active and *which episode* it shows, nothing about that mode's own content.
  `OcptWorkspaceMode { screenplay, breakdown, shotList, resources, schedule, onSet, budget,
  production }` is ordered by the order the work happens in (write, break down, shoot-list,
  resource, schedule, shoot), then `budget`, the one mode that reads every other mode's own figures
  rather than one anybody starts from, then `production`, which holds the dates and tasks around the
  whole film; it is never persisted: a fresh `OcptWorkspaceBloc` is built
  each time a project opens and always starts on `screenplay`. The modes are `OcptEditorPage`
  (screenplay, under `lib/ui/pages/editor/`), `OcptBreakdownMode`, `OcptShotListMode`,
  `OcptResourcesMode`, `OcptScheduleMode`, `OcptOnSetMode`, `OcptBudgetMode` and
  `OcptProductionMode` (each under
  `lib/ui/pages/workspace/modes/<mode>/`, each owning its own bloc, which is a mode bloc and its
  view blocs once the mode is split, ADR 0034; the shot list, the schedule, the resources, the
  breakdown, the on-set mode, the budget and the production mode are) —
  `OcptWorkspaceMode.isImplemented` is true of all eight today, kept as an explicit list rather than
  a bare `true` so a mode shipped ahead of its own content (the way `budget` itself once sat here,
  rendering the shared "coming in a future version" empty state) has a single, obvious place to be
  left out of again. `OcptWorkspaceShell` is a stateless slot widget (title, toolbar actions,
  overflow entries, left panel, right panel, centre, status bar, dock controller) built by whichever
  mode is active. The status bar is the shared `OcptWorkspaceStatusBar`, whose optional
  `alertCounter` is a figure that needs attention, drawn in the error colour ahead of the counters
  and never dropped (the late tasks of the production mode). The end of the toolbar is the shell's
  own chrome rather than a mode's actions, so its order can't drift from one mode to the next: the
  mode label, the `Export` control (`onExportRequested`), the two dock toggles
  (`isLeftDockOpen`/`onToggleLeftDock`, same pair for the right), the save control
  (`onSave`/`isSaving`, spinner while in flight), the project settings action
  (`onProjectSettingsRequested`), the `Help` action (`onHelpRequested`), then the `⋮` menu — each
  rendered only when the mode wired it, so a mode with no dock, nothing to save, nothing to open
  there, or no help panel of its own simply shows fewer of them. `onHelpRequested` is never withheld
  under a version preview the way `onProjectSettingsRequested` is: the budget and production modes
  wire it, each opening its own right dock onto a `Help` tab that only ever reads (`budget.md`,
  `production.md`), which also holds the button that opens the help pages of the mode, so a preview
  has nothing about it to protect. A mode's own `toolbarActions` sit before that group, and the
  **episode selector** is the shell's own chrome at the *other* end, right after the project title,
  for the same reason (below). Two further slots serve the read-only preview of a project version:
  `isReadOnly`, which swaps the unsaved-changes dot for the `Read only` pill, and `banner`, a
  full-width widget between the toolbar and the docks row (`OcptWorkspaceReadOnlyBanner` fills it) —
  everything else a preview withholds is each mode's own job, since only a mode knows what its
  affordances are. `OcptWorkspaceDock`/`OcptWorkspaceDockDivider`/
  `OcptWorkspaceDockLayoutController` (`lib/ui/pages/workspace/widgets/`) are the dock geometry
  primitives every mode's shell reuses; `OcptWorkspaceModeSwitcher` is the bottom band that selects
  the mode (all entries always selectable, unimplemented ones only discreetly marked). See
  `docs/adr/` for why this is a slot widget plus a mode-only bloc rather than a mode-aware god-bloc.
  Its own compact-width reductions — the side docks as edge drawers, the mode switcher's phone bar,
  the toolbar's phone overflow fold — are described below, beside the width-breakpoint seam that
  drives them.

- One project, several episodes (ADR 0019): a series, a mini-series and a feature shot in two parts
  are one production with several screenplays — one crew, one address book, one set of locations,
  one schedule. **A `screenplays` row *is* an episode**: it gains `number` (an ordinary integer, the
  one that prints, with no uniqueness constraint — two episodes numbered 4 is a state the user
  reaches and repairs by hand) and `sortKey` (what actually orders them, as everywhere else). There
  is no `episodes` table, which would be a 1:1 indirection nothing reads. `OcptEpisode`
  (`lib/models/`, pure: `id`, `number`, `title`) is how the UI reads one, an **untitled** episode
  being ordinary — a series is numbered long before it is titled, and `ocptWorkspaceEpisodeLabelOf`
  (`lib/ui/widgets/helpers/`) is the single place `Episode 3` is worded from.
  `OcptScreenplayService` owns the CRUD (`loadEpisodes`, `createEpisode`, `updateEpisode`,
  `reorderEpisode`, `deleteEpisode`): a screenplay *is* an episode, so no service of its own was
  added for one. The **selector** is built by `OcptWorkspaceShell` itself from `episodes`/`selectedEpisodeId`/
  `onEpisodeSelected`, so the gesture cannot drift from one mode to the next, and its nullable
  callback is the whole of its conditional behaviour: **no control is drawn at all** — never a
  disabled one, the very idiom the toolbar's own slots already carry (`onExportRequested`, the two
  dock toggles, each rendered only when the mode wired it, above) — for a project with a single
  episode, and for the **schedule** mode, which reads every episode at once and would otherwise show
  a selector that either does nothing or lies, and the **budget** mode, whose catalogue names no
  episode at all (`budget.md`) and would show one filtering a read that was never split by episode
  to begin with. The menu only ever *chooses*; its last entry, `Manage episodes…`, lands on
  `OcptProjectSettingsPage`.
  That one toolbar slot holds **either** the selector **or**, for a project with a single episode,
  the screenplay mode's `Add an episode…` button (`onAddEpisodeRequested`, wired by that mode alone)
  — the only thing naming an episode on a project that has one, and the answer to a feature nobody
  could find: the settings page's `Episodes` card was reachable only by someone already looking for
  it. It is the screenplay mode's because that is where an episode is written, one button in the
  whole app being a discovery rather than a recurring offer, and it is withheld under a version
  preview like every other way into the settings. It leads there rather than creating anything: the
  number and the title are set in the same gesture, and a misclick writes nothing.
  **On a phone both reduce to a fixed icon-only chrome trigger**, their label carried by the
  tooltip alone rather than a `Flexible` label the phone toolbar has no room to ellipsize cleanly
  beside the mode's own controls (`OcptWorkspaceShellToolbar`); wider windows are
  unchanged.
  **The selection is not persisted**:
  opening a project lands on the first episode, a reading preference costing nothing to lose where a
  per-project key would have to live either in `OcptPropertiesManager` (keyed by a path that moves)
  or in `project_info` (which versions capture and hash).
  **Switching episode remounts the mode**: the selection lives in `OcptWorkspaceBloc` and
  `OcptWorkspacePage` keys the mode widget on it, so a fresh mode bloc loads from scratch. This is
  deliberate — a mode's state is full of things scoped to what it was showing (a selected shot, an
  open tag anchor, a scroll position, a debounced field edit), and it reuses unchanged the
  flush-on-leaving-the-tree path each mode already has for the version preview, so a pending write
  reaches the working copy before the new episode is read. The stated cost is that **the current
  selection is lost on every switch**.
  The screenplay, breakdown, shot list and resources modes read the selected episode where they read
  `primaryScreenplayId` before; that field survives as what its name says — the first episode's
  screenplay, which the home page's "import a screenplay" path needs when it creates a project — and
  is no longer what a mode reaches for. The schedule reads them all.
  **The sequence prefix is one rule with one implementation**: `ocptSceneDisplayNumberOf`
  (`lib/models/rules/`, pure and tested) renders `<episode>.<scene>` as soon as the project holds
  more than one episode, and a **null `episodeNumber` means "this project has one episode"**, returning
  `sceneNumber ?? "${position + 1}"` verbatim. Every reader calls it rather than restating it
  (`OcptSceneRef`, `OcptBreakdownScene`, `OcptShotListService` and
  `OcptSchedulePlanSnapshot.sceneNumberBySceneId`), and a shot's `<sceneNumber>/<rank>` code follows
  without `OcptShot` changing at all — `ocptShotSceneNumberOf`/`ocptShotRankOf` split on the last
  `/`, so `2.12/3` still gives `2.12` and `3`. **The screenplay itself is never prefixed** — not the
  styled editor's computed numbers, not the raw preview, not the screenplay PDF, not the coverage
  export, not the sides: the `#N#` numbers are the author's, and rewriting them at print time would
  print something other than the screenplay. The episode is named beside the page instead.
  Episodes are managed from the project settings page's own `Episodes` card
  (`OcptProjectSettingsEpisodesSection`) — the list, an add action, inline rename, `▲`/`▼` reorder,
  and a delete going through `OcptConfirmDialog` like every irreversible action. A caller that sent
  the user there **for that card** says so through the route's `extra`
  (`OcptProjectSettingsReveal`), and the page scrolls to it once its settings have loaded — landing
  at the top of four stacked cards would break the promise the button that led there just made; a
  page opened plainly passes null and scrolls nowhere. That dialog says
  what it takes (the screenplay, its snapshots, its scenes, its shots and coverages, its breakdown,
  and the `role_episodes` links naming it) and what it leaves: the people, the locations, the
  elements and **the shooting days**, which were never that episode's — a block that placed one of
  its shots is tombstoned with the shot, the day it sat on is not.
  A project's episode count is also read outside the workspace: `OcptRecentProjectModel.episodeCount`
  is recorded by `OcptProjectsManager` as it changes and on leaving a project, and
  `OcptProjectCard` wears a `⟨N episodes⟩` pill for it — **null** (an entry written before the app
  recorded it) and **1** both draw nothing. That count never stands in the way of anything else: a
  project whose episodes cannot be read is still closed (the entry keeps its old count), and a
  restore that went through still answers success.
  **A single-episode project is exactly what it was before**: one screenplay numbered 1, no
  selector, no prefix, nothing anywhere reading as an episode of something. That is a standing
  constraint on every surface this feature touches, not a transitional state. Its one deliberate
  exception is the screenplay toolbar's `Add an episode…` button above, which names no episode —
  it offers to *make* the project a series, and is the only door to a feature that otherwise
  advertises itself nowhere.

- Cross-mode navigation: a mode sending the user to another one *for a reason* (the breakdown's
  `Open in Resources`, meaning "this very element, over there") attaches an
  `OcptWorkspaceRevealRequest` (`lib/models/`, sealed, today `OcptResourcesRevealRequest { tab,
  recordId? }`) to `OcptWorkspaceModeSelectedEvent`; the workspace bloc transports it and **never
  reads inside it**, `OcptWorkspacePage` hands it to the mode that recognizes its own subtype and to
  no other, and the opened mode reports back with `OcptWorkspaceRevealRequestConsumedEvent`. It is
  **one-shot** by construction: the destination **mode** bloc takes it as a *constructor* argument
  (an event
  would race the load, which clears every selection) and nulls it in that first load, so entering or
  leaving a version preview — which reloads through the same handler — doesn't yank the user back; a
  plain switch from the mode switcher carries none and clears whatever an earlier one left. A
  `recordId` that is null, or that names a row tombstoned since, only opens the tab. A set is
  revealed as **its location** (`OcptSet.locationId`, resolved by the asking mode), a set having no
  sheet of its own.

- Config: `OcptConfigManager` (yaml assets in `assets/config/`), properties persisted through
  `OcptPropertiesManager` (recent projects capped at 10, locale, theme, editor mode, page
  margins, spell-check visibility).
  **A preference that cannot be read counts as one never set.** ACT's `load` answers a result that
  tells an absent value from a failed read; `loadOrNull` and `loadOr`
  (`lib/managers/ocpt_storage_item_extension.dart`) are the one place that folds the second into
  the default, since a dock width or a theme lost for a session is worth no message. The exception
  is a value the app reads in order to write it back: after a failed read, the recent projects and
  the modes whose help was seen are left as they are, and the device id minted for the session is
  not stored, because writing then would replace what is there with a guess. That last one has a
  cost: the edits of such a session are stamped with an id the next session no longer goes by, so
  those not pushed before the app closes stay on this device. Storing the new id instead would
  strand every edit already waiting under the old one.
  **The secrets are not cleared on a first start** (`stores.secrets.cleanWhenReInstall: false` in
  `default.yaml`). ACT's cleanup is meant for the iOS keychain, which outlives an uninstalled app;
  when it fails, it runs again at the next start, and on a Linux session whose keyring came late it
  would delete the token of a project joined in between.

- Licenses: `ActLicensesManager` (`actlibs/flutter/act_licenses_manager`) is registered via
  `registerManagerAsync<ActLicensesManager>(ActLicensesBuilder<OcptConfigManager>())` right
  after `LoggerManager`; `OcptConfigManager` mixes in `MixinLicensesConfig`, sourced from the
  `licenses:` block of `assets/config/default.yaml`. It feeds Flutter's `LicenseRegistry`,
  shown through the stock `LicensePage` mounted on `OcptRoute.licenses` (never
  `showLicensePage()`, which uses `Navigator` directly).

- Page setup: `OcptPageSetup` (`lib/models/ocpt_page_setup.dart`) pairs the page format (a
  property of the project, `project_info.pageFormat`, written through
  `OcptProjectsManager.saveCurrentProjectPageFormat`) with the margins (an app-wide rendering
  preference, `OcptPropertiesManager.pageMargins`). `OcptPageSetup.toMetrics()` is the single
  switch-over-format entry point every call site uses to get a `FountainLayoutMetrics`.

- Spell-checking (ADR 0020, and `screenplay.md` for what the editor does with it):
  `OcptSpellCheckManager` (`lib/managers/`) owns **one worker isolate for the whole app**, holding
  a `spell_kit` `SpellChecker` over whichever language's bundled dictionary was last loaded, plus
  the session's ignored words and the open project's learned ones. One isolate rather than one per
  editor mount: parsing a dictionary costs ~250-350 ms and ~14 MB retained, and the editor is
  remounted by an episode switch, a mode toggle, an import and a version restore, none of which
  changes the language. It is spawned lazily on the first `useLanguage`, killed by
  `disposeLifeCycle` and by `useLanguage(null)`. The two asset files are read on the **main**
  isolate (`rootBundle.loadString`, ~1.8 MB) and only their text is sent across, which avoids the
  `BackgroundIsolateBinaryMessenger` dance entirely; the worker never touches Flutter. Every
  request carries a **generation**, bumped by `useLanguage`, `ignoreWord(s)` and `setLearnedWords`,
  and an answer from a stale one is dropped here rather than painted over fresh text. The manager
  sees no `Tr` and no project row: the bloc resolves both.
- The language a project is written in is `project_info.screenplayLanguage`
  (`OcptScreenplayLanguage { fr, enGb }`, stored through a `TypeConverter` like `OcptPageFormat`),
  beside the page format and the currency and for the same reason: a screenplay written in French
  stays French on a colleague's machine running the app in English, so the fact travels inside the
  `.ocpt` file. It is **nullable** — null means "nobody has said", and nothing is checked — seeded
  at project creation from the **app's own UI language** (`LocalesManager.currentLocale`, behind an
  injectable seam, not the platform locale the page format and the currency read: a paper size
  belongs to where the production is, a screenplay language to whoever is typing), and **left null
  when no dictionary is bundled for that language** — no underlines rather than every word
  underlined against the wrong language. That is a guess made once at the only moment where a
  wrong guess costs a dropdown pick, and picked afterwards in the project settings page
  (`OcptProjectSettingsScreenplayLanguageSection`, whose `None` entry is the honest off switch for
  a project). It is not per episode: a series is written in one language, and a bilingual one would
  be an additive nullable column on `screenplays` overriding this one.
- The project settings are reached from the toolbar of every mode but the on-set one, and from a home
  page project card's `⋮` `Project settings`. The card's entry is an ordinary open (`OcptHomeOpenProjectRequestedEvent`)
  whose `destination` is the settings rather than the workspace, so it goes through the same
  compatibility gate; the state keeps the destination while the migration question is up. Leaving
  them then pops back to the home page, the project still open behind it, as from the Share screen.
- The name of a project is renamed from the project settings page's own first card
  (`OcptProjectSettingsNameSection`, one field committed on submit or on losing focus, and on the
  way out of the page when it still holds an uncommitted name). `project_info` is local to each
  replica, so the name a person gives cannot live there: it is the one row of the **synchronised**
  `project_names` (`id` deterministic over the table alone, `name`, `isDeleted`), absent until the
  first rename and written with its stamps by `OcptProjectNameService`. **The effective name** is
  that row's name when it is live and not blank, and `project_info.name` (the name at creation,
  never rewritten) otherwise; `ocptEffectiveProjectName` is the one place it is decided, and both
  the project opening (the open model and the recent-projects entry) and the renames read it.
  `OcptProjectsManager.renameCurrentProject` trims, ignores a blank or unchanged name and a
  read-only preview, writes the row in one transaction, then publishes `currentProject` again under
  the new name (`OcptOpenProjectModel.renamed` keeps both databases and any preview) and updates
  the recent entry in place, keeping its position and date; `refreshCurrentProjectName` does the
  same for a name that arrived from another device (`sync.md`). The `.ocpt` file name does not
  change: `Move…` does that. **`project_names` stays out of the version payload, the content digest
  and the restore**, like `active_shots`: the name says which project this is, not what it holds,
  versions never carried it, and restoring an old version must not rename the project for the whole
  team. A mode keeps the name as its state's `title` (the toolbar and the headings of its exports):
  `MixinOcptModeBloc` listens to the open project and hands every mode the new name
  (`OcptModeProjectRenamedEvent`, `copyWithTitle`), reading nothing again, and puts it back on any
  state a load emitted with the name it read when it started (`onChange`). The operations that
  publish a project captured before long awaits (a preview, leaving it, a restore) publish it under
  the name the open project goes by *then* (`publishKeepingOpenName`), and a move publishes the
  name its moved file holds. The project settings page hears of a rename received while it is open
  (its bloc listens to the open project), writes its own with the name it shows as the edit base
  (`ocptRunWithEditBases`, so that a name it replaces without having seen reaches the journal), and
  has the field go back to the name that stands when a write fails; the Budget's `Edit prices`
  button, which leads to that page, is withheld under a preview. A package carries the
  effective name in its manifest, and moving the project or leaving a preview keeps it.
- The project's own dictionary is `project_dictionary_words` (`id`, `word`, `isDeleted`), a
  **synchronised** table written by `OcptProjectDictionaryService` — a table rather than a key in
  `project_info.settingsJson` because that is the difference, once sync lands, between two writers
  merging the two names they each taught the checker and one of them overwriting the other's list.
  A word is stored **as typed** and matched **case-insensitively**, so re-learning it in another
  case revives its row instead of adding a second one, and un-learning it is a tombstone like every
  other delete here. `spell_kit` applies the casing rule that makes that useful: a word with no
  interior capital (`Marie`) covers every casing, one with an interior capital (`MacGuffin`) covers
  only itself. The words are read, filtered, added and removed in `OcptProjectDictionaryDialog`,
  opened from the project settings page's own `OcptProjectSettingsDictionarySection` — the section
  states the count and carries an `Edit…` button, and the **dialog reports rather than writes**
  (it returns what was added and removed; the *page* applies it through the service), the same
  shape the title-page dialog already has. Its per-row `✕` is answered **inside the row itself**
  (`Remove?` / `Yes` / `No`), which is the **second holder** of the standing exception to the
  confirm-dialog rule — the `Versions` dock panel below is the first — and for the same reason: a
  list of rows has no other way of saying *which* row is being talked about, and stacking a modal
  question on an already-modal dialog to un-learn ten names in a row would be a punishment.

- Theme: `ActThemesManager` with `OcptAppTheme.standard`; theme constants in
  `lib/constants/ocpt_theme.dart`, `OcptSpecificColors` in `lib/models/` — two fields:
  `previewBackdrop` (light keeps `surfaceContainerLow`, dark is white), the raw-mode preview
  panel's own backdrop painted by `OcptEditorPreview` itself so its white sheet reads as paper in
  dark theme too, regardless of the surrounding themed docks; and `projectPosterTints`, the small
  per-brightness colour family `OcptProjectCard` indexes into by a stable hash of the project
  path, so a project keeps the same poster tint across launches and machines. The same file owns
  `ocptClickableCursor`, the hand cursor every clickable control shows: Material's own default
  (`WidgetStateMouseCursor.adaptiveClickable`) only resolves to the hand on the web, so the
  component themes hand this one to every control that reads a cursor from the theme, and the
  widgets with no theme hook (`DropdownButton`, every `InkWell` the app builds itself) pass it at
  their call site — a new clickable surface must do the same. The theme's own mobile scaling —
  `.sp`/`.w`/`.r` behind `buildOcptThemeModel`, active only on `PlatformManager.isMobile` — is
  described next, beside the app's width-breakpoint seam.

- The mobile responsive theme foundation: `flutter_screenutil` scales sizes on mobile only —
  `.sp` for fonts, `.w`/`.h` for dimensions — neutralised to the identity function on desktop, the
  running platform read from `PlatformManager` (`act_platform_manager`, `isMobile`/`isDesktop`),
  registered in `OcptGlobalManager` beside `OcptConfigManager`. `ActThemeModel` builds and caches
  its `ThemeData` **at construction**, and `ocptTheme` is a module-level `final` built at load
  time, long before any `ScreenUtilInit` runs — so `.sp` cannot live in the global theme.
  `ocpt_theme.dart` therefore parametrises `_buildTextTheme`/`_buildThemeData` with three
  `OcptSizeScaler` functions (`sp`/`w`/`r`, each defaulting to the identity function) behind a
  single `buildOcptThemeModel({sp, w, r})`, and keeps `ocptTheme = buildOcptThemeModel()` for every
  desktop call site — byte-identical to a theme with no scaling concept at all. `OcptMainAppUi` wraps
  the whole app in `ScreenUtilInit` (design size 375×812, `minTextAdapt`) and, only on
  `PlatformManager.isMobile`, rebuilds the theme in the tree with the `.sp`/`.w`/`.r` scalers
  (`buildOcptThemeModel(sp: (v) => v.sp, w: (v) => v.w, r: (v) => v.r)`); desktop keeps the bloc
  state's own theme model — the global `ocptTheme` — and never calls a scaler at all.
  Every file that imports `ocpt_theme.dart` does so `as ocpt_theme` and prefixes what it takes from
  it (`ocpt_theme.ocptRadiusSmall`), so a call site says where a theme constant comes from.

- The app's first width-breakpoint seam lives in `lib/models/rules/ocpt_responsive.dart`, deliberately
  kept apart from the platform-keyed scaling above: `ocptCompactWidthBreakpoint` (816 px — below it
  the left dock's 180 px floor, the right dock's 300 px floor, the centre's 320 px floor and the two
  12 px dividers between them no longer coexist as columns) and `ocptPhoneWidthBreakpoint` (600 px),
  with `ocptIsCompactWidth`/`ocptIsPhoneWidth` as the pure predicates every call site — the shell, a
  mode, a test — agrees on. The layout reductions this seam drives are **width-keyed** — pure
  functions of the available space, so the widgets that read them stay presentational and read no
  platform at all — while touch density is the **platform-keyed** half, the scaled theme above; a
  wide desktop window and a docked tablet in landscape share the same width-keyed reductions
  without either ever reading `PlatformManager`.

- The workspace shell's own compact-width reductions, all width-keyed rather than platform-keyed:
  below `ocptCompactWidthBreakpoint` the two side docks present as edge drawers over a full-width
  centre (`OcptWorkspaceShell`, in its `OcptWorkspaceDocksRow`; on a phone the right one is a sheet,
  see below) — summoned by the very same toolbar dock toggles that open a persistent column above
  the breakpoint, dismissed by tapping the scrim beside the open drawer (closing a drawer, by the
  scrim or by its toggle, also turns the mode's own dock flag off, so that the mode's next opening
  of that dock is a change the shell sees and the drawer opens again; a flag that is on with no
  drawer showing its side — a mode that defaults a dock to open, or a window narrowed from wide — is
  turned off the same way once the frame is built, and turned back on when the layout is wide again
  (a dock opened while the layout is wide is a column and never a drawer, an open drawer is
  forgotten once the layout is wide, so narrowing again repeats the same turn-off), unless a mode or
  the user opened or closed that dock in between; a mode may answer through the shell's own by-width
  callbacks instead of its toggle, and leave the dock closed when what it held cannot be shown), the
  left one full-width on a phone (`ocptIsPhoneWidth`) and, above that (a tablet in portrait), a
  resizable drawer opened to its dock's own fraction and carrying the same
  `OcptWorkspaceDockDivider` a persistent column has on its centre-facing edge, so its width is
  dragged by touch and reuses the very same `OcptWorkspaceDockLayoutController` fraction the
  landscape columns do. That divider is a 1 px seam carrying a small three-dot grip that reads as
  grabbable on a tablet where no hover cursor ever appears; the right dock defaults to 0.40 of the
  row.
- On a phone the right panel is a **sheet** the shell draws itself, in the tree of the mode
  (`OcptWorkspacePhoneSheet`, ADR 0044): the panel as it is, under a handle, anchored to the bottom
  of the docks row, with rounded top corners, a shadow and no scrim. The same widget holds the
  centre of the whole compact layout, so the centre keeps its state across the phone width. It
  rests at half of the row or at the whole of it (`OcptWorkspaceSheetDetent`), chosen as it opens:
  half when the mode opens the dock (a selection), whole from the toolbar toggle or from the help
  that opens in the dock; an open sheet keeps its height when another entry is picked. The handle
  and the tab strip (`OcptRightDockFrame` wraps it in `OcptSheetDragZone`) drag it: it follows the
  finger, settles on the nearest height, a fling going to the next one in its direction, and it
  closes well under half; scrolling its content never moves it. A tap on the handle toggles the two
  heights. A text field of the sheet taking the focus raises it whole; a field out of it typed in
  while the keyboard is up hides it, offstage, so it keeps its state. A sheet that opens, or goes
  whole, shows whatever the keyboard is doing, and a whole one also takes the focus off the centre
  it covers; it hides again only once the user goes back to typing out of it. The centre takes the
  height a half sheet leaves, so the sheet covers none of it, and is not laid out again while the
  sheet is dragged or whole. Closing it goes through the shell's own closing of a drawer.
  `Scaffold` hides the keyboard's inset from its body, so `OcptWorkspaceKeyboardMeter` measures it
  above the page and `OcptWorkspaceKeyboardScope` tells it below; while it is up a phone leaves the
  mode switcher and the status bar out. The shell holds one `GlobalKey` for the right panel, so
  the panel keeps its state between the column, the drawer and the sheet. The sheet core
  (`OcptSheetCloser`, `OcptSheetDrag`, `OcptSheetScope`, `OcptSheetDragZone`, `OcptSheetEntrance`,
  in `lib/ui/widgets/`) is shared with the on-set mode's sheets.
- On a phone a popup with content of its own, or a list to pick from, is a sheet as well
  (`OcptPopupSheet`, `lib/ui/widgets/`): as high as its content up to 85 % of the screen, the
  content scrolling, above the keyboard and the bottom safe area, closed by a drag on its handle or
  header, a tap on the scrim or the system back. A dialog gets it through `OcptPopupDialog` and
  `ocptShowPopupDialog`, which are an `AlertDialog` on a wider window and answer the same thing in
  both forms, null when dismissed. A popover that lives in its host's subtree builds the sheet in
  its own overlay (`isOverlay`) and keeps its state under a `GlobalKey`, so that crossing the phone
  width loses nothing typed. While such an overlay sheet is open the shell's own back does nothing
  (`OcptPopupSheet.isOverlayOpen`), and a field focused inside a popup does not hide the panel's
  sheet. Short menus, dropdowns, confirmations and one-field prompts stay as they are. The export
  option dialogs stay dialogs.
- On a phone a left drawer covers the whole centre, so the shell wraps the left panel there in an
  `OcptWorkspaceDrawerScope` (`lib/ui/pages/workspace/widgets/`): a panel view calls
  `OcptWorkspaceDrawerScope.entryPicked` once it has dispatched the event of a choice (a scene, a
  shot, a day, a record, or the creation of one), which closes the drawer and hides the dock the way
  a want of room does, so its column comes back once the layout is wide. Changing tab, searching, a
  legend and a row's menu are no choice and leave it open. A mode whose list is its home screen says
  so (`isLeftPanelFirst`, the resources mode alone) and whether its centre has something to show
  (`isCentreEmpty`): on entering a phone width with an empty centre the drawer is open from the first
  frame, it opens again each time the centre empties (once the right drawer closes, when that one is
  open) and it closes when the centre fills by another way than a choice in it.
- Below the compact width the system back closes one level before it leaves the project, through the
  shell's own `PopScope`: the right drawer or sheet, then the left drawer; on a phone with
  `isLeftPanelFirst` the list is the last level, so back returns to it from the centre and leaves
  from it. Above the breakpoint it leaves at once. The toolbar's back button is a plain pop and
  always leaves.
- On a phone (`ocptIsPhoneWidth`) `OcptWorkspaceModeSwitcher` shows the first four modes of the
  device's own order (`ocptPhoneBarModeCount`) and `More`, sharing the width and always labelled: a
  label shrinks rather than being cut. `More` opens the other modes
  (`OcptWorkspaceMoreModesSheet`), takes the icon and the name of the active mode when that one is
  among them, and carries the dot of their open conflicts. The order is chosen in
  `OcptWorkspaceModeOrderSheet`, kept in `OcptPropertiesManager.phoneModeOrder` and carried by
  `OcptWorkspaceState`: **it belongs to the device**, is never written in the project and never
  synchronised. `ocptPhoneModeOrderOf` (`lib/models/rules/ocpt_phone_mode_order.dart`) completes
  what is stored, so a mode the stored order does not know lands at its end and none can be lost.
- While no order was chosen, a phone takes `ocptClassicPhoneModeOrder`: screenplay, schedule, on
  set and production in the bar, then breakdown, shot list, resources and budget behind `More`.
- Wider than a phone, the bar shows every mode in the enum's order, whatever the phone order says.
  It drops its labels for icons alone, each keeping its label as its tooltip, once the row is
  narrower than its own labelled band (`OcptWorkspaceMode.values.length * _entryWidth`).
- The other reductions of a narrow shell. On a phone (`ocptIsPhoneWidth`) the toolbar
  folds its `Export`, project-settings and `Help` controls out of their own slots into the `⋮`
  overflow, above the mode's own entries and separated from them by a divider, each folding only
  when the mode wired the callback it mirrors; the episode selector and the `Add an episode…`
  button (above) reduce there too, to a fixed icon-only chrome trigger. `OcptWorkspaceFloatingAddButton`
  (`lib/ui/pages/workspace/widgets/`) overlays a mode's centre with a floating add affordance, drawn
  only at a compact width and wired to the mode's own existing creation flow — never a new one, so
  the two can't drift apart — withheld (a null callback, never disabled) under a read-only preview
  or whenever nothing can be added, matching the app's standing read-only idiom; the shot list wires
  it to `+ Add` and the budget mode to `+ New`, each the exact event its own desktop control
  already fires.

- Branding: the app mark lives in `assets/branding/` as three SVGs — `ocpt_logo_light.svg`
  (accent-filled square), `ocpt_logo_dark.svg` (the same drawing hollow, for near-black surfaces)
  and `ocpt_logo_glyph.svg` (the perforations and page alone, monochrome, **always tinted by its
  call site**, for a surface that already carries the accent). The UI never reaches for those paths
  itself: `OcptLogo` / `OcptLogoGlyph` (`lib/ui/widgets/ocpt_logo.dart`, built on
  `act_flutter_utility`'s `SvgAsset`, so `flutter_svg` stays an indirect dependency) are the only
  way it draws the mark, `OcptLogo` picking its variant from the ambient
  `Theme.of(context).brightness`. It is shown in the home header, the settings "About" card and the
  workspace toolbar's back badge. `assets/branding/icons/` holds the PNG masters (not bundled:
  the branding assets are declared file by file in the pubspec), rasterized from that same geometry
  by `dart run tool/generate_branding_icons.dart`, and consumed by
  `dart run icons_launcher:create` — configured by the pubspec's `icons_launcher` block, which
  generates the committed Android/iOS/macOS/Windows launcher icons — and by
  `.github/actions/flutter-debian`, which installs the 512 px and scalable icons plus a `.desktop`
  entry named after the package (the icon name `linux/runner/my_application.cc` asks the window to
  wear). A **non-production build rebrands every launcher icon** with a blue `QUALIF` corner flag:
  the generator also emits `ocpt_icon_qualification_*` masters — a small blue triangle (the same
  `Colors.blue` the environment banner paints in qualification) tucked into the mark's bottom-left
  corner — and `.github/actions/qualif-icons` swaps those over the plain masters, turns the
  Android adaptive background blue, and reruns `icons_launcher:create` before packaging, all gated
  on the `get-version` job's `env` output. A stable release keeps the plain icons, so an alpha is
  recognisable at a glance on the home screen, taskbar or launcher.

- Desktop packaging: `build.yml` builds the three desktop targets and one composite action per
  format packages each — `flutter-debian` (`.deb`), `windows-installer` (Inno Setup),
  `macos-dmg` (`hdiutil create -format UDZO` over a staging directory holding the `.app` copied
  with `ditto` and an `/Applications` symlink). The **Windows installer's identity is chosen from
  the `get-version` env**: production and a non-production build carry different Inno `AppId`s and
  display names (`Open Cine Prod Tools` vs `Open Cine Prod Tools (Qualification)`), and the name
  drives the install folder and Start-menu group, so the two install side by side instead of
  overwriting one another — and each app's taskbar icon is read from its own executable path, never
  a shared Windows icon cache that an earlier install could leave stale. The macOS bundle's
  `PRODUCT_NAME` is the display name `Open Cine Prod Tools`, so every script path quotes it; its
  version is split before the build (`--build-name` = the dotted numeric prefix, `--build-number` =
  the commit distance) because `CFBundleShortVersionString` rejects `git describe`'s output. The app
  is distributed outside the Mac App Store (`docs/adr/0011`): **the App Sandbox is off** in both
  entitlements files — the recent-projects list reopens a project by absolute path, which a
  sandboxed app cannot do without security-scoped bookmarks — and the `.app` carries only the
  scaffold's ad-hoc signature, so the README documents the Gatekeeper bypass beside the SmartScreen
  note. Real signing and notarization are written into `build.yml` and dormant, guarded by
  `if: env.APPLE_CERTIFICATE != ''`; `--options runtime` belongs to that path alone, never to the
  unsigned one. `macos/Podfile` is tracked (copied verbatim from the pinned SDK's template),
  `macos/Podfile.lock` deliberately is not — `pod install` needs a Mac, so the first person to
  build on one commits it. See `.github/ci-doc.md` for the local recipes. CI also builds an Android
  app bundle, described next — a fourth CI job, not a fourth desktop package.

- Windows application data: `path_provider_windows` builds the application support directory, which
  holds `shared_preferences.json` and `flutter_secure_storage.dat`, as
  `%APPDATA%\<CompanyName>\<ProductName>` from the VERSIONINFO of `windows/runner/Runner.rc`
  (`com.borlnov` and `Open Cine Prod Tools`). 0.4.0 changed `ProductName` from
  `open_cine_prod_tools`, which moved the directory and left the preferences and the secrets of
  0.3.1 behind, so neither field may change again without a migration (a test reads both). Linux
  does not derive its directory from them. `OcptLegacyAppDataManager`, registered first and a
  dependency of the properties, secrets and file logging builders (the platform caches the
  preferences file at its first read), runs `OcptLegacyAppDataMigration` once per start on Windows
  only, from the sibling `open_cine_prod_tools` directory into the current one. The rule is
  platform-free: no legacy directory or the `LEGACY_APP_DATA_MIGRATED` marker already in the
  current preferences means nothing to do; the legacy preferences are copied, or merged when the
  current directory has some (the current value wins key by key, the keys only the legacy file
  holds are added, the recent projects are the union by path, newest first, capped like the list
  itself); the secure storage file is copied when the current directory has none; the marker is
  written last. The legacy directory is never modified, and the log files are not migrated. A
  malformed preferences file on either side stops the migration without a marker, so the next start
  retries. The one limit: when **both** directories hold a secure storage file, the current one
  is kept and a warning logged, since merging two DPAPI-encrypted stores would need to decrypt
  them. The copy itself is sound because DPAPI binds the file to the Windows user, not to its
  folder. The manager logs through `appLogger()`, the logger manager not existing yet. Nothing of
  this has been run on Windows by the project's CI.

- Android CI: `build.yml`'s `build-android` job is gated like the Windows/macOS jobs above —
  release tags, `main` pushes and manual dispatches only — and sets up JDK 17 (Temurin, matching
  `android/app/build.gradle.kts`) through `actions/setup-java`, then reuses the same
  `flutter-setup`/`flutter-build` composites with `target-platform: appbundle`. The release is
  **debug-signed** for now — the scaffold's own `signingConfig` — a real upload key being a later,
  deliberate step, so the job is kept **out of `create-release`'s assets** until then. The
  devcontainer carries no Android SDK, so the Android build is **CI-verified only**; the local
  verification gate stays `flutter build linux --debug`.

- Persistence: drift schema v8, frozen by 0.8.0 (ADR 0029). `onCreate`
  creates the whole
  schema at once — `project_info`, `screenplays`, `screenplay_snapshots`, `scenes`, the three shot
  list tables, the five storyboard and floor plan tables (`storyboard_panels`,
  `storyboard_annotations`, `floor_plan_sets`, `floor_plan_symbols`, `floor_plan_arrows`,
  `shot-list.md`), the eleven synchronised tables of the on-set mode (`active_shots`, `takes`,
  `take_media`, `take_scenes`, `take_tags`, `recording_devices`, `recording_inputs`, `media_cards`,
  `media_loads`, `on_set_settings` and `on_set_notes`; `on-set.md`),
  the fifteen resources tables (`role_candidates`, `role_elements` and
  `role_episodes` among them),
  `breakdown_tags`, `scene_breakdowns`, the eight schedule tables, the nine budget tables
  (`budget_postes`, `budget_lines`, `budget_entries`, `budget_commitments`, `budget_resources`,
  `budget_mileage_rates`, `budget_revenues`, `budget_shares`, `budget_allowances`),
  `project_dictionary_words`, `project_names` (the name a person gave the project, schema v7),
  `milestones`, `tasks` and `task_assignees` (the production's plan, schema v8),
  `row_field_versions`, `project_versions`, `sync_relay_cursors` (the
  changeset engine's per-relay delivery state), `sync_pairings` (a project's relay base URL),
  `sync_parked_changesets` (the changesets received and not yet applied) and
  `screenplay_sync_heads` (where this replica stands in a screenplay's history) and
  `screenplay_text_checkpoints` (whole texts that spare a walk through it) — all five local to
  this replica and never synchronised (see [`sync.md`](sync.md)) — `screenplay_revisions` and
  `sync_conflicts` (the history of the texts and what the merges set aside, synchronised) and
  `sync_devices` (the name each device goes by, synchronised) and, local again,
  `sync_device_knowledge` and `sync_quiet_ticks`, and, schema v7, `asset_blob_transfers` (where
  the transfer of the files of owned assets stands on this replica, local) — with
  `storeDateTimeAsText: true`,
  `beforeOpen` turning SQLite's `foreign_keys` pragma on, and scene reconciliation in 3 passes
  (explicit scene number → exact heading → relative order, the third pass for a user's save
  only). Schema v1 carries **no pre-stable
  migration history**: the 34 migration steps four alpha tags accumulated — a column added,
  renamed and dropped again while a feature was designed — were pre-release workshop churn, owed to
  nobody because none reached a user's disk, and were squashed to that one fresh schema (ADR 0029).
  The 0.1.0 release froze v1; the 0.2.0 release froze v2 — additive (ADR 0007), it creates the two
  local sync tables (`sync_relay_cursors`, `sync_pairings`) and adds `budget_lines.in_kind_resource_id`,
  touching nothing else, so a v1 file's existing rows are untouched by it; the 0.2.1 release froze v3
  — `shot_characters` reshaped from `{shotId, characterName}` to `{shotId, roleId}`, the first
  non-additive step this project ships (ADR 0030); the 0.3.0 release froze v4 — the five tables
  above, fully additive, the shot list's storyboard and floor plans (`shot-list.md`); the 0.3.1
  release froze v5 — `ocpt_migration_v5.dart`, which reshapes no table and renames the `labelText`
  stamps of `storyboard_annotations` in `row_field_versions` to `text` (see [`sync.md`](sync.md)).
  The 0.6.0 release froze v6 — `ocpt_migration_v6.dart`, which creates `sync_parked_changesets`,
  `screenplay_sync_heads`, `screenplay_text_checkpoints`, `screenplay_revisions`,
  `sync_conflicts`, `sync_conflict_decisions`, `sync_devices`, `person_erasures` (the fact that a
  person was erased), `scene_folds` (which scene was folded into which) and `dismissed_alerts` (the
  alerts somebody said are no problem), both grow-only and out of the payload (ADR 0038),
  `sync_device_knowledge` (which writes of each device this replica applied,
  seeded from the stamps the file holds) and `sync_quiet_ticks` (the versions of its own stamps that
  were no person's edit), two indexes on `row_field_versions`, and drops the
  `row_field_versions` stamps of `screenplays.fountainText` and of `screenplay_snapshots`, which are
  local now (`scenes` becoming synchronised needs no step: its rows are stamped by the first
  session, which has the device id a migration lacks, nor does the first revision of a text, made by
  the first push, see [`sync.md`](sync.md)).
  The 0.7.0 release froze v7 — `ocpt_migration_v7.dart`, fully additive, which adds `shots.isMos`
  and `shots.soundOnlyKind`, creates the eleven on-set tables above, `project_names` and the local
  `asset_blob_transfers`, adds `elements.returnDate` and `elements.returnMinute`, and adds the eight
  columns an on-set photo gives `assets`.
  The 0.8.0 release froze v8 — `ocpt_migration_v8.dart`, which creates `milestones`, `tasks` and
  `task_assignees`, additive, and rewrites the calendar days in place (see "Calendar days" below).
  Two constants govern this: `currentSchemaVersion` (8) and `lastStableSchemaVersion` (8, frozen at
  0.8.0). While `current == lastStable + 1` a cycle is open and the pending step is rewritten in
  place; while `current == lastStable` the top step is frozen — the state today — so the next
  schema change creates a new one.
  Freezing sets `lastStableSchemaVersion` to `currentSchemaVersion` at release (`docs/RELEASING.md`),
  which a fail-closed CI guard on a stable tag enforces — a forgotten freeze blocks the release,
  an incorrect one fails the migration test. ADR 0007's additive-only guidance still governs how
  a single step is written; its allocate-at-merge rule is amended — a cycle no longer takes a
  number per merge. The migration test is the harness pinning each frozen stable's upgrade path
  (a verbatim DDL fixture for the schema each prior stable shipped, proving `onCreate` == every
  stable upgrade path), so a table declared and forgotten fails there rather than on a user's
  file; it holds the v1, v2, v3, v4, v6 and v7 fixtures.
  Generated code, drift's `.g.dart` included, sits under `lib/generated/`, which is git-ignored
  (ADR 0033); CI regenerates it with build_runner.

- Calendar days
  ([ADR 0048](../adr/0048-a-day-is-stored-as-the-day-it-names.md)): a column holding a day and not
  an instant is a `text()` mapped by `OcptDayConverter`, never a `dateTime()`. It is written
  `yyyy-MM-ddT00:00:00.000Z` whatever the zone, read from the day the text names (the offset form of
  an earlier build included) and handed to the app as a local midnight. The pure rules and the list
  of these columns are `lib/models/rules/ocpt_stored_day.dart`, and `ocpt_day_columns_test` fails
  on a date column that is neither in it nor listed as an instant. The version 8 step rewrites the
  days of an older file, without stamping them; a version payload keeps writing a day with no zone.
  Days are added and counted on the calendar (`ocptAddDays`, `ocptDaysBetween`), never as a
  `Duration` between local midnights, which a change of hour makes 23 or 25 hours.

- Project versions (`project_versions` + `project_info.currentVersionId`, schema v1): the user's
  named, permanent checkpoints of the **whole** project, not to be confused with
  `screenplay_snapshots` (automatic, screenplay-only, pruned past 30). The table is **local and
  never synchronised** — no tombstone, no `sortKey`, no stamps, and `OcptProjectVersionsService`
  deletes a row for real, the one place in the app that may.
  `project_info.currentVersionId` is the **base**: the version the working copy descends from, not
  a version that is somehow "current" — the working copy itself is never a row of this table, and
  the moment the user types, it has drifted from its base. `OcptProjectVersion.isBase` is that
  pointer seen from a card, and the base's card is an ordinary one in every other respect
  (previewable, restorable, deletable).
  `OcptProjectVersionCodec` is the only thing that knows the payload's shape: every row of the
  fifty-eight captured tables verbatim (primary keys, tombstones and `row_field_versions` stamps
  included) plus the page setup, the currency and the minimum rest, in a JSON format versioned by
  `payloadFormat`, which follows the same freeze discipline the schema does (ADR 0029):
  `currentPayloadFormat` (6, which adds the three tables of the production's plan) advances at
  most once per cycle, `lastStablePayloadFormat` (6) tracks the last one frozen, and a payload
  written in a newer format than this build knows is **refused**, not half-read. The codec owns
  `encode`, `decode` and `contentDigest`; the JSON keys, the field readers (which record the first read
  failure in one static that `decode` resets on entry and on exit) and each table's row converters
  sit in the `ocpt_version_*` files beside it, so a new synchronised table gets its converter pair
  in the file of its area.
  Like the schema, the pre-stable format ladder was squashed away — no payload older than format 1
  exists. Formats 1 (0.1.0) and 2 (0.2.0) were additive, so an older payload decodes
  directly; format 3 (0.2.1) is the first that is not — a pre-3 payload's `shotCharacters` rows are
  dropped rather than reshaped into roles (ADR 0030) — and the retired format-1, format-2 and
  format-3 shapes are pinned in the codec test. Format 4 (0.3.0, the storyboard and floor plan
  tables, `shot-list.md`) is additive again, and decodes an older payload with its five lists empty.
  It is **a hand-written mirror of the schema**, and a new synchronised table has to be added to all
  three of it, `contentDigest` and `OcptProjectVersionsRestoreOps.applyPayload`: leave it out of
  the payload and a restore rewinds half the project, out of the digest and the working copy claims
  not to have drifted, out of `applyPayload` and it is never written back. Counters shown on a card
  (`OcptProjectVersionSummary`) are measured once, at creation.
  The codec also owns `contentDigest`, the SHA-256 of a payload's canonical *content* — rows sorted
  by primary key and each row's JSON keys sorted, `row_field_versions` and the page margins left
  out, since the stamps change on every restore and the margins are an app-wide preference. It is
  stored beside the payload (`project_versions.contentDigest`, nullable so a version whose digest
  was never computed stays readable: a null digest reads as "unknown", i.e. *modified*, which is the
  fail-safe direction) and it answers the app's one recurring question about a version — is this
  the same project state as that one? `OcptProjectVersionsService.captureWorkingCopyState` reads
  the working copy once and answers both users of it: the counters the working-copy card shows, and
  whether the working copy has drifted from its base.
  `restoreVersion` is the app's one destructive operation that isn't a file deletion, and it is an
  **edit, not a reset** (`OcptProjectRestoreStatus`): in a single transaction opened with
  `PRAGMA defer_foreign_keys = ON`, it captures the state it is about to replace as a version of its
  own (`Before restoring <name>`, so a restore can be undone) — but **only when that state has
  drifted from its base**, compared by content digest, since restoring an untouched working copy
  would otherwise mint a byte-for-byte duplicate of the base's card; the promise holds either way,
  the state replaced then being exactly the base version's, still in the list. It snapshots every
  screenplay whose text it changes (`OcptSnapshotReason.restore` — the merge base a three-way
  screenplay merge looked for, before texts were merged from their revisions; the text a restore
  writes is sealed at the next push like any edit), then inserts/updates/**tombstones** row by row
  and stamps, in
  `row_field_versions`, every column whose value actually changed, at a version strictly above what
  that column held and under the local `deviceId`. A hard delete would be re-inserted by an offline
  replica, and an unstamped rewrite would be undone by the next merge; a column already matching the
  payload is left unstamped, so a restore never stomps a concurrent edit that agreed with it.
  `scenes` is stamped like any synchronised table for its identity columns (its `charStart` and
  `charEnd` are local to each replica and never stamped, ADR 0036) and goes back verbatim, ids
  included. There is no fork operation: starting from an older state *is* restoring it, after which
  the working copy descends from it and the user names their branch when they seal it — a dedicated
  fork only ever added a card whose content duplicated the version it branched from. The margins
  half of the restored page setup is written by `OcptProjectsManager` **after** the transaction
  commits, since a preference can't be rolled back with it.

- Sync-ready data model (ADR 0010): **no service ever deletes a synchronised row** (the two local
  tables are the exceptions: `project_versions` above, and `local_erasures` below). Every
  synchronised table carries `isDeleted`, a "delete" is an update to it, and every read filters
  tombstones back out — `scenes` included, whose identity is synchronised (ADR 0036). Ordering is
  `sortKey`, a fractional index
  (`lib/models/rules/ocpt_fractional_key.dart`, base-62 strings, never ending on the lowest digit so
  two keys always have room for a third): `ocptFractionalKeyBetween` allocates one,
  `ocptFractionalKeySequence` backfills a whole group, `ocptFractionalKeyRekeyPlan` gives the
  minimal set of writes a reorder needs, so an insertion or a move writes exactly one row.
  On a table that has a `sortKey`, `position` survives as a legacy column stamped once at insertion
  and never renumbered — nothing reads it, and `OcptShot.position` is a read-time rank the loading
  service counts off, not that column. `scenes.position` is the exception: it is the scene's index
  in the screenplay, rewritten at every index and sorted on by several services.
  A **link row** (one per pair, or one per parent: the scene's sets, elements and breakdown, the
  role's elements, episodes and candidates, a slot's cast, a block's candidates) is created under
  the id of its pair (`ocptDeterministicLinkId`), so two replicas that create it apart write one
  row, and a read that lists or counts a pair keeps the lowest id of a doubled one from an older
  build (`ocptFirstRowPerKey`); see [`sync.md`](sync.md) and ADR 0038.
  `row_field_versions` holds the per-column version stamps a merge resolves conflicts with; a
  version restore (above) and the domain services write them through `OcptRowStampService` — a
  composite primary key is rendered into `rowId` through `ocptCompositeRowStampKey`
  (`lib/models/rules/ocpt_row_stamp_key.dart`), the app's single encoding of one.
  `OcptPropertiesManager.loadOrCreateDeviceId()` mints and keeps this replica's UUID.

- Binary assets (ADR 0013, 0046): a photo or a signed document is **never embedded**. The
  `assets` table holds a path, a kind and its subject's id; no bytes ever enter the `.ocpt`, so
  megabytes never reach a changeset sync designed around small per-column edits. Two kinds,
  `storyboardPanelImage` and `floorPlanUnderlay` (`shot-list.md`), set **none** of the table's
  owner columns at all: a storyboard panel's frame and a floor plan's underlay are pointed at from
  the *owning* row instead of the other way round (`storyboard_panels.imageAssetId`,
  `floor_plan_sets.underlayAssetId`), so there is nothing to list from either kind's own side, and a
  new owner column would have added a fifth for no reader to use. A missing file is
  a normal state rather than an error — the UI says the file is not there —
  and it is the honest cost of the choice: a bare `.ocpt` sent to a colleague arrives without its
  pictures, and a restored version may name a file this device does not have. **`OcptAssetsService`
  is the one place a row of that table is minted or tombstoned** (`insertAsset`/`tombstoneAsset`,
  unguarded because their callers already refused the write and are already inside their own
  transaction; `removeAsset` and `updateAssetValidity`, guarded, are the user's own gestures). A row
  also carries `validFrom`/`validUntil`, the window a **document** is valid over — a filming permit
  runs from a date to a date — never anything read off the file, which the app never opens; **null
  means "nobody has recorded dates", never "valid forever"**, which is why
  `OcptSchedulePermitNotValidAlert` stays silent rather than advancing a claim nobody entered. The
  pair is typed on the location sheet's own permit card, under the document and **only
  once one is added** — there being nothing to date otherwise. The services that add
  a file hold it rather than each writing the table their own way, so a photo, a scouting photo, a
  permit, a signed release, a storyboard frame and a floor plan underlay are all created and dropped
  alike. What a picture or a document **looks like** is
  decided once too, by `OcptReferencedImage` (the first of two files this device has draws, the
  thumbnail before the image, or the caller's fallback does, a missing file being a state) and by
  `OcptAssetFileLine` (a document, read by its name, saying so
  out loud) — a photo silently falling back to initials and a list silently one item short are not
  the same failure.
  **Every file added to the project is one the app owns** (ADR 0039, 0045 and 0046), whatever its
  kind: it is copied once beside the `.ocpt`, under `assets/<assetId>/`, and the row's `path` holds
  that **relative** path, `assets/<assetId>/<short digest>.<extension>`. A picture (`onSetPhoto`,
  `storyboardPanelImage`, `floorPlanUnderlay`, `personPhoto`, `locationPhoto`, `elementPhoto`) is
  written as two JPEG files, the image and its sibling `….thumb.jpg`. A document or a receipt is
  copied byte for byte, with no thumbnail, at most `ocptOwnedDocumentMaxBytes` (20 MiB) and only
  under an extension of `ocptDocumentFileExtensions`.
  `ocptAssetLocalPathOf(projectFilePath, path)`
  (`lib/models/rules/ocpt_asset_local_path.dart`) is the one rule that resolves a path: an absolute
  one comes back as it is, a relative one is resolved against the folder of the project file.
  A row comes from another device, so **a relative path is a file only as exactly
  `assets/<folder>/<name>.<extension>`** (`ocptIsOwnedAssetPath`: an admitted extension in
  lowercase, either separator, no `.`, `..`, `:`, control character or name Windows reads
  otherwise); any other resolves to the empty path, a
  missing file. `OcptOwnedImageStore` refuses to read or write such a path, and a folder of owned
  files is deleted whole only through `OcptProjectMoveOps.deleteOwnedAssetFolders`, which refuses
  anything else (a move deletes file by file, see below).
  **A link at `assets` itself is followed**, as is one at the project folder: files are written and
  read through it, and an erasure and the clean-up after a move delete files in the folder it leads
  to. A link at `assets/<assetId>`, or inside that folder, is neither followed
  nor removed by an erasure or by a move's clean-up.
  `OcptOwnedImageEncoder` makes the two files, sized per kind by `OcptOwnedImageSpec`
  (`ocpt_owned_image_spec.dart`), in an isolate: the picture is turned upright, laid on white where
  it is transparent, resized and encoded. An image heavier than 2 MiB, which every relay accepts
  for one file by default, an older one included, loses quality, then pixels, until it fits.
  The same source gives the same bytes, hence the same digest. The files are **never modified**,
  and removing an asset, or what it belongs to, tombstones the row and leaves them; only the files
  of an erased person are deleted (`sync.md`), and files just written that no row came to name are
  taken back (`OcptOwnedImageStore.keepIfNamed`, which every import goes through). A file that is
  not on this device is a normal state. The eight columns the table gained (`sceneId`,
  `shotId`, `takeId`, `roleId`, `topic`, `contentDigest`, `thumbnailDigest`, `byteLength`) are in
  the version payload, its digest, `applyPayload` and `hydratePreview` like the others, the subject
  and the digests are `ignored` by the conflict policy, and a folded sequence or a merged role
  re-points them. Only the rows travel in a version, never the files.
  **A row may still be a reference**, one made before the app kept its own copy and not copied
  since. **Which address a
  device may follow is one rule**, `OcptReferencedFileAccess` (`lib/managers/projects/services/`),
  loaded once per read and asked before the disk is touched, since on Windows merely testing
  `\\server\share` sends the user's credentials: a file the app owns always; an absolute address in
  a project never shared, whoever signed it, or when the `path` stamp of `row_field_versions` is
  this device's own or absent, **and never so in a project this device joined**; otherwise only a
  file that lies inside its own asset's folder, `assets/<assetId>/` beside the project file, as
  written and once both are resolved (`ocptForeignAddressWithin`: on Windows the forms that may open
  a server, a device or a root without its drive are refused, and the form compared is the one
  read), which is where a join and an import unpack. Anything else is the empty path, a missing
  file. Every `OcptAssetRef`, `OcptAssetImageFiles`, export, package and copy goes through it; a new
  installation is a new device id. **A project is shared once and for all**: it holds a
  `sync_pairings` row or a `sync_relay_cursors` row, and stopping a share leaves the cursor, which
  `forgetRelay` zeroes and never deletes.
  **A joined project is told by the device's own settings**
  (`MixinOcptJoinedProjects` of `OcptPropertiesManager`, `OcptJoinedProjects`: `JOINED_PROJECTS`,
  each entry a path, a relay-side project id and the ids of the project's screenplays, any one
  matching; no cap, and removing a recent project leaves it), since nothing in a received file is
  evidence of who wrote it. The screenplay ids are the key that outlives the share and a rename made
  outside the app: no change received removes a screenplay or alters an id. The join writes
  the entry before the project's file is unpacked and fails, leaving nothing, when it cannot; a
  join that fails later takes it back;
  `pairExistingProject` and `alreadyHere` write none. A move carries the entry to the new path
  before anything opens the copy; `openProject` records where a project stands, and its screenplays,
  when its path, its relay id or a screenplay id matches; `createProject`, a package import and a
  join at a path take it from whatever stood there, the ids staying. A damaged stored list counts
  every project as joined, and stays so once written again; a storage that fails to read is asked
  again, and nothing is written while it fails. `unpairProject` records the screenplay ids once
  more. The services are handed `loadJoinedProjects` as they are handed the device id (ADR 0046).
  **No other replica writes an address under this device's name.** A changeset states the author of
  each stamp itself, so the merge empties an incoming `assets.path` that is an address and claims
  this device (`OcptMergeService`), unless the row already holds that very address as this
  device's own; a join empties the addresses outside their asset's folder that the snapshot gives
  to this device or to nobody (`OcptSyncJoinOps`); and a decision about a conflict never writes an
  address (`OcptFieldConflictOps`).
  **Opening a document** (`OcptDocumentOpeningService`, `OcptProjectsManager`'s): the default
  application on a desktop, the share sheet on a phone or a tablet, and only a file whose path on
  this device ends with an admitted extension. An owned file is named after its digest, so what is
  handed over is a copy under its label cleaned by `ocptReadableFileName` (no separator, control or
  reordering character, leading dot, Windows device name or trailing dot, 180 bytes at most, the
  extension always the file's and never the label's; the name on the disk when the label gives
  none). The project's own file is never handed over: when the copy cannot be made, the opening
  fails. Those copies hold personal data: they sit in folders of their own in the temporary
  directory, which on Linux and macOS are made readable by this user alone (mode 700) before the
  file is copied in, the opening failing when that cannot be done. A folder whose file was not
  opened goes at once, the others when the project closes and when the app starts. On Linux the
  launcher answers success even when no application handles the file, so `canLaunchUrl`, which asks
  for the file's default handler, is asked first.
  `OcptReferencedFileAdoptionService` turns such rows into owned ones, on any device that may:
  photos of people, locations and elements, boards and underlays reduced with a thumbnail,
  documents and receipts copied as they are. It takes the files already in `assets/<assetId>/`
  (only those whose bytes are the ones their name stands for), else the file the address names
  when this device may follow it and has it, else the row is left alone and tried again at the
  next opening, as is one too big, of a type the project takes none of or unreadable. The same row
  is updated in place (`path`, the digests, `byteLength`, and `label` with the original's name
  when empty); `id`, `kind`, `addedAt` and `sortKey` do not move, and the user's file is only
  read. The files are written first and the row after, in a transaction that checks it is not a
  tombstone and still holds the same address; otherwise the files this run wrote are taken back.
  `ocptAdoptReferencedFiles` runs it, never awaited, when the workspace opens a project (after its
  sync session started) and after a version restore. Runs go one at a time (a second one waits,
  then finds what the first left).
  Each file is checked against the open project before and after it is read, and the row is read
  again in the writing transaction, so that one removed or replaced meanwhile is not written.
  **A version keeps the copies**: where it names a row by an absolute address and the row exists,
  restoring or previewing it keeps the path, the digests and the size the row has
  (`OcptProjectVersionsOwnedFilesOps`). A preview is also given the working copy's pairing, its
  relay cursors and the stamps of the asset paths, so that it follows the same addresses.
  The copies are announced to the other devices in groups, one group after another, and the open
  modes read again: at the end of the run and at most once every five seconds along it, so that a
  run over many pictures does not push them one by one. A preview does not stop it: it writes the
  project file.
  The copy is nobody's edit: its tick is recorded as the engine's (`sync_quiet_ticks`, `sync.md`),
  without which a device replacing or removing the picture meanwhile would be shown an edit meeting
  a delete, and two different files under one path (rows with no stamp of their writer, or files of
  the project folder) an overwritten `path`. It does change the rows a
  version holds, so a project reads as modified since its base version once its pictures are
  copied.

- Erasing a person (`local_erasures`): deleting a person writes the tombstone **and blanks their
  personal columns**, so the file stops holding a phone number, a home address and an allergy for
  someone who asked to be removed. Versions cut across that — a payload captured earlier still
  holds a full copy — so the erased ids are kept in `local_erasures` and the **restore path scrubs
  on decode** (`OcptProjectVersionsPayloadOps.scrubErasedPeople`, reading the list fresh from the
  database so an erasure recorded *after* a version was taken still binds): versions stay
  byte-identical (the codec never rewrites a stored payload), and the working copy never
  resurrects an erased person. The scrubbed row is blanked and tombstoned rather than dropped —
  `elements.ownerPersonId`, `assets.personId` and `locations.contactPersonId` may still point at
  it. **`roles.personId` does not**: erasing a person uncasts every live role they played
  (cleared and stamped, in the same transaction), and the scrub does the same to a restored
  payload and to the stored versions of a portable package (`ocptScrubErasedPeopleFromPayload`),
  so no reader counts a part as cast for somebody who no longer exists.
  **Their `assets` rows are blanked too, path and label**: an absolute path
  routinely names the person (`…/cession-droits-Jean-Dupont.pdf`) and always says where a
  photograph of them sits, so tombstoning the row without emptying it would leave the leak open.
  **`OcptProjectVersionsPayloadOps.scrubErasedPeople`, `OcptPeopleService.deletePerson` (with
  `OcptAssetsService.erasePersonAssets`) and `ocptScrubErasedPeopleFromPayload` implement the same
  erasure from three starting points and must be kept in step by hand**: a column blanked by one
  but not the others reopens the leak.
  **`role_candidates` joins that rule**, being the first *link* table to hold something about a
  person rather than only ids: its `notes` is what somebody wrote about them at an audition, so
  erasing a person blanks it and tombstones the row, in all three implementations
  (`eraseCandidaciesOfPerson`, `scrubErasedPeople`, `ocptScrubErasedPeopleFromPayload`) — and the
  test walking every key the codec writes for a person is what catches a miss.
  **`task_assignees` joins it too** (`ocptPersonOwnedColumns`): the row is the person's, so erasing
  them tombstones it, and it holds nothing to blank.
  `shooting_block_candidates` does **not** join it: the link carries no `personId`, pointing at a
  candidacy rather than at a person, and it drops out on its own once that candidacy is tombstoned.
  A row belonging to a location or an element is nobody's personal data and is left alone by both.
  **A fourth place keeps it in step on the merge path** (ADR 0037): the erasure writes a
  `person_erasures` fact, and `OcptErasureScrub` (which owns `personErasureCompanion`, the blanked
  `people` row) blanks again, from the facts alone and after a changeset that touches what an erasure
  concerns, the row of an erased person (a concurrent edit may have brought a value back), the rows
  only they own and the roles cast with them, and empties and tombstones the conflicts and decisions
  about them or holding their id in a kept value. A person row tombstoned by a version restore is
  not erased. Every replica records the facts in `local_erasures`.
  **Their files go too** (`sync.md`, "The files of erased people"): the rows keep their digests,
  which say which blobs held the files, and `OcptErasedFilesService` sweeps the folders. A package,
  and so the copy a joiner gets, carries none of them.
  **The bytes go too**: every connection that writes a project file runs with `secure_delete`, so
  that blanking a row leaves no copy of it in the free space of the file. A deletion made before
  this leaves its bytes there until the space is used again.
  That list is a table for the same reason `project_versions` is one: parked in
  `project_info.settingsJson` it would be captured, hashed and written back by any restore, which
  would forget the erasure and resurrect the person in one transaction. `local_erasures` is
  therefore local — no tombstone, no `sortKey`, no stamps, never captured, never hashed, never
  restored.

- The portable project package (ADR 0021): a `.ocpt` holds no bytes of any asset (ADR
  0013, 0046), so a project *sent* to somebody as that file alone arrives with no picture or document.
  A **package** is what travels instead: one zip, extension **`.ocptz`**, holding `manifest.json`, `project.ocpt`
  (fixed name, the display name living in the manifest) and `assets/<assetId>/<file name>`, written
  and read by `OcptProjectPackageService` (`lib/managers/projects/services/`) through
  `package:archive`, streamed to disk (`ZipFileEncoder`/`InputFileStream`) and never assembled in
  memory. The manifest is versioned by **`packageFormat`** independently of the schema: an older
  manifest is upgraded on read (`_packageManifestUpgrades`, empty at format 1) and a newer one
  refused (`OcptProjectPackageStatus.unsupportedPackageFormat`) — the same seam
  `OcptProjectVersionCodec`'s `payloadFormat` keeps, though the codec's own upgrade ladder was
  squashed away with the schema (ADR 0029).
  **Everything on this path works from a file path and never from an open database**, and nothing
  in the service opens the project through drift: one code path therefore serves a project open in
  a mode and a project card on the home page, and a package built from an older file does not
  migrate it on the way out.
  The `.ocpt` inside is produced by **`VACUUM INTO`** from a **read-only** connection — one
  consistent file out of an open database, the WAL folded in, `user_version` preserved — so an
  export never writes the user's own file, not even to checkpoint it.
  A file that is **gone** never blocks anything: `scanAssets` stats every live `assets`
  row first (one this device may not follow counts as gone and is not asked of the disk; the copy
  sent when sharing applies that rule even to a project not yet shared), the caller asks
  through `OcptConfirmDialog` with the count and the labels, and continuing records those rows in
  the manifest's `skippedAssets`, which the **import reports again** as the project lands. A
  packaged row that still holds an address is rewritten to its entry inside the archive and back to
  an absolute path on import; a skipped one keeps the path it always had, so either end can name
  what is missing. **A file the app owns travels at its relative path**: the image and its thumbnail
  of an owned asset are added to the archive under the very path the row holds, the manifest entry
  says `owned`, and the import leaves the row alone instead of rewiring it onto an absolute path,
  since the files land beside the unpacked `.ocpt` exactly where the row points. A photo whose image
  is not on the exporting device still sends the thumbnail that is there: it is listed as left out
  all the same, and counted among neither the packaged nor the imported assets. Unpacking first
  drops every trigger and view of the database (`OcptProjectSchemaOps`, ADR 0046), a join's snapshot
  included. An import unpacks into `<parent>/<name>/<name>.ocpt`, `<name>` being the project name
  made safe for a file name, unless the parent the person picked is itself an empty folder of that
  name: it is then filled directly (`<parent>/<name>.ocpt`) rather than given a twin inside it. That
  folder is theirs, so a failed import empties it of what it wrote and never deletes it; a folder
  the import created is deleted whole. The home page names the folder the project file landed in
  through a notice, carried
  over to the workspace by the app's root messenger. Moving a project (`OcptProjectMoveOps`) copies
  the asset folders its rows name to beside the new file before anything is swapped. Once the move
  has succeeded, each old file the destination now holds a file of its own for is deleted, then the
  folders left empty, never recursively: a link, a folder reached through one and a file both sides
  reach (a linked directory, a disk that ignores the case) are left as they are. What already sits
  at the destination is not the move's: an owned file there with the same bytes is the same file
  (they are named after their content and written once) and is left as it is, a different one under
  the same name makes the move fail, and a failed move takes back only the files and folders it
  created, a folder only while it is empty. `project_versions` travel **scrubbed**: on the staged
  copy alone, every stored payload is rewritten with the erased people taken back out
  (`ocptScrubErasedPeopleFromPayload`, `lib/models/rules/`, the third implementation of the erasure
  rule after `OcptPeopleService.deletePerson` and `OcptProjectVersionsPayloadOps.scrubErasedPeople`,
  and the only untyped one — a package may be built from a file at any schema version, so it reads
  the payload's own keys; a test walks every key the codec writes for a person and fails unless this
  one classifies it), `content_digest` nulled on the rows actually touched, and `local_erasures`
  emptied. Everything the mode side needs is
  `MixinOcptProjectPackageBloc`/`MixinOcptProjectPackageState` (`lib/ui/pages/workspace/blocs/`),
  mixed in beside `MixinOcptProjectVersionsBloc` and declaring the **same
  `flushPendingProjectWrites` hook**, for the same reason: the package is built from the file on
  disk, so a debounced field edit has to reach it first. `OcptHomeBloc` mixes it in too, for a
  project card's `Export…` with nothing open. See `exports.md` for where the two gestures sit in the
  UI.

- Opening a project file from another build (ADR 0022): **no `.ocpt` reaches drift before it has
  been read.** `OcptProjectFileCompatibilityService` (`lib/managers/projects/services/`) probes it
  through raw `sqlite3` opened **read-only** — `PRAGMA user_version`, plus
  `project_info.app_version_at_creation` and `project_info.migrated_by_app_version` when
  `sqlite_master` says that table is there — and answers an `OcptProjectFileCompatibility`
  (`lib/models/`) whose `verdict` is `current | older | newer | unreadable | foreignDevBuild`. The
  probe also takes the running build's own `appVersion`, because ADR 0029 makes the gate compare a
  **pair**: the file's schema version *and* the app version that last wrote it, against this build's
  schema *and* version. `OcptProjectsManager.probeProjectFile` is that probe and the file-format gate
  in `OcptProjectOpenOps` (which `openProject` runs) is what acts on it, **before** the currently open
  project is closed, so a refusal never costs the user the project they already had. A
  **newer**-schema file is refused with
  `OcptProjectStatus.newerFormat` — not opened, not touched, not added to the recent list, since
  handing it to drift stamps its `user_version` back *down* while leaving the newer build's tables in
  place. A file at this build's **own** schema but last written by a **pre-release build that is not
  this exact build** is refused just the same, as `foreignDevBuild` /
  `OcptProjectStatus.foreignDevBuildFormat`: its shape is not guaranteed to match the frozen release,
  the one corruption ADR 0029 exists to prevent — while two stable builds sharing a schema, or the
  same build reopening its own file, open normally. An **older**-schema file returns
  `OcptProjectStatus.migrationRequired` unless the caller passes `allowMigration: true`, and
  `current`/`unreadable` open exactly as they did before the gate existed. The default of `false` is
  deliberate: forgetting the gate fails as a refusal, never as a silent migration.
  The migration is confirmed by `OcptConfirmDialog` like every other irreversible action, worded by
  the *page* (`OcptHomePage._stateFileCompatibility`) and never by the bloc; it names the two format
  numbers and **where the copy will be kept**, and when *this* build is a pre-release
  (`isRunningBuildPreRelease`) it warns that migrating with a development build is at the user's own
  risk. Both refusals — the newer file and the foreign development build — are stated by
  `OcptProjectFileNewerDialog`, which picks its title and message from the verdict and, for a
  development build, names the build that wrote the file.
  The copy is `<name>.backup-v<n>.ocpt` beside the original (a counter appended rather than an
  existing backup overwritten), taken with `VACUUM INTO` from a read-only connection, at the very
  path `OcptProjectFileCompatibility.suggestedBackupPath` named — the promise and the write cannot
  drift apart — and **no copy means no migration**: a backup that fails to write turns the open into
  an `ioError`. The extension is kept on purpose, a backup being a file the older build can still
  open. Every door into a project file goes through this gate — the home page's `Open…`, a recent
  project card, and the landing of an imported package — and **exporting deliberately does not**: a
  package carries the file at whatever format it is in, and the recipient's own gate is what states
  the migration. The version *preview* and the *restore* are untouched too, hydrating an in-memory
  database from a payload the codec already version-checks.

- How a recent project is shared, on its home card: the same reload that probes each file's
  format asks `OcptSyncManager.probeProjectSharing` (`OcptSyncFileProbeOps`, which `OcptSyncJoinOps`
  shares its read with) how it is paired, again straight out of the file, read-only, never through
  drift. The answer is `OcptHomeRecentProjectEntry.sharing` (`OcptProjectSharing`: `none`,
  `hosted`, `synced`) with the project's relay-side id, and a missing, unreadable or unpaired file
  is `none`. A paired project is **hosted** when `<project>.relay.sqlite` sits beside it **and** its
  pairing address is a loopback one (hosting pairs with `localhost` and leaves both behind when it
  stops), and **synced** otherwise — either fact alone misreads a project once hosted here and
  since switched to a remote relay (store left behind) or a loopback address with no store. A
  project joined from another device and one shared through a remote relay are not told apart. The
  card (`OcptProjectCard`) draws a pill at the bottom-right of its poster, `Hosted` or `Synced`;
  a hosted one carries a dot that is green while `OcptHomeState.onlineHostedProjectId` — fed by
  `OcptRelayHostManager.stateStream` through `OcptHomeRelayHostChangedEvent`, and read once at each
  reload because that stream never replays — equals the entry's relay-side id, grey otherwise.

- Where a project's file lands, and moving it: a new `.ocpt` is **never written silently**.
  `OcptProjectsManager.createProject` refuses outright with `OcptProjectStatus.fileAlreadyExists`
  when `filePath` already names a file — nothing created, nothing touched, not even the project
  already open — so every caller resolves a path through one of two doors first. On desktop, `New
  project` and importing a screenplay each show the native save-file dialog
  (`OcptSaveLocationService.pickSaveLocation`, `lib/managers/export/services/`), suggested
  `<name>.ocpt` inside `OcptProjectsManager.suggestedProjectsDirectory` — the folder
  `OcptPropertiesManager.lastProjectsDirectory` remembers from the last dialog that actually landed
  a project there, or `getDefaultProjectsDirectory` (Documents/OpenCineProdTools) the very first
  time, or again once a remembered folder has been deleted from under the app; cancelling either
  dialog creates nothing. On Android/iOS, where `file_selector`'s `getSaveLocation` has no
  implementation at all (ADR 0009), `OcptProjectsManager.freeNewProjectFilePath` resolves a free
  name with no dialog instead — `Name.ocpt`, `Name (2).ocpt`, … (`ocptFreeFilePath`,
  `lib/models/rules/`) inside `newProjectsDirectory`, the application's own documents directory.
  Importing a project package asks for no folder there either, since the app may only write in its
  own: it is unpacked inside `newProjectsDirectory`, in a numbered folder when one of its name is
  taken, and no notice names that folder. **A picked file is never opened where it is on a phone
  or a tablet**: the system hands over a copy in the app's cache, which it may empty at any time,
  so `Open…` first copies it into a folder of its own there (`copyIntoNewProjectsDirectory`). A
  project brought in by either door that does not open in the end — the migration question
  declined, a refusal, a failure — is taken back off the device
  (`OcptHomeState.broughtProjectPath`), since no card would show it; and a **shared** project a
  recent card already holds is not brought a second time, that one opening instead with a notice
  (`alreadyOnDevice`): two copies of one shared project must not live on one device. **Nor is its
  extension trusted**: Android renames that copy after the type its provider states, and a type no
  provider knows — a `.ocpt`, a `.ocptz`, a `.fountain` — comes back as a `.bin`. The three doors
  that take the app's own files (`Open…` and the two imports) pass `isExtensionReliable: false` to
  `openSelectorIgnoringCase` there and tell from the content what the file is, while a refused
  file or a selection that failed is always stated: only a cancelled dialog is silent. Joining a
  shared project mirrors the same split: a native folder picker on desktop, `newProjectsDirectory`
  with no dialog on mobile — the joined project creates its own sub-folder inside whichever parent
  that names, unless that parent is an empty folder already named after the project, which it
  fills directly; a parent that already holds the project's file is the taken destination, and the
  joined copy goes into a numbered folder beside it, never inside. `OcptProjectsManager` itself
  writes nothing there.
  Moving the current project (`OcptProjectsManager.moveCurrentProject`, the project settings page's
  own `Project file` card) is a copy-then-swap, never an in-place rename: `VACUUM INTO` runs on the
  still-open `fileDatabase` straight onto the new path (needing no connection closed first, and
  folding the WAL in exactly as the portable package's own export does), the copy is opened and its
  `project_info` row read back to prove it is a real project, only *then* does `currentProject` swap
  to point at it, and only after that does the old connection close and the old file (with any
  `-wal`/`-shm` companions) get deleted — a failure before the swap deletes the half-written copy and
  leaves the original untouched, and a failure deleting the old file afterwards is logged, not
  reported, the move itself having already succeeded. A `<name>.relay.sqlite` sidecar an in-app-hosted
  relay left beside the project (`sync.md`) travels along the same way, renamed first and
  copied-then-deleted as a fallback across filesystems. A move that would put it where a sidecar or
  one of its `-wal`/`-shm` already sits is refused (`fileAlreadyExists`) before anything is written:
  either may hold what a relay alone received, and a companion must never meet another database.
  **The manager itself never checks whether
  in-app hosting is currently online for the project being moved, nor touches a running sync
  session** — it is a dependency of both `OcptSyncManager` and, through it, `OcptRelayHostManager`,
  and may never import either (`AGENTS.md`, "Dependencies never reference their dependents"); those
  two checks, and stopping/restarting the sync session around the swap, are `OcptProjectSettingsBloc`'s
  own job, mirroring `OcptWorkspaceBloc._startSyncSessionIfPaired`'s start path. Every one of
  create/import/join/move remembers its own parent folder as the next dialog's suggestion, and a
  move updates the project's recent-list entry to the new path in place, keeping its position.

- The `Versions` dock tab (`OcptProjectVersionsPanel`/`OcptProjectWorkingCopyCard`/
  `OcptProjectVersionCard`/`OcptProjectVersionCreateDialog`, `lib/ui/pages/workspace/widgets/`) is
  the one panel of the dock that is about the **project** rather than the mode showing it, so it is
  hosted by every mode's dock (each mode's own `…RightDockTab.versions`) and built from
  `MixinOcptProjectVersionsState` alone. That state, the events and the handlers all live in
  `lib/ui/pages/workspace/blocs/` as `MixinOcptProjectVersionsBloc` +
  `MixinOcptProjectVersionsState` (the `MixinActThemesBloc` idiom): a new production mode gets the
  tab by mixing both into its **mode bloc** and answering the two hooks the mixin can't know —
  `flushPendingProjectWrites` (which runs the flushers its view blocs registered: a pending
  autosave/field edit must reach the working copy *before* a
  preview swaps the database out, or it would land in the previewed version's in-memory one) and
  `reloadFromProjectDatabase` (entering or leaving a preview replaces
  `OcptOpenProjectModel.database`, so whatever the mode shows is read again from it — and that
  reload **must** emit `previewedVersionId`, read from `OcptProjectsManager.currentProject`, in the
  same state as the data it just read, or the mode draws one frame of a version's content with the
  working copy's editing affordances still on it). A mode also decides *when* the working copy is
  worth re-reading, by dispatching `OcptProjectWorkingCopyRefreshRequestedEvent` — the modes do it
  on opening the `Versions` tab and on a save landing while it is already open, and the mixin
  throttles that path to one capture every 2 s, since it reads the whole project; the captures that
  follow an operation which just changed the project are never throttled.
  The panel reads top-down as **the present, then the sealed history**: `OcptProjectWorkingCopyCard`
  is the first entry and is not a `project_versions` row at all — the live counters, whether the
  content still matches the base version, and `Create a version`, which is the working copy's own
  action rather than the panel's. It is absent while a preview is up (`workingCopy` is null then,
  and a capture is refused: it would read the project file, i.e. a state the user isn't looking at).
  Underneath, a version card is clicked to enter a version's read-only preview and clicked again to
  leave it. The three answers a card can ask for — `Delete`, `Restore this version` and `Rename` —
  are given **inline inside the card** rather than through a dialog, one at a time (the first of
  the two holders of that standing exception to the confirm-dialog rule — the project dictionary
  dialog's own per-row removal above is the second)
  (`versionPendingDeletionId`, `versionPendingRestoreId`, `versionPendingRenameId`); the restore's
  question is the one place saying the page setup comes back too and the replaced state is kept. The
  previewed version's card may be restored (the obvious next move after reading it) but not deleted
  (the preview reads a database hydrated out of that very row). Restoring flushes the mode's pending
  writes first, then reloads the mode *and* the list, since a restore changes both. The one name it
  mints (`Before restoring <name>`) is localized by the page and travels on the event: no bloc or
  manager here has a `Tr`.

- Read-only preview across the app: `OcptOpenProjectModel.isReadOnly` is the source of truth, and
  `MixinOcptProjectVersionsState.isPreviewingVersion` is the copy of it every mode's widgets are
  built from (`previewedVersion` resolves the row itself out of the list already in state, so the
  banner names it without a second copy). A previewed version is laid out with
  `OcptOpenProjectModel.previewedPageSetup` — the setup it was captured against, rendered with and
  **never written**, since the margins half of it is an app-wide preference. The screenplay mode
  renders `OcptEditorPreview` in the centre in *both* editing modes rather than a read-only editor
  (a second super_editor rendering path — `SuperReader`, its own stylesheet, its own title-page
  components — would have to be maintained forever), so the right dock's preview tab doesn't exist
  then either — `OcptEditorState.isPreviewTabAvailable` is the single predicate for "the centre
  already is the formatted screenplay", true of the styled mode and of a preview alike, and the
  existing auto-close/restore dock transition follows it.
  **Every affordance that writes is withheld rather than disabled**, everywhere in the app: a
  creation footer, a picker, a field, a delete action, a menu entry that rewrites. What only reads
  stays — the exports, every panel and statistic, the searches, the agendas, the computed times, a
  click that merely selects — and a panel that is **entirely computed needs no handling at all**:
  `Convocations`, the positions matrix, the presence grid and the `Alerts` panel offer nothing to
  withhold, so they draw identically either way.
  Widgets express it as a **null callback** (`onChanged`/`onToggled`/`onSelectRequested`… nullable,
  Flutter's own "no callback, no affordance" idiom), which is often enough to withhold a whole path
  at once — nulling the breakdown's word click closes the entire tagging gesture, no anchor being
  able to open. A composite panel (`OcptShotInspectorPanel`, `OcptShotListRemovedCharacterBanner`,
  each of the resources mode's four sheets, the breakdown's two inspectors, the floor plans view's
  own `OcptFloorPlanCanvas`) takes an `isReadOnly` flag instead and hands its own parts the null
  callbacks, so a control added later can't be gated in one place and forgotten in the other. A
  control that would otherwise vanish into nothing is
  rendered as **plain text** instead (the schedule's minute fields and anchor menu), and a band
  whose contents are withheld keeps its title so a previewed slot with nothing in it still reads as
  the empty band it is. Entering a preview additionally clears every *pending* write state a mode
  holds — the breakdown's open tag anchor, its popover range, every debounced field edit — so no
  half-started gesture survives into a version's read.
  `OcptWorkspaceReadOnlyBanner` carries the two ways out of a preview: `Start from this version` (a
  plain restore of the version being read, which asks nothing further — the banner is that question,
  and `OcptProjectsManager.restoreProjectVersion` leaves the preview on its own before writing
  anything) and the filled `Back to the current version`.

## Conflicts in the modes

Every mode mounts the same few seams, and none of them reads another mode. `OcptConflictRowMark`
marks a row, with `mode` for a row that shows a container: the mark then counts what the object
holds that the mode edits (`OcptConflictsState.openWithin`, rolled up once per state by
`ocptConflictRollUp`, a deleted object never keyed, its nearest live container carrying the mark).
`OcptConflictInspectorGroup` sits at the top of the content an inspector or a sheet scrolls, never
pinned above an `Expanded`. A field of a long text tints its label and border through
`OcptConflictFieldTint` (typing never touches it: it reads the conflicts, not the text). A mode
wraps itself in a conflict host built from `OcptConflictFlusherScope`, which has the conflicts bloc
write what the mode holds unsaved (and what rows keeping a local copy hand over,
`ocptRegisterEditHandover`) before it writes a decision, and `OcptObjectRevealHost`, which hands an
`OcptObjectRevealRequest` to the mode once loaded and consumes it; a request for another episode
remounts the mode on that episode first. The host then holds an `OcptRevealTicket` for three
seconds, which the lists of the mode (`OcptRevealScrollTarget`, `OcptRevealAnchor`) read to scroll
the object into view, a row that is not built included (`sync.md`). A text field shows a value
changed elsewhere without moving its caret (`ocptShowExternalText`).

## The help of a mode

A mode may carry a short help that opens by itself the first time the mode is opened on a device,
and again whenever the user asks. The common part knows no mode: `OcptModeHelpDialog`
(`lib/ui/pages/workspace/widgets/`) takes a list of `OcptModeHelpPage`s, each a drawing, a title
and a sentence or two, and offers the position dots, Previous, Next, `Skip` (hidden on the last
page), `Done` (the last page), the swipe, the arrow keys and Escape. It also holds the checkbox
`Don't show the help when a mode opens`, which acts at once. It closes through
`OcptRouterManager`, like every dialog. The drawings are a mode's real widgets, wrapped in
`IgnorePointer`, `ExcludeFocus` and `ExcludeSemantics`, so no gesture reaches them and a screen
reader never reads a picture; the page scrolls when the text size leaves it no room, and the
buttons never leave the screen.

`OcptModeHelpBloc` (`lib/ui/pages/workspace/blocs/`, built by the mode, one per opening) decides
*when*. `OcptModeHelpHost` wraps the mode's content, below its loading spinner, and sends it
the mode's verdict once, after the first frame: the help opens by itself only if the mode says it
may, the automatic help is on, the mode is not already marked seen, and no other route covers the
mode. A mode that says no (a read-only preview, a sheet open, nothing yet to describe) leaves the
mode unseen, so the help waits for the next opening. Closing the dialog in any way marks the mode
seen. A request from the menu opens it whatever the preference and the seen modes say.

The two writes the dialog leaves behind (the checkbox, the seen mode) are made by
`OcptModeHelpDialogBloc`, which the host creates for each opening and closes only once the close
is written: they do not depend on the mode bloc, so rebuilding the mode under the open dialog loses
neither. Unticking the checkbox in the dialog only undoes the tick, and clears no seen mode,
while the settings switch clears them, on purpose. An automatic request is checked again when it
reaches the host's listener (the route is still the current one and the mode still says yes),
otherwise it is dropped without marking the mode seen. The dialog is as high as its tallest page at
the current width and text size (invisible copies of the pages measure it), the same on every
page so the buttons stay put, and no higher than the window allows, where a page scrolls. A turn
asks for a target page, so quick presses are not lost; with reduced motion the pages jump and the
dots do not animate. The title is a header and the position a live region. A mode builds its pages
from the dialog's own context, so that the pages follow a window resized while the dialog is open,
even when their number changes: the dialog then keeps the page shown, found among the new pages by
its title (a page inserted before it does not change the page under the reader), and failing that
the same position, or the last one.

Both preferences are local to the device, in `OcptPropertiesManager`, never in the project file:
`modeHelpAutomatic` (absent means on) and `modeHelpSeenModes` (a set of `OcptWorkspaceMode`). The
settings page's `Help` section holds the switch that turns the automatic help back on; turning it on
also clears the seen modes, so each mode shows its help again at its next opening, which its
sentence says. A mode with no pages mounts no bloc, no host and no menu entry. A mode wires its
pages by handing the host a `pagesBuilder` and an entry `Help for this mode` among its
`overflowEntries` (the workspace's `⋮` menu, on the phone layout as well as on the wide one). The
budget and production modes are the exceptions, since they add no entry of their own to the `⋮`
menu: each asks for its pages by a button at the top of the `Help` tab of its right dock (the tab
`onHelpRequested` opens, which a read-only preview leaves offered), and mounts the bloc and the host
all the same.

Four small widgets serve the drawings of every mode (`lib/ui/pages/workspace/widgets/`):
`OcptModeHelpKeyCap` draws a key of the keyboard, `OcptModeHelpPopup` a menu surface for popup menu
items, `OcptModeHelpFixedText` keeps a drawing at the size it was laid out for, whatever the
system's text size, so that a large text scale cannot overflow a picture, and `OcptModeHelpFramed`
adds to it an inner margin and a clip to the rounded border of the dialog's frame, so that no
drawing, whatever its width, sticks out of a corner (a drawing that has a margin of its own passes
none). Each mode wraps its drawings in `OcptModeHelpFramed`, except the on-set mode, whose drawings
are laid out for the frame as it is.
