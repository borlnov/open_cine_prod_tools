<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# Architecture — the shot list mode

The découpage: the shot table and its inspector, the storyboard's ordered panels, the floor plan a
Resources set carries across its three scopes, and the mode's two newest documents.

## The table and the inspector

- The mode lives in `lib/ui/pages/workspace/modes/shot_list/` and reads the **selected episode**
  (ADR 0019): `OcptShotListService` owns the three shot list tables — `shots`, `shot_characters`
  (keyed to `roleId`, not a free name, since ADR 0030: a shot's characters are the production's own
  roles) and `shot_coverages` (the scenario-coverage ranges `OcptShotCoverageDialog` draws and
  `exports.md`'s scenario coverage PDF prints). A shot's code is `<sceneNumber>/<rank>`, split and
  joined by `lib/models/rules/ocpt_shot_code.dart` (`schedule.md`), and its `position` is a
  read-time rank, never a stored order of its own — see "Sound only" below for the second series a
  sequence can hold. The **table** view lists every shot grouped under
  its sequence, the shot list's own status pill, size, framing, camera move, lens, recording format
  and a difficulty dot per axis as its own columns (`Columns ▾` picks which show), each cell writing
  straight through except the free-text fields, which ride the sheets' own 2 s autosave debounce.
  The **inspector** (`OcptShotInspectorPanel`) is the sheet for the selected shot: the same
  free-text fields as read-write inputs, the cast chips reading the production's whole cast rather
  than the screenplay alone (`OcptShotCharacterChips`, ADR 0030), the coverage ranges and the
  difficulty rating control (`OcptShotDifficultyRating`, four axes — set, camera move, acting,
  sound). The mode's own workbook (`OcptShotListXlsxExportService`, ADR 0008) and the scenario
  coverage PDF are described in `exports.md`; nothing about either changes here. What follows is
  what the table never showed: the two other centre views this file exists to record.

- **The mode is one mode bloc and six view blocs** (ADR 0034; `foundations.md` states the idiom and
  how to split another mode). `OcptShotListMode` builds `OcptShotListBloc` first and every view
  bloc after it with `lazy: false`, and the files sit beside it in
  `lib/ui/pages/workspace/modes/shot_list/`.
  - **The files.** The events are one sealed hierarchy per domain (`events/shot_list_workspace_event.dart`,
    `…_shot_event.dart`, `…_export_event.dart`, `…_inspector_event.dart`, `…_storyboard_event.dart`,
    `…_floor_plan_sets_event.dart`, `…_floor_plan_canvas_event.dart`,
    `…_floor_plan_placements_event.dart`), all extending the abstract `OcptShotListEvent` of
    `events/shot_list_base_event.dart` (a sealed class's subclasses must share its library, so the
    common base cannot be sealed); `shot_list_event.dart` only exports them. Each bloc has its own
    state file; `shot_list_state.dart` keeps the mode's fields, constructor, `copyWith` and the
    named copies the bloc calls, and the reads derived on demand
    (`OcptShotListStateDerivedExtension`: the selections, the counters, the role alerts, the
    coverage views, the set a heading suggests) live in their own file, which it re-exports;
    `shot_list_state_delete_targets.dart` holds the reads that decide how far deleting a symbol
    reaches. What a bloc decides without touching the state — which sequence, set or shot a
    reveal or a selection lands on, the symbol lookup, a character symbol's default label — is
    `lib/models/rules/ocpt_shot_list_selection.dart`; the writes that need only domain values are
    service methods (`OcptShotListService.updateTextField`/`updateDifficulty`,
    `OcptFloorPlanService.hideSymbolForScope`/`applyScopeDecision`).
  - **`OcptShotListBloc`, the mode bloc.** It loads and owns every snapshot (the shot list, the
    storyboard, the floor plans, the locations, the set-scope symbols, the roles, the suggestions;
    the reads themselves are `OcptShotListReader`'s), the selection (sequence, shot, set), the
    docks, the right tab, the columns and the centre view, mixes in
    `MixinOcptModeBloc<OcptShotListState, OcptShotListReloadScope>` and the two project
    mixins, and creates and deletes a shot (which change the selection). A shot that has takes
    (`OcptShotListSnapshot.takeCountByShotId`) is not deleted: `ocptConfirmShotDeletion` says why
    in a notice instead of asking (`on-set.md`). `reload` takes a set of
    `OcptShotListReloadScope { snapshot, suggestions, storyboard, floorPlans, locations,
    setScopeSymbols, roles }`; the state carries `reloadEpoch`, `selectionEpoch`,
    `selectionCause` (`OcptShotListSelectionCause`) and `selectionTargetId`. The events a view must
    be able to wait for — selecting a sequence, a shot or a set, `OcptShotListSetAddedEvent`,
    `OcptShotListSetRemovedEvent` and `OcptShotListFloorPlanPlacementChangedEvent` — are registered
    with `onAwaited`. It holds no typed edit of its own: `flushPendingFieldEdits()` (called by the
    mode's own `deactivate()`) and `_flushAllPendingWrites` only ask each view bloc to write what
    it still holds, and the latter then reads the snapshots again.
  - **A write that fails raises the view's `hasWriteError`.** Each view bloc reads the answer of
    its service: on a failure it logs nothing more, reads nothing again, selects nothing and shows
    the SnackBar, and the typed edits it meant to write are dropped, so the action behind a flush
    goes ahead on the value the database holds.
  - **`OcptShotListExportBloc`.** The four exports. It owns the export notice
    (`OcptShotListIoNotice`, in `shot_list_export_state.dart`), asks the mode to write every pending
    edit (`flushAllPendingWrites`, which also reads the snapshots again), then reads those snapshots
    from the mode bloc's state and hands them to `OcptExportManager`.
  - **`OcptShotListStoryboardBloc`.** The selected panel and mark, the annotation tool, the panel
    size and the comments and mark texts being typed (its own 2 s debounce), and the board's writes
    — each followed by `OcptShotListBloc.reload` of the storyboard, so the mode's state holds a row
    before the board selects it. The panels themselves stay the mode's data. It clears its
    selection when the mode says its own moved and drops what the mode's fresh data no longer holds.
    `OcptStoryboardView` and `OcptStoryboardPanelsView` are the two widgets that read both blocs.
  - **`OcptShotListInspectorBloc`.** The shot fields being typed (its own 2 s debounce, and the
    abbreviation deduced from a committed shot size), the difficulty dots, the character chips, the
    scenario coverage ranges with the anchor of the one being drawn, the `Mark as checked` action
    and the cast-wide role changes of the role alert banner; each is written through the services
    and followed by a reload of the scopes it changed. Closing a coverage range writes the range and
    the characters it covers in one transaction (`OcptShotCoverageService.addRangeWithCharacters`),
    and every coverage write reads the shot list again and clears the anchor on a failure too, so
    the screen always shows what the database holds. It clears the coverage anchor on the
    selection moves that have always cleared it (a sequence, selected again or not, a shot
    selected, created or deleted, a fresh load — not a set) and drops a typed field whose shot is
    gone from the shot list. `OcptShotInspectorView` wires `OcptShotInspectorPanel` and the
    coverage dialog to both blocs.
  - **`OcptShotListFloorPlanSetsBloc`.** Creates, links, renames, unlinks and duplicates the
    selected sequence's sets, copies a shot's blocking, imports, frames and clears an underlay,
    walks the focus with `←`/`→`, and holds the set names being typed (its own 2 s debounce), the
    session's view preferences (zoom, hidden layers, hidden cameras and underlay, onion skin,
    metrics), the palette's armed placement and the props the palette offers for the selected
    sequence. Which set is selected stays the mode's (`selectedSetId`): a write that makes one the
    selected set — created, linked or duplicated into the sequence, or the selected one unlinked —
    has the mode read the floor plans (and the catalogue) again and then asks it to move its
    selection, with `OcptShotListSetAddedEvent` or `OcptShotListSetRemovedEvent`, waiting for it.
    The props are read again when the mode loads or selects another sequence, the previous ones
    staying on screen until the new ones replace them, and nothing else the bloc holds depends
    on the selection or on a reload. A reload does keep the selected set among the sequence's own
    (`copyWithReloadedData`): a set linked or unlinked on another device leaves no stale selection,
    the first set of the sequence taking the place of one that went, or of none once the sequence
    has a set, and a set that went moves the selection as removing it here does.
  - **`OcptShotListFloorPlanCanvasBloc`.** The gestures made on the plan: the tool in hand, the
    selected symbol or arrow, the first end of the arrow being drawn, the scope question a shared
    symbol's move, resize or rotation asks, and the character name prompt a placement arms. It
    places, moves, resizes, rotates and duplicates symbols and draws and bends arrows, each write
    followed by a reload of the floor plans before it selects what it wrote. It clears by what
    moved the mode's selection: a different sequence clears the symbol, the arrow, the anchor and
    the scope question; a shot selected or deleted, a set selected or added and a fresh load clear
    the symbol, the arrow and the anchor; a set removed clears those and the scope question, which
    was asked about one of its symbols; the sequence already shown, selected again,
    clears the anchor alone; creating a shot clears nothing. A reload drops a selected symbol or
    arrow the floor plans no longer hold, and a selected symbol a hidden override now masks where
    the canvas looks (`ocptIsFloorPlanSymbolMaskedAt`), but never the scope question or the prompt.
  - **`OcptShotListFloorPlanPlacementsBloc`.** The inspector's Placements group: it deletes a
    symbol or an arrow, deletes a symbol everywhere, masks it for one sequence or one shot,
    restores an override, writes a camera's field of view and reach, and holds the symbol labels
    being typed (its own 2 s debounce), dropping the ones whose symbol the fresh floor plans no
    longer hold. It does not know the canvas bloc, which holds the selection those writes can
    clear: a write that removes or masks a placement asks the mode, with
    `OcptShotListFloorPlanPlacementChangedEvent` (awaited), to read the floor plans again **and**
    move its selection with a cause that names the row (`symbolRemoved`, `symbolHidden`,
    `arrowRemoved`, and `OcptShotListState.selectionTargetId`). The canvas then clears what these
    gestures have always cleared: a deleted or restored symbol drops the selected symbol if it was
    that one, and always the selected arrow (deleting a symbol cascades to the arrows touching it);
    a masked symbol drops the selection, arrow included, only if it was that one; a deleted arrow
    drops the selection only if it was that one. A field of view clears nothing.
  - **The widgets** are one per view, in `widgets/`, and the mode file keeps the shell, the docks'
    wiring, the dock layout controller and **every dialog it asks the user**. `OcptShotListMode`
    builds the blocs, the `OcptWorkspaceShell` and the confirmation dialogs (`OcptConfirmDialog`:
    deleting a shot, an orphaned shot, a role, a panel, a mark, a symbol in its three variants, an
    arrow, an underlay, unlinking a set) and the export options dialogs; a view widget never opens a
    confirmation, it receives a callback (`onSymbolDeleteRequested`, `onPanelDeleteRequested`…) and
    withholds the affordance under a version preview. The views: `OcptShotListSequenceDock`
    (the sequence tree), `OcptShotListCentre` (the role alert banners and the compact `+ Add`
    button around the body), `OcptShotListSequenceBody` (the header and the table, the board or the
    floor plans, or their reading forms `OcptStoryboardCompactBoard` and `OcptFloorPlanCompactView`
    on a narrow window), `OcptShotListFloorPlanSetTabsView` (the set tabs in the header),
    `OcptShotListFloorPlanCentre` (the plan, or the gallery while the sequence has no set),
    `OcptShotListInspectorDock` (the right dock), `OcptShotListPlacementsView` (the Placements
    group), `OcptShotListVersionsPanel`, `OcptShotListReadOnlyBanner`, `OcptShotListStatusBarView`,
    and `OcptShotListViewEffects`, which shows each bloc's write error and the export notice as a
    SnackBar and opens the character name prompt. Each watches only the blocs it draws, so a
    keystroke in the inspector rebuilds the inspector and not the plan.
  - **The canvas.** `OcptFloorPlanCanvas` keeps the placement and tap logic and owns an
    `OcptFloorPlanCanvasDragController` (a `ChangeNotifier`, like the viewport controller) holding
    the live geometry of the drag in progress: the dragged symbol, the underlay's frame, the
    arrow's control point. The drag math is pure functions in
    `ocpt_floor_plan_canvas_gestures.dart`; each handle (the underlay's two, a symbol's resize, aim,
    two field-of-view edges, tip and delete, the restore handle, an arrow's midpoint,
    straighten and delete) and the label editor and the scope bubble is a widget of its own,
    composed by `OcptFloorPlanSymbolHandles` and `OcptFloorPlanArrowHandles`; they only *report* a
    drag, and the canvas settles it into one write when it ends. The two delete handles only *ask*
    (`onSymbolDeleteRequested`, `onArrowDeleteRequested`, both null under a version preview, so the
    handle is not built): the mode answers each with its `OcptConfirmDialog`, the arrow's being the
    one the inspector's Placements group already opens. `OcptFloorPlanView` keys the canvas by the
    set shown, so that a gesture or an inline edit never carries over to another set.

## No sound and sound-only takes

Two columns of `shots` (schema v7, payload format 5) record what a recording without a camera needs.

- **No sound** (`shots.isMos`, a boolean, `false` by default) is a `With sound` / `No sound`
  segmented control at the top of the inspector's Sound section (the sound note follows it and stays
  editable on a shot without sound: playback, a guide track or wild lines still involve the sound
  crew), a muted-microphone mark beside the code in the table and in the sequence panel, and a
  prefix of the sound cell. Switching a shot to No sound writes `isMos` and a sound difficulty of 0
  in the same row, and the inspector bloc keeps the rating the shot had in its state
  (`soundDifficultiesBeforeMos`, by shot id) so that switching back restores it, or leaves 0 when
  nothing is remembered; the Sound row of the difficulty rating shows 0, greyed and withheld,
  meanwhile. It is exported too: the workbook writes it before the sound note
  (`OcptShotListXlsxLabels.mosLabel`).
- **A sound-only take** (`shots.soundOnlyKind`, null for an image shot) is a planned recording of
  lines, ambience, room tone or an effect, with no camera. `OcptSoundOnlyKind` names its nature, and
  its title (the "intitulé") is stored in `shots.framing`, the shot's description column, while the
  shot size cell prints its nature (`ocptShotSizeOrNatureOf`) and the schedule prints nature then
  title (`ocptShotSummaryOf`). It is created from the `+ Add` button's menu (`OcptShotListAddMenu`,
  whose `Shot` and `Sound only` entries carry a camera and a microphone icon; the floating add
  button carries the same two entries), with the ambience nature, which the inspector's selector
  changes afterwards.
- **Check reasons.** A shot that `needsCheck` carries an `OcptShotCheckReason`, which the inspector
  words: the script moved under its coverage, or `addedOnSet`, a shot the on-set mode added during
  the shoot and that is still to be completed. The latter's action reads `Mark as complete`
  instead of `Mark as checked` and clears the flag the same way
  (`OcptShotCoverageService.markAsChecked`).
- **Ties on `sortKey`.** Two shots that two devices created at the end of the same sequence at the
  same time share a `sortKey`, so every reader that orders shots by it breaks the tie on `id`
  (`OcptShotListService.loadShotList`, `shotRowsOfGroup`): the numbering is then the same on every
  replica. The schedule's block reads (`OcptScheduleRows`, `OcptScheduleDaysOps.loadSchedule`) break
  the same tie on `id`, since two devices adding a shot after the current one place their blocks
  between the same two keys.
- **Two ranks.** A sequence holds two series: the image shots and the sound-only takes. Each is
  ranked among its own, in the group's `sortKey` order, by `ocptShotSeriesRanksOf` — computed at
  read time by `OcptShotListService.loadShotList` and never stored, so adding or moving a
  sound-only take renumbers no image shot, and the other way round. `OcptShot.position` is the rank
  within the row's own series, `OcptShot.code` stays language-neutral (`2/3`, and `2/S1` for a
  take) and the displayed words come from `ocptShotCodeLabel`/`ocptShotRankLabel` (`2 · Sound only
  1`), which take the words as an argument: `ocptShotCodeLabelOf(tr, shot)` in the UI and a
  `soundOnlyWord` field of the call sheet, shooting plan and workbook labels objects (the shot list
  workbook and the shooting plan also carry the nature words, `soundOnlyKindLabels`). A conflict's
  place holds the neutral code alone, which `ocptSoundOnlyCodeLabelOf` turns back into the words.
- **The inspector** keeps five things for a take — its nature, its title, its characters, its
  planned duration and its sound note — and withholds the camera fields, the difficulty rating, the
  storyboard group, the floor plan and the scenario coverage rather than disabling them.
- **What counts a shot.** Everything that is about the camera reads `OcptShotSequence.imageShots`:
  the coverage layout and PDF, the storyboard, the floor plan views and PDF, the status bar's camera
  counts, the neighbour lookups and the suggestions lists (which exclude takes through a filter on
  `soundOnlyKind`). `shotCount`, `averageDifficulty`, `shotsLeftToShoot` and the snapshot's
  `totalShotCount` count image shots only, `soundOnlyCount` and `totalSoundOnlyCount` count the
  takes. A take is planned like any shot (`schedule.md`) and the workbook and the shot list's own
  documents print the takes at the end of their sequence, after the image shots.

## The three centre views and their shared chrome

- A segmented switch in the centre header (`OcptShotListCentreHeader`, built on the generic
  `OcptViewSwitch<T>` the breakdown mode's own header switch shares) picks one of
  `OcptShotListCentreView { table, board, floorPlans }`, persisted through
  `OcptPropertiesManager.shotListLastCentreView`. The left dock's sequence tree and the right dock's
  shared `Inspector`/`Versions` tabs are unchanged across the three — only the centre, the header's
  own trailing controls (`Columns ▾`/`Export XLSX` on the table, `Panel size ▾` on the board, the
  set tabs on the floor plans) and the inspector's own `leadingGroup` slot change: null on the
  table, `OcptStoryboardPanelsGroup` on the board, `OcptFloorPlanPlacementsGroup` on the floor
  plans, drawn under the panel's header and above the shared découpage every view keeps underneath.
  **A narrow window** (`ocptIsCompactWidth`) offers the same three views and the same switch, the
  board and the floor plans being **read only** there (below): the header then has no trailing
  control for them, the inspector has no leading group and the status bar no hint. The floating
  `+ Add` button stands over the table alone.
  **One selection is shared by all three.** `selectedShotId` is the single truth every view reads
  and writes; the board layers `selectedPanelId` on top of it and the floor plans layer
  `selectedSetId`, `selectedFloorPlanSymbolId` and `selectedFloorPlanArrowId`, each cleared the
  moment the shot or the sequence it belongs to changes — a panel, a symbol or an arrow only ever
  belongs to the shot currently shown. Switching view keeps the shot and sequence selections exactly
  as they stood: the board scrolls its strip to the selected shot, the floor plans focus it.

## Reading on a narrow window

Drawing and editing need the room of a wide window. A narrow one has a widget of its own for each
of the two views, which only dispatches selections and view preferences: what writes is not built.

- **The board** (`OcptStoryboardCompactBoard`) lists the sequence's image shots one under the
  other: a header of one line (code, status pill, `size · move`) over the shot's panels, at the
  `small` panel height, in a horizontal scroll. A header press selects the shot, which opens its
  inspector. A panel holding an image opens `OcptStoryboardViewerDialog`, a full-screen dialog over
  **every image of the sequence**, titled with the shot's code and the panel's rank (`12/2 · 1/1`).
  The dialog follows the mode bloc while it is open, so a panel written or deleted meanwhile is
  shown as it now is.
- **The floor plans** (`OcptFloorPlanCompactView`) are, top to bottom: the set's name, or a menu
  once the sequence has several (`OcptFloorPlanSetMenu`); `View` and `Recenter`; the plan
  (`OcptFloorPlanReadingCanvas`); and the focus strip without its arrow-key hint. A shot chip
  selects the shot with `isInspectorOpened: false`, so that the inspector does not rise over the
  plan. A sequence with no linked set says so instead, the gallery being a way to write. The canvas
  draws the sheet the editor draws, with no selection, handle or tool: one finger pans, two zoom
  around the point between them, the wheel around the pointer, and it fits the content when the
  set, the room or `Recenter` asks, and when an empty set gets its first content. Its zoom and pan
  live in the view's own `OcptFloorPlanViewportController` and are reported to no bloc.
- **The view options** are one widget, `OcptFloorPlanViewOptions`, which the editor's palette ends
  with and `View` shows in `OcptFloorPlanViewOptionsDialog` (a sheet on a phone): the layer and
  camera eyes, the onion skin and its opacity, the field of view and the underlay's eye. The
  popup offers neither the metrics, which need a selected symbol, nor `Clear underlay`, which
  writes. The layers, cameras, underlay and onion skin are the floor plan sets bloc's, so they are
  the same at both widths. The popup closes once the view that opened it leaves the tree.

## The storyboard

- **Reading the panels full screen is shared with the on-set mode**, so it lives outside both.
  `ocptStoryboardPagesOf` (`lib/models/rules/`) turns shots and their panels into
  `OcptStoryboardPage`s, a panel with no image giving no page yet counting in the ranks.
  `OcptStoryboardPicture` draws a panel's image with its marks, in the frame of the shot's ratio,
  and `OcptStoryboardPager` (both in `lib/ui/widgets/`) shows one page at a time over its comment,
  turned by a swipe or a chevron and zoomed by a pinch; full screen, a panel with no mark shows its
  whole image, uncropped, since no mark has to be placed on it. An image whose file is not on this
  device is drawn by `OcptStoryboardMissingImage`, which the pager words ("Image not on this
  device") and the board, the strip and the shot sheet show as its icon alone: the sync transfers
  only the files the app owns, so these reach another device in a snapshot or a package alone. A
  zoomed picture is moved by the drag rather than turned, and a second finger holds the pages still.
  When the list changes under it, the pager stays on the panel it shows, or takes the page at its
  index once that panel is gone.
- **A shot holds 0..N ordered panels**, `storyboard_panels` (`shotId`, `sortKey`, a nullable
  `imageAssetId` and a free `comment`) — a shot's action rarely fits one drawing, and a panel
  **outlives its image**: replacing it tombstones the old `assets` row and mints a fresh one
  (`OcptStoryboardService.replacePanelImage`), re-pointing `imageAssetId` while the panel's own id —
  what its annotations and its stamps refer to — never changes. A panel's rank (`1/2`, `2/2`) is a
  read-time count off `sortKey`, exactly as a shot's own code is. `storyboard_annotations` is a
  second table, **one row per mark** rather than one JSON column on the panel: ADR 0010's per-column
  stamps are what merge two replicas, and a JSON blob would turn two people annotating one panel
  into a last-writer-wins over the whole layer (ADR 0031). A mark's `kind` is one of a fixed
  vocabulary — `movementArrow`, `cameraMoveArrow`, `label` — no freehand drawing of any kind, and
  its `x1`/`y1`/`x2`/`y2` are **normalised 0..1 to the frame**, so a replaced image of another size
  keeps the marks where they were. `ocptStoryboardAnnotationPointOf`
  (`lib/models/rules/ocpt_storyboard_annotation_geometry.dart`) is the one function that turns a normalised
  coordinate into a drawn point, read alike by the screen's overlay painter
  (`OcptStoryboardAnnotationOverlayPainter`, in `lib/ui/widgets/`, which the on-set mode paints with
  too) and the storyboard PDF, so a mark can never draw at two different places between screen and
  paper. `OcptStoryboardService`
  owns the CRUD (`addPanel`, `reorderPanel` writing exactly one `sortKey`, `replacePanelImage`,
  `updatePanelComment`, `deletePanel` — its annotations and its image asset tombstoned with it —
  `addAnnotation`/`updateAnnotation`/`deleteAnnotation`, and the unguarded `tombstonePanelsOfShot`
  a shot's own deletion cascades through). Importing a frame is **filtered to JPEG and PNG**, so
  what draws on screen always prints — the `pdf` package embeds only those two formats.
- **An imported image is a file the app owns** (ADR 0039), a storyboard frame and a floor plan
  underlay alike. The view bloc reads the picked file and reduces it in an isolate
  (`OcptOwnedImageEncoder.encodeFile`, sized by `OcptOwnedImageSpec`) before anything is written:
  a file that cannot be read as an image writes nothing, and no panel, and raises a message of its
  own. The import control shows a small indicator meanwhile and takes no second request, and a
  project closed in the meantime is written nothing. The service then writes the image and its
  thumbnail under `assets/<assetId>/` beside the `.ocpt` before the row (`assets.path` is that
  relative path, `assets.label` the picked file's name), and the bloc announces the asset to the
  sync without waiting for it. The picked file is only ever read, so editing it afterwards changes
  nothing in the project. A row written before the app kept its own copy still holds an absolute
  path and is read as it stands.
- **An import lands without taking over.** A new panel and its image are one write
  (`addPanelWithImage`), so a failure leaves no empty panel, and a shot or a set deleted while the
  picture was reduced gets nothing. The new panel is selected only when the mode's selection and the
  board's panel, tool and mark are still what they were when the reduction started. An import whose
  mode was left in the meantime announces its rows as a local change, so that the mode open by then
  reads them.
- **A read says what is on this device.** `loadStoryboard` and `loadFloorPlans` take the project
  file's path and give each panel and set an `OcptAssetImageFiles` (the resolved paths, and which
  of them exist at that moment), so a reload after a file arrived is a different snapshot. A small
  frame (board, strip, inspector, shot sheet, schedule row) draws `smallPath`, the
  thumbnail first; the full screen viewer, the underlay and the PDFs draw `largePath`, the image
  first. A missing file stays a normal state.
  **The board** (`OcptStoryboardBoard`) lists the selected sequence's shots as rows: an
  `OcptStoryboardShotLeaderCard` on the left (code, status, size, framing, camera move, lens,
  recording format, cast, the same four difficulty axes the inspector shows, every field read-only)
  and an `OcptStoryboardPanelStrip` on the right — one frame per panel at a shared row height (the
  header's own `Panel size ▾`, a **view preference for the session alone**, never persisted to the
  project) and each frame's own **derived aspect ratio** (`ocptAspectRatioOf`,
  `lib/models/rules/ocpt_storyboard_aspect_ratio.dart`: a `width:height`/`width/height` pair or a bare
  decimal read out of the shot's free-text `recordingFormat`, falling back to **16:9** when neither
  is found), the board heterogeneous on purpose. A shot with no panel shows a dashed
  `+ Import frame` slot alone. Reordering a panel is a drag inside the strip; drawing an annotation
  suspends it for the length of the gesture, the two sharing one drag arena. Deleting a panel is
  irreversible and only ever **asked** for, the mode opening `OcptConfirmDialog`. The inspector's
  own `OcptStoryboardPanelsGroup` mirrors the strip — thumbnail, comment, reorder, delete — and,
  while a panel is selected, its own annotations section: the `Annotate` tool picker (movement
  arrow, camera-move arrow, label) and the panel's marks, each with an editable text field and its
  own remove action.

## The floor plans

- **A floor plan is the plan of a Resources set**, not of a sequence (ADR 0032).
  `floor_plan_sets.id` **is `sets.id`** — no fresh id of its own — created lazily on the first
  symbol placed or underlay imported (each writing method of `OcptFloorPlanService` ensures the row
  first, through `OcptFloorPlanRows.ensurePlan`, which its arrow and cascade operation classes
  share): two replicas that each draw the first mark on the very same set while offline converge
  onto **one** row through the sync merge, which is exactly why the id is a pure function of the
  set's rather than a freshly minted UUID. The sequence's own tabs — the sets shown in the centre
  header — are its **live `scene_sets` links**, the very fact the breakdown mode's own sets row
  reads and writes (`breakdown.md`): the two modes can never disagree about which sets a sequence is
  shot in, and unlinking one there is what the shot list's own tab close action offers back. A
  sequence with **no linked set** shows an empty-state gallery instead of a canvas
  (`OcptFloorPlanSetGallery`): one card per live Resources set of the whole project, its own
  thumbnail (the set's own set-scope symbols alone, drawn through the very same
  `OcptFloorPlanCanvasPainter` the real canvas uses, fitted to the card — the underlay is left out,
  too costly to decode per card of a project-wide gallery), the heading's own suggested set starred
  and listed first (`ocptSceneSetSuggestionOf`, never applied on its own), a click linking it, and a
  `Create a set…` action under the grid. Whether the gallery is showing or a set is already linked,
  the filled **`＋ Set`** button opens the breakdown's own kind of menu: the suggestion first
  (starred), `Link an existing set ▸` (grouped by location, only the sets not already linked),
  `Create a set ▸` (per existing location, then `New location…`), a divider, `Duplicate this set`
  and `Copy blocking from a shot…` — `OcptLocationsService.duplicateSetForScene` runs the first as
  one atomic transaction (mint a sibling set in the same location, copy its set-scope symbols, link
  it to the sequence), so no half-finished duplicate can be left behind. A tab's name is edited in
  place while it is selected, writing the Resources set's own `name` straight through; its close
  action only **unlinks** the set from this sequence — the plan is kept, and the unlink dialog names
  how many cameras, characters and props of this sequence's own placements stop showing until it is
  linked again (`ocptFloorPlanUnlinkCountsOf`).

  **Three scopes**, derived from a symbol's own `sceneId`/`shotId` nullness rather than stored as a
  column of their own (`ocptFloorPlanScopeOf`): **set** scope (both null) is the room itself — walls,
  doors, fixed furniture, the underlay — shared by every sequence the set is linked to; **sequence**
  scope (`sceneId` set) is what one sequence re-dresses for its own coverage, a moved chair or a
  breakdown prop, without touching the set for anyone else; **shot** scope (`shotId` set) is one
  shot's own blocking — cameras, characters, lights, arrows. The scope matrix
  `OcptFloorPlanService` enforces at every write (`_checkScopeInvariant`) is per layer: the merged
  `set` layer lands at set or sequence scope, `cameras`/`characters`/`lights` at shot scope only,
  `props` at sequence scope only — a breakdown prop is placed for one sequence's own coverage, never
  for a single shot's blocking alone, though a shot-scope **override** of one is legal (below). The
  canvas's own **palette**, down its left edge, groups every placeable entry by where it lands
  rather than by layer: `Set · <name> — shared` (the four typed décor tools — wall, door, furniture,
  freeform — at set scope), `Sequence <n> — this sequence only` (furniture and freeform again, at
  sequence scope, plus one chip per the sequence's own breakdown props — read off `scene_elements`,
  a placed prop's label filled from the chip's name but carrying no stored link back to it — and an
  `Other…` chip for a free-typed one, placed at once, selected, rather than merely arming a tool),
  and, only while a shot is focused, `Shot <code> — this shot only` (camera, character, light). It
  ends with the view options (`OcptFloorPlanViewOptions`, above).
  **No entry is ever dimmed**: every one is both a click-to-arm control and a drag source, and only
  the write itself is withheld under a read-only preview. A character symbol asks its name the
  moment it is placed, offering the shot's own characters field as a convenience only — it carries
  no link back to a role. **There is always a focused shot** on the floor plans view: every "live"
  placement lands on it and only it, while the set stays editable regardless — the strip along the
  canvas's bottom edge picks which (`OcptFloorPlanFocusStrip`, one chip per shot of the sequence, a
  filled dot when it already carries a camera on the shown set, a hollow one when it does not,
  `←`/`→` walking it, the neighbours it tags `prev`/`next`). Those same two neighbours draw on the
  canvas itself as faint, non-interactive **onion-skin** ghosts at reduced opacity — the palette's
  own `Onion skin` block toggling each side and their shared opacity — and double-clicking one on
  the canvas refocuses the strip onto its shot.

  **The override rule** is the same mechanism run twice, one scope down each time. A sequence-scope
  symbol may **override** a live set-scope symbol of the same set (`overridesSymbolId`): moving,
  rotating or resizing a set-scope element used by two or more sequences asks, in a small bubble at
  the element, `Only sequence n` (writes a sequence-scope override replacing it for this sequence
  alone) or `Every sequence (n)` (writes the set-scope original directly, reaching every sequence at
  once) — a set used by one sequence alone moves without asking. A shot-scope symbol may in turn
  override a live **sequence-effective** one (a plain prop or re-dressed furniture, or itself
  already a sequence-scope override) the very same way, one level further down: `Only shot n` or
  `The whole sequence`, gated on the sequence carrying two or more shots. Either override may be
  **hidden** rather than moved (`isHidden`): masking the original for that one sequence or shot
  without deleting anything, drawn as a faint but still **selectable** ghost the inspector's own
  `Restore` action brings back. A **live, visible** override draws with a dashed outline and a pin
  badge, still fully editable, its own replaced original drawn as a faint, non-interactive ghost
  beside it. Deleting a shared element goes through `OcptConfirmDialog.showWithAlternative`, the
  three-button extension of the app's one confirmation widget: `Cancel` / `Remove from sequence n`
  (or `…shot n`, a **hidden** override) / `Delete everywhere` (destructive, resolving to the
  set-scope original through its own `overridesSymbolId` and tombstoning every override of it too);
  an element used by only one sequence or shot skips straight to the plain two-button dialog.
  `OcptFloorPlanSheet.of` — the pure model both the canvas and the PDF draw from, below — is what
  resolves set → sequence, then, under a shot focus, sequence → shot, replacing an overridden
  original with its live visible override or masking it entirely under a hidden one, the same rule
  run twice.

  **Cameras are numbered by shot rank**, never stored: a camera symbol's label is the shot's own
  1-based rank in its sequence alone (`3`) while the shot carries only one camera on this set, and
  the moment it carries a second, **every** camera of that shot is lettered from the first
  (`3A`, `3B`, …, skipping `I`/`O`, the slate convention, and rolling into `AA` past `Z`) — removing
  a camera therefore shifts every later one's own letter down at the next read, never a gap closed
  by hand. A camera also carries a **field of view**: an angle (`fovDeg`, a `−`/`+` stepper in the
  inspector or a drag on the canvas's own edge handles) and a **reach** — `fovReachM`, the wedge's
  own **axial height** from the lens to its far chord, never the length of either angled edge —
  drawn as a wedge from the symbol, toggled as a whole from the palette's `View` group. The same
  group holds a visibility eye per layer (a count beside each, from what the sheet currently draws
  before the eye's own filter), the underlay's own eye and `Clear underlay`, and the cameras row
  expanded into one sub-row per live camera of the sequence with its own eye — the empty numbers a
  hidden camera leaves are exactly what the focus strip's hollow dots already say.

  **Framing.** Opening a set — from the Resources reveal below or by switching tab — fits the view
  to the plan's own content once, and a toolbar `Recenter` control repeats that fit on demand
  (`ocptFloorPlanFitOf`, `lib/models/rules/ocpt_floor_plan_fit.dart`: the sheet's own tight, rotated
  bounding box over every symbol, arrow and the underlay, centred in the viewport with a margin,
  never zooming in past a ceiling for a very small room). **Drawing is data**: `OcptFloorPlanSheet`
  (`lib/models/ocpt_floor_plan_sheet.dart`, pure Dart, no Flutter and no `pdf` import, the sibling of
  `OcptScenarioCoverageLayout`) freezes a set's own live rows, for one focus, into a list of shapes
  already in metres and already carrying an ARGB colour — a character's facing disc (colour derived
  from its own label, `ocptFloorPlanCharacterColourOf`, a stable hash so the same name always reads
  the same colour with no palette stored anywhere), a camera's body and its field-of-view wedge, a
  light's body and beam, and a décor primitive for a set element (wall, door, furniture or freeform,
  `OcptFloorPlanSetElementShape`) — plus every movement and camera-move arrow, straight or, once
  bent at its own handle, a quadratic bezier. `OcptFloorPlanCanvasPainter` (the screen) and
  `OcptFloorPlanPdfService` (the floor plans PDF) both only draw what the sheet says, so screen and
  paper can never disagree about what a plan looks like. The painter, with the metric line and the
  live override it reads, lives in `lib/ui/widgets/` rather than under this mode, since the on-set
  mode paints a read-only plan with it and a mode never imports another mode's widgets.
  **Geometry is stored in metres** (ADR 0031): every symbol's position, footprint and the
  underlay's own frame are real numbers of metres, and the **default character footprint, 0.5 m,
  is the implicit ruler** — an always-visible reference silhouette and a scale bar
  (`ocptFloorPlanScaleBarLengthM`, rounded to a "nice" `1 m`, `2 m`, `5 m` and their decades) sit
  at the canvas's own corner, both reflecting the current zoom — a **view concern kept out of the
  synchronised model entirely**: two replicas at different zooms never generate a conflict over
  it. There is no calibration dialog: a room is sized against the silhouette, and an imported
  underlay is dragged and resized until its own doors and tables match it. A **metrics toggle**
  overlays the distance from the selected symbol to every other visible one of the set (and
  camera-to-subject for a selected camera), from the very same pure rule
  (`ocptFloorPlanDistanceM`), with its own inline help paragraph behind a real button rather than
  a tooltip — a tooltip's tap trigger needs a long press once it sits behind a checkbox row, which
  never reaches a touch device.

  **The Resources set line and the reveal.** A set's own sheet, in the resources mode's location
  card (`resources.md`), shows `Floor plan · N sequences` (or `No floor plan yet`) and, while it is
  linked to at least one live sequence, an `Open in shot list` action — `OcptShotListRevealRequest`,
  the cross-mode reveal that switches to the shot list, its floor plans view, on the set's first
  linked sequence, the plan already showing. **Deleting a Resources set or its whole location
  cascades into the plan**: `OcptLocationsService.deleteSet`/`.deleteLocation` tombstone every
  `floor_plan_sets`/`floor_plan_symbols`/`floor_plan_arrows` row of the set through
  `OcptFloorPlanService.tombstoneFloorPlanRowsOfSet` — a plan drawn against a décor the production
  no longer has is not a fact worth keeping. Deleting a **shot** tombstones its own shot-layer
  symbols and every arrow it carries the same way, through `OcptShotListService.deleteShot`'s own
  cascade. Every write across the floor plans view is a **null callback** under a read-only
  preview — the canvas's own `onSymbolPlaced` closing the whole placing gesture at once, the
  palette's drag sources withdrawn, the set tabs' own edits withheld — while the palette's own
  visibility eyes, the zoom and the metrics overlay stay, since they only ever read.

## Sync, versions and the read-only preview

- The five tables above — `storyboard_panels`, `storyboard_annotations`, `floor_plan_sets`,
  `floor_plan_symbols` and `floor_plan_arrows` — are schema v4 (`foundations.md`, ADR 0029), created
  additively by `ocpt_migration_v4.dart`, and travel in payload format 4, added to
  `OcptProjectVersionCodec`'s `encode`/`decode`/`contentDigest` and to both of
  `OcptProjectVersionsService`'s hand-written table lists:
  `OcptProjectVersionsPayloadOps.capturePayload`/`OcptProjectVersionsRestoreOps.applyPayload` (a
  restore rewriting the same database) **and** `hydratePreview` (a preview hydrating a fresh
  in-memory one) — the second being the one a table can be added to and still pass every capture and
  codec test, its omission only ever showing up as a table silently empty in a **previewed**
  version. Restore order matters: `floor_plan_sets` and `storyboard_panels` after `shots` and
  `assets` (a panel and a set's own underlay both point at one), `storyboard_annotations` after its
  panel, `floor_plan_symbols` after its set — an override's own self-reference onto another symbol
  row already covered by the deferred foreign keys every restore opens under — `floor_plan_arrows`
  last, after the two symbols it connects. None of the five holds anything about a person, so the
  erasure scrub leaves all five untouched. The canvas, the palette and the set tabs are one more
  composite taking `isReadOnly` (`foundations.md`), each null callback withholding one write while
  everything that only reads — the layer eyes, the zoom, the metrics overlay, a click that merely
  selects — stays exactly as it is outside a preview.

## The paperwork

- The export panel's storyboard and floor plans cards each print one of the two documents this
  feature adds, both PDFs, each greyed with its own reason when there is nothing to print — no
  panel anywhere for the storyboard, no placed camera anywhere for the floor plans — rather than
  hidden. `OcptStoryboardPdfService` prints, per sequence, one row per shot: the leader card's own
  key information beside its panels at a shared height and their derived aspect ratios, their
  annotations drawn from the very same normalised geometry the board's own overlay reads, a missing
  or undecodable frame printing the placeholder and its `file not found` label rather than failing
  (ADR 0013, on paper). `OcptFloorPlanPdfService` draws the very same `OcptFloorPlanSheet` the
  canvas draws, **never ghosted**: one page per shot that carries a live camera on a given set, or
  one bare page for a set that carries none, the scale bar and the reference silhouette printed on
  every page exactly as they draw on screen, the underlay printed as the real referenced image and
  falling back to a schematic frame under the very same missing-file rule. The storyboard dialog's
  own `Include the floor plans after each sequence` toggle reuses the floor plans service's own
  page-building method rather than drawing a second copy of them, so the two documents can travel
  together without ever disagreeing about what a plan looks like. Both share the app's other PDF
  services' own `OcptCourierPrimeFontsLoader` — fourteen services in all now (`exports.md`).

## The coverage dialog on a phone

At a phone width the dialog is full screen (`Dialog.fullscreen` under a `SafeArea`) and sets the
sheet without its printed margins: every indent from the action is scaled by
`OcptEditorPreviewLayout.compactLayoutScale`, a box keeps its printed width as far as the screen
allows (so that a speech has room for more than 25 characters at 390 px), a dual dialogue is
stacked, and the footer's counter is on a line of its own above the two actions.

## Dual dialogue in the coverage dialog

The coverage dialog and the shot inspector read the screenplay through `OcptScriptWordLayout`
(`breakdown.md`), so a dual dialogue is set side by side there too, through the same
`OcptDualDialoguePair`: a coverage range is a pair of source offsets, so one running from the left
speech into the right one is a single range whose highlight falls in both columns. The coverage PDF
prints the bar per column (`exports.md`).

## Conflicts

A conflict about a shot, or about something a shot holds (a panel, its comment, a floor plan symbol),
is shown where the object is. The sequence row of the tree, the shot row (tree and table), the
panel frame and its row in the board dock and the floor plan tab and card carry the dot of
`OcptConflictRowMark`; the sequence and the shot count what they contain
(`OcptConflictsState.openWithin`, a roll-up worked out once per state), a deleted panel marks the
shot that held it and nothing else. The shot inspector opens with `OcptConflictInspectorGroup` for
the shot and what it contains; the card of a deleted object stays in the `Conflicts` tab. The right
dock carries an `alerts` tab value that is offered only once a rule can raise alerts for the mode
(`ocptModeHasConsistencyAlerts`): no rule reads a shot list table today, so it is not drawn. A
deleted scene's card lists the shots written under it and says they are in
the orphaned shots group of the sequence tree. The
framing, camera move, sound, notes and location notes fields, and a panel's comment, tint their
label and border while a conflict is open about them. `OcptShotListConflictHost` makes a decision
wait for what the mode holds unsaved (`flushAllPendingWrites`) and honours
`OcptObjectRevealRequest` once the mode is loaded: the shot (or the sequence, or the floor plan set
with its view) is selected, the nearest live container standing in for a deleted object.

## The help

The mode has help pages (the common mechanism is in `foundations.md`, "The help of a mode").
`ocptShotListHelpPagesOf` (`lib/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_help_pages.dart`)
builds four: adding a shot (the `+ Add` button under the sequence list, or floating over the table
on a compact layout, and its `Shot` and `Sound only` entries), opening a shot from its table row in
the inspector, covering the screenplay text of an image shot with a first then a last word, and the
two other views, worded for reading on a compact layout. The drawings
are the mode's own widgets over invented data: `OcptShotListRow` and `OcptShotStatusPill`,
`OcptShotCoverageSummary`, `OcptViewSwitch`, and the popup surface `OcptModeHelpPopup` for the add
menu, whose real entries need a live menu anchor.

`ocptShotListCanOpenHelp` refuses a read-only preview, a screenplay with no sequence, where the
screen shows none of what the pages talk about, and a mode reached to reveal a set or a conflict's
object, which the view latches at its first build since the workspace clears the request at once.
The pages read the layout from the width of the dialog's context, so they follow a window resized
while the help is open; the entry `Help for this mode` is the first of the
`⋮` menu, which the reset of the panel layout follows. `shot_list_mode_help_test.dart` makes each
gesture in the mounted mode (the two add entries, a row press, the two clicks of a coverage, the
view switch and what it shows), wide and compact; the shot list scenario harness turns the
automatic help off in its set-up.
