<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# Architecture — the resources mode

Who shoots the film, where, and with what: the address book, the cast, the locations and
their sets, the elements catalogue, and the two documents the mode prints.

- Resources mode (`lib/ui/pages/workspace/modes/resources/`): who shoots the film, where, and with
  what. Four tabs in the left dock — people, roles, locations, elements — the selected record's
  editable sheet in the centre, and the shared `Versions` and `Conflicts` tabs as the right dock's
  only ones (the sheet *is* the inspector), with an `Alerts` tab before them while the project is
  shared (the resources and the budget are the modes the rules are about): the people, locations,
  sets, elements and roles two devices added twice, and a merge for
  the roles, which the page confirms (`OcptConsistencyPanel`, see [`sync.md`](sync.md)). Its four
  services are `OcptPeopleService`, `OcptRoleIndexService`,
  `OcptLocationsService` and `OcptElementsService`, owned by `OcptProjectsManager` beside the shot
  list's own, and `OcptResourcesSnapshotReader` joins their reads into one `OcptResourcesSnapshot`
  for `OcptResourcesBloc`, the way `OcptShotListBloc` builds its own.
  Each stays the one public entry to its area and forwards the groups of writes it would otherwise
  hold alone to stateless operation classes (`OcptPeopleAssetOps`, `OcptPeopleDetailOps`,
  `OcptLocationsSetOps`, `OcptLocationsReferenceOps`, `OcptRoleIndexReconcileOps`,
  `OcptRoleIndexMergeOps`, `OcptElementsSceneLinkOps`, `OcptElementsRoleLinkOps`), so a test double
  overriding one of its methods is still the one every caller reaches.
  **A person is one row, whatever they do on the film**: `people` is the address book, and both the
  cast (`roles.personId`) and the crew positions (`person_positions`) are links onto it, never
  copies of a name — so the same person can be a role, a position and a location's owner at once. A
  `person_positions` row says only *that* someone holds a function; **when** they hold it is a
  per-slot fact the schedule mode owns, which is why no scope column exists here and why the sheet
  shows none — the two tables are joined the one way that says something
  (`ocptCrewPositionPrefillOf`, below), never by a second copy of one truth.
  **`ocptCrewPositions`** (`lib/constants/`) is the crew functions of a French production, modelled
  on the *Convention collective nationale de la production cinématographique* (IDCC 3097, titre
  II), grouped into `OcptCrewDepartment`'s thirteen values, in the enum's own declaration order:
  direction, production, unit & locations, casting & extras, image, electric & grip, sound, the art
  department, construction, costume, hair & make-up, special effects, editing & post-production.
  The construction sub-trades (carpentry, plastering, painting, locksmithing… and their
  chief/sub-chief variants) are deliberately **not** individually named — the department is
  summarised by a construction manager and a generic construction crew position, since this app
  tracks who is on set, not the convention's full classification. **A position's id is never
  renamed or reused** once shipped, a label may be reworded, and entries stay grouped by department
  since every reader of the list (the picker below, a printed catalogue) walks it in that order — a
  new entry is inserted into its own department's run, not merely appended. **French labels use
  inclusive writing** (the point médian, `réalisateur·rice`); English labels are plain.
  **`OcptCrewPositionPickerDialog`** (`lib/ui/widgets/`, shared with the schedule mode) is the one
  searchable dialog every position picker of the app opens, replacing the popup menus the catalogue
  outgrew: a search field, case- and accent-insensitive and blind to the inclusive-writing dot
  (`ocptCrewPositionSearchNormalized`, `lib/models/rules/`), which also matches each label's
  masculine and feminine readings (`ocptInclusiveReadingsOf`: `directrice` finds `Directeur·rice`,
  from the few ending patterns every label of the catalogue follows, a test holding each word to its
  expected feminine), filters an optional `promoted` list (shown
  first, under its own heading — the person sheet's own picker offers none, the schedule's own
  offers the crew member's declared positions) over the catalogue, grouped by department; an
  `excluded` set is left out everywhere; an optional "Custom label…" entry, reused from the person
  sheet's own free-label option, sits last and unfiltered.
  **An element is anything that must be present on a day and is not a person** — one `elements`
  table with a category and a free sub-category rather than one table per department, because the
  tracking columns (owner, who brings it, secured, ready, returned, where) are the same whatever
  the item is. A rented or borrowed element also says when it goes back: `returnDate`, a day, and
  `returnMinute`, minutes since midnight on the lender's own clock and not an instant. The day is
  stored, like every other date of the project, as the instant of the local midnight, so a device in
  another time zone can read the neighbouring day. The rule reading them is
  `lib/models/rules/ocpt_element_return.dart`: an element is `none` without a date, once returned,
  or with another origin (the date is kept and says nothing), then `later`, `today` or `overdue`,
  the latter from the hour said, or with none from the next day. The element sheet's tracking card
  offers the day, then the time once a day is said, for a rented or borrowed element only, and
  writes both columns in one update (`OcptResourcesElementReturnChangedEvent`): clearing clears
  both, and the two are coupled (`ocptCoupledColumns`), so a conflict decision never takes the hour
  of one side with the day of the other. The event carries the day and the hour the gesture started
  from, as shown when the picker opened, so that a value another device wrote while it was open is
  recorded as replaced. In a narrow card the time goes under the day. In the elements list the mark
  of a return (`ocptElementReturnMarkLabel`) takes the place of the tracking word on the day, amber,
  and once overdue, in the error colour, and the search finds the element by those words. What says
  something about the time of day is built by `OcptMinuteClock` (`lib/ui/widgets/`), again at each
  minute boundary, from a clock a test or a drawing may replace. The workbook's elements sheet has a
  `To return by` column beside `Returned`.
  **A camera body** is an element of the camera category that a take's line names
  (`take_media.elementId`, written by the on-set mode, see [`on-set.md`](on-set.md)). Its sheet
  reads an `On set` card: the cameras it is in service on and the reels it recorded, from
  `ocptCameraBodyUsesOf` (`lib/models/rules/ocpt_camera_body_use.dart`). In service means the
  element is the body of the last line of that camera, takes ordered by `ocptTakeComesBefore`, and
  has not been returned. The card is absent when there is nothing to say. The mode reads the lines
  through `OcptOnSetMediaService.loadMedia` and `OcptOnSetService.loadTakes`, which leave out what
  was deleted, and keeps the result in `OcptResourcesSnapshot.cameraBodyUses`.
  **What a role wears, carries and is made up with** is `role_elements`, `scene_elements`' sibling
  on the other side of the production: the same catalogue, linked from a role, with the same kind of
  per-link note and no quantity (a role wears the coat or they do not). It is **written from
  `OcptElementsService`** although the role sheet is where the user adds to it — the row is a link
  onto an element, it is loaded with the element it names on `OcptElement.roleLinks`, and the role
  sheet's own card scans the catalogue for the links naming its role rather than carrying a copy, so
  that card and the element sheet's reverse read-out cannot disagree.
  `OcptRoleIndexService.deleteRole` reaches for the one cascade it needs
  (`tombstoneRoleLinksOfRole`); neither deletion ever touches the **element**, a coat outliving the
  character who wore it. **No category restriction, and deliberately none**: a character's car,
  their dog and their stunt harness are facts about them exactly as their coat is, so the grouping
  by category is read-time work in the card, never a rule in the schema that a migration would have
  to undo the day it gets in the way. The element sheet reads it back as `Roles concerned` —
  read-only chips landing on that role's sheet, a plain tab-and-selection change inside one mode
  rather than an `OcptWorkspaceRevealRequest`. A role's things are added and removed from the role's
  sheet alone: offering the same edit from both ends would only invite the two to disagree.
  **Who was seen for a part** is `role_candidates`, `role_elements`' sibling on the casting side: a
  link between `roles` and `people` carrying a `status`, an `auditionedOn` date, the `notes` written
  about **this** person for **this** part, and a `sortKey` — the casting director's own ranking,
  which `role_elements` needs none of. A person is one row whatever they do on the film, so an actor
  seen for two parts is one `people` row and two candidacies, and their photo, their self-tape and
  their contact are read off their own sheet rather than copied here — **no reference column at
  all**, `assets` already answering through `personId`. `auditionedOn` is **typed by hand and stays
  typed** even now that an audition can be planned: somebody seen over a self-tape, or before the app
  was opened, has a date and no session, and a derived date would go empty the day the session was
  deleted.
  `OcptRoleCandidateStatus` has **eight** values — `spotted`, `toMeet`, `seen`, `shortlisted`,
  `retained`, `notRetained`, `declined`, `unavailable` — declared in the chronology a casting usually
  runs in, which is a reading convenience and **not a workflow the app enforces**: nothing refuses a
  candidate going from `spotted` straight to `retained`, or coming back from `declined`. The three
  "no" values are three different facts and are deliberately not folded into one: `declined` and
  `unavailable` are the person's own answer, `notRetained` is the production's, and a casting
  director re-reading a part months later needs to know which it was. Whether a status leaves a
  candidacy **in the running** is written once, on the enum (`OcptRoleCandidateStatus.isStillALead`),
  so no second reader can decide it again. A new candidacy starts at `spotted`, the first step of
  that chronology (`OcptRoleCandidatesService.addCandidate`); the column's own SQL default is still
  `seen`, never relied on since every write carries a status, and left alone because changing a
  default means rebuilding the table under a new schema version.
  **`OcptRoleCandidatesService`** (owned by `OcptProjectsManager` beside `OcptRoleIndexService`) is
  a service of its own rather than more methods on that one, because the **retained rule is about
  two tables agreeing**: `setStatus` is the single door every status change comes through, retaining
  writes `roles.personId` and turns every other candidacy still in the running down to `notRetained`
  in one transaction, and moving a candidacy off `retained` — or removing it outright — clears that
  column back to null, the cast having been written by exactly the status being taken away. The
  closed ones are left as they are (they did not lose the part to this casting, they were out of it
  before), un-retaining **does not bring anybody back** — what each of them held beforehand is
  recorded nowhere, and reconstructing it is the guess this codebase refuses everywhere else — and a
  second retained row, if a file somehow holds one, is turned down with the rest rather than left to
  disagree with the cast column. **The role header's own cast picker stays editable beside all of
  this** and writes `roles.personId` alone: a production that ran no auditions casts directly and
  touches no candidacy, whose statuses can then move without the casting ever following. Adding a
  candidacy the role already carries is a no-op and one removed earlier is **revived** with its
  status, date and notes, exactly as `addRoleElement` does. `OcptRoleIndexService.deleteRole` gains
  its second cascade (`tombstoneCandidatesOfRole`) beside `tombstoneRoleLinksOfRole`, and deleting a
  candidacy never touches the `people` row — a person outlives a candidacy exactly as a coat outlives
  the character who wore it.
  `role_candidates` **joins the erasure rule**, being the first link table to hold something about a
  person rather than only ids: `notes` is what somebody wrote about them at an audition, so erasing
  a person blanks it and tombstones the row, in all three implementations kept in step by hand
  (`OcptPeopleService.deletePerson` → `eraseCandidaciesOfPerson`,
  `OcptProjectVersionsPayloadOps.scrubErasedPeople`, `ocptScrubErasedPeopleFromPayload`).
  Erasing a person also **uncasts the roles they played**: `deletePerson` clears (and stamps)
  `roles.personId` on each live one, and `scrubErasedPeople` does the same to a restored payload,
  as `ocptScrubErasedPeopleFromPayload` does to the stored versions of a package,
  so the role reads "Not cast" in every mode instead of counting a blanked row as cast.
  The person's photo and documents are deleted from every device and from the relay too
  (`sync.md`, "The files of erased people"), which the confirmation says, in its shared wording
  when the project is paired.
  **`OcptRoleSheetCandidatesCard`** sits under the casting card on the role sheet: one row per
  candidacy — `OcptPersonAvatar`, the name, a status pill, the audition date and a foldable note
  riding the sheets' own 2 s debounce through a sixth `pending…FieldEdits` map — the **retained row
  pinned on top** wearing the accent while the rest keep their `sortKey` order, a pinning the card
  does when it draws (the service deliberately does not). Its `⋮` offers every status, retaining
  included, and `Remove this candidate`, which only **asks**: the mode opens `OcptConfirmDialog` as
  every irreversible action does. A candidacy is added by the shared `OcptResourcesPersonPicker` over
  the whole address book, minus the people already candidates for this role.
  The **roles tab** wears a per-row pill and its header counts `N roles · M cast`, both read off
  `OcptRoleCastingProgress` (`lib/models/rules/`, pure and tested), the one place that reading is written:
  `cast` when `personId` is set — by hand or by a candidacy, no distinction being drawn — else
  `inProgress` while a lead is left, else `exhausted` when candidacies were recorded and **none** is
  still a lead, else `notStarted`. `exhausted` is its own stage rather than a count of zero because
  "we saw four people and none of them can do it" is the state a production most needs to see coming,
  and the pill counts the **leads** rather than every candidacy — a part where three of the four
  people seen have declined has one real possibility left. `OcptScheduleRoleUncastAlert` is untouched
  and knows nothing of any of this: a role with candidates but nobody retained is uncast, which is
  exactly what it already says.
  **A photo is a slot, not a field**: `OcptResourcesPhotoSlot` is the person sheet's header avatar
  and the element sheet's alike, and it is **one menu** — add a photo, drop it, then the
  palette — because "what does this record look like?" is one question and the colour is the
  photo's *fallback* rather than a competing setting. A record with no colour of its own passes a
  null `currentColorIndex` and gets the photo entries alone: `elements` carries no `colorIndex`, an
  element being read by its category's colour. A person's photo is resolved once, by
  `OcptPersonAvatar`, so adding one on the sheet shows it in the address book's list and on the
  role avatar too.
  **What is drawn** is the thumbnail when this device has it, else the image, else what stands for
  no photo (`OcptReferencedImage`), on the avatars, the slot and the scouting tiles alike. A tap on
  a slot or a tile showing a picture opens it in `OcptPhotoViewerDialog`, the shared
  `OcptPhotoViewer` with no delete button, under a read-only preview too; the slot's menu is then
  behind the button in its corner, and a slot showing none still opens its menu on a tap. The
  dialog asks for the image when it is not here (`sync.md`). A file that arrives is drawn through
  `OcptPhotoFilesBloc`, which reads no data of the mode, so that typing, selection and scroll stay
  as they were.
  Roles are **reconciled from the screenplay**, not typed from nothing: `OcptRoleIndexService`
  mirrors `OcptSceneIndexService` on the same save path, reading the **whole screenplay cast** — a
  character cued in dialogue and one only ever named in capitals in the action alike — since the
  shot list already offers a silent character and the cast must not disagree about who is in the
  screenplay. The two origins are told apart by the same two columns rather than a column of their
  own, `ocptRoleIsActionDetected` (`lib/models/rules/`, read by this service and by the role sheet alike)
  being the one place the rule is written:

  | `isFromScreenplay` | `kind` | Means |
  | --- | --- | --- |
  | true | `speaking` | Cued in the dialogue of at least one episode |
  | true | non-speaking (`silent`, or `extra` if requalified) | Introduced in capitals in an action line, never cued |
  | false | any | Added by hand, or kept through `keepOrphanedRoleAsSilent` |

  The middle row reads **any non-speaking kind**, not `silent` alone, because the role sheet lets
  the user requalify a detected role's `kind` — a detected `SILHOUETTE` becoming an `extra` is
  legitimate, and scoping the rule to `silent` would make such a role fall through it. A cast
  member with no matching row gets a role in the kind its origin implies; one cued after standing
  mute in the action is **promoted** to `speaking` instead of being split in two, and there is no
  reverse of that — a role that has spoken stays `speaking` even once the line naming it is cut,
  since it may have been cast in the meantime and losing every link is what already handles a
  character leaving the script. A role whose character disappeared keeps its casting and its notes
  and gains an `orphanedName` (`OcptRemovedRoleAlert`, the sibling of
  `OcptRoleCollisionAlert`), and a hand-added `silent`/`extra` role is never touched.
  **Rejecting an action-detected role is final**: reading a name out of an action line is a
  convention, not a syntax, so an acronym or a shouted word (`OK`, `STOP`, `INTERPOL`) is
  occasionally read as a character, and `reconcile` refuses to recreate one whose tombstone is
  action-detected and whose name this episode does not cue — a name that is cued is never refused
  this way, whatever tombstone bears it, since its cue is still in the script and the script is the
  source of truth. This is also the one reason the role sheet's delete action exists on such a role
  at all: a cued role the next save would insert right back offers none. A rename reads as one
  disappearance and one appearance, repaired through the banner, exactly as a heading with no scene
  number is.
  **A role belongs to the production, not to a script** (ADR 0019): `roles` carries no
  `screenplayId`, and `role_episodes` records which episodes name it — a synchronised link table
  with **no `sortKey`**, a role's episodes being an unordered set of answers exactly as `scene_sets`
  is, read back in the episodes' own order. A character speaking in three episodes is therefore one
  row: one casting, one set of notes, one number, one identity in `shooting_slot_cast`.
  `reconcile` keeps its signature — one screenplay and its parsed document — but **only ever writes
  the links of that episode**, while matching by name across every live `isFromScreenplay` role of
  the project: a link is ensured, a link the episode no longer names is tombstoned, and
  `orphanedName` is set only once **no live link is left anywhere**. A character cut from episode 2
  but still speaking in episode 3 thus loses one link and stays cast; the removed-role banner still
  answers the rest. `OcptRole.number` is the rank among the **project's** live roles, still derived
  at read time and stored nowhere — one number across the series is what the shared schedule forces,
  a day covering episodes 2 and 5 printing one `RÔLES` column.
  The **roles tab shows the whole series**, each row wearing the episodes that name it: the other
  three tabs are already the production's, and a cast list hiding half the cast in a mode of shared
  catalogues would read as a bug. The same pills sit on the role sheet, **editable for a hand-added
  role alone** — a `silent`/`extra` role is named by no cue, so it is created on the selected episode
  and its pills are the one place in the app a `role_episodes` row is written by a gesture, while a
  role that came from the screenplay reads its pills out and offers no control.
  A scene is linked to a **set** (`scene_sets`, many-to-many — a continuous action is regularly
  covered in two) and to an **element** (`scene_elements`, the *dépouillement* link, carrying the
  quantity and the note that belong to that scene alone). `ocptSceneSetSuggestionOf`
  (`lib/models/rules/`, pure and tested) reduces a heading to the place it names and *offers* the
  best set at the top of the picker — never applied, since `INT. CUISINE` in two houses is two sets.
  A set's **location is not one of its fields**: it is what the set belongs to, chosen when it is created
  and changed only by moving the whole set (`OcptLocationsService.moveSetToLocation`, the sets
  card's own move control, which re-allocates the `sortKey` in the destination), so a set filed
  under the wrong house is repaired rather than deleted and retyped.
  **A set's own floor plan is drawn in the shot list, not here** (`shot-list.md`): the sets card
  reads it only as a `Floor plan · N sequences` / `No floor plan yet` line and, while the set is
  linked to at least one live sequence, an `Open in shot list` action landing the shot list mode on
  the first of them, plan already showing — the one cross-mode reveal that leaves the resources mode
  rather than landing inside it. **Deleting a set or its whole location tombstones that set's floor
  plan with it** (`OcptLocationsService.deleteSet`/`.deleteLocation`, cascading into
  `OcptFloorPlanService.tombstoneFloorPlanRowsOfSet`): a plan drawn against a décor the production no
  longer has is not a fact worth keeping either.
  A **code is the app's own**, never typed: `OcptElementsService.createElement` mints an element's
  (`ocptElementCodeOf`, `PRP-3`, numbered within its category) and `OcptLocationsService.createSet`
  mints a set's (`ocptSetCodeOf`, `A`, `B`, … `AA`, numbered across the whole project — a set has
  no category, so a constant prefix would say nothing, and the two shapes can never be confused for
  one another). Neither is among `OcptElementField`/`OcptSetField`'s entries and neither has a field
  on a sheet: `OcptResourcesCodeReadOut` reads it out. The one thing that ever rewrites one is a
  category change, and `updateElement` owns that rule rather than a bloc, so the breakdown's own
  category chips get it without knowing it exists — a prefix that stopped saying which department
  an item comes from could not be corrected by hand.
  Everything writes the moment it changes, except the sheets' typed free-text fields: those ride a
  2 s debounce, one per view bloc (the six `pending…FieldEdits` maps live in the four view blocs,
  see *The blocs*), flushed together on a selection change, a tab change, a version preview and the
  mode leaving the tree. A field may **flag** what
  it holds without refusing it (`ocptEmailFormatError`, `ocptCostCentsOf`, the coordinates): the
  sheets autosave as they are typed, so a field that refused an incomplete value would refuse
  nearly every keystroke.
  Each sheet ends on its own `Delete this …` action (`OcptDeleteAction`, which only asks),
  and the four of them are answered by one `OcptConfirmDialog` opened by the mode, as in the shot
  list and the breakdown; only the wording differs, and it is the caller's. The removed-role
  banner is the one exception: it deletes straight away, being that question itself.
  The toolbar's search toggle filters the active tab's list (`lib/models/rules/ocpt_resources_search.dart`,
  diacritic-folded so `lea` finds `Léa`), each list filtering itself because matching includes the
  localized labels a row shows; the header count then reports what is on screen while the status
  bar keeps counting the whole catalogue.
  The export panel offers **two** documents: the four-sheet workbook and the **contact list** —
  `OcptContactListPdfService`, the whole production's crew and cast on one circulated sheet, where a
  call sheet's own two directories only ever say who is on **one day**. Its unit is a **position
  held by somebody**, not a person: the crew is grouped by `OcptCrewDepartment` in the enum's own
  order, a person holding two positions is printed twice, once under each, and a free-label position
  (no `positionId`) is grouped last, having no department. The cast follows, one row per role in
  role-number order, an **uncast role still getting its row** with an em dash where the contact
  details would be: a part nobody has cast is exactly the line a production reads this document for.
  Four columns and deliberately no postal address: a home address is personal data, and this is the
  one document of the app that circulates to everybody. **Somebody who holds no position and plays
  no role appears nowhere** — that is the honest scope of "the crew and the cast", and widening it to
  every contact the project references (a location's owner, an element's lender) is a decision
  nobody has made. It is stamped by `ocptScheduleGeneratedAtStamp` like the schedule's own
  paperwork, a contact list being reissued as a crew settles, and its options dialog asks the page
  format alone.

## The blocs

- **The mode is one mode bloc and five view blocs** (ADR 0034; `foundations.md` states the idiom).
  `OcptResourcesMode` builds `OcptResourcesBloc` first, then `OcptResourcesExportBloc` and the
  people, roles, locations and elements blocs with `lazy: false`, in that order, so each has
  registered its flusher before a widget reads it. The files sit in
  `lib/ui/pages/workspace/modes/resources/`; the events are one sealed hierarchy per domain in
  `events/` (`workspace` for the mode; `people`, `roles`, `locations`, `elements`; `export`), all
  extending the abstract `OcptResourcesEvent`, and `resources_event.dart` only exports them.
  - **The mode bloc** holds the catalogue (one `OcptResourcesSnapshot`, the four services' reads
    joined in memory), the active tab, the selected person, role, location and element, the search,
    the docks, the one transient write error, the version and package mixins, and the cross-mode
    reveal of a set's floor plan (`pendingShotListReveal`, taken once by the mode, which switches to
    the shot list). `OcptResourcesReloadScope` has one value, `snapshot`: the catalogue is read as a
    whole, and the currency, the page setup, the mileage rates and the sets holding a floor plan are
    read by a whole load alone.
  - **The selection is the mode's.** Choosing a record, changing tab, opening a person's sheet
    from a role (`↗`) or a role's from an element (`Roles concerned`) are mode events that flush
    first, so moving between tabs through a chip is one state and the sheet it lands on is not
    deselected in the same frame. A view that creates a record reads the catalogue again and then
    asks the mode to select it (`OcptResourcesRecordCreatedEvent`, awaited), without switching tab;
    one that deletes a record asks it to forget the selection if it is that record
    (`OcptResourcesRecordDroppedEvent`). `OcptResourcesSelectionCause` says why the selection last
    moved. No view bloc reacts to a selection: nothing a view holds is scoped to the selected
    record, so a typed edit survives the user moving to another one and is written by its debounce
    or by the flush the move starts.
  - **Each view bloc owns the writes of its sheet and the typed fields of it**:
    `OcptResourcesPeopleBloc` (`pendingFieldEdits`), `OcptResourcesRolesBloc` (the role's name and
    casting notes, and each candidacy's note, one debounce for the two maps),
    `OcptResourcesLocationsBloc` (a location's fields and each set's name and notes) and
    `OcptResourcesElementsBloc` (an element's fields, and the role links the role sheet adds, being
    written from `OcptElementsService`). A write is the service, then
    `await modeBloc.reload({snapshot})`.
    Deleting a role leaves a note typed on one of its candidacies pending, as before the split.
    Removing a set or a candidacy forgets only its own pending edit; the rest of the bloc's
    debounce goes on.
  - **A flush that fails keeps its edits pending and shows the one write error**, as the schedule
    and the shot list do. A view bloc reads its own failed write, reports it to the mode with
    `OcptResourcesWriteFailedEvent` and answers `failed`: the edits that could not be written stay
    in its maps, the field keeps showing what was typed, and the next flush (the debounce, a
    selection, an export) writes them again, which clears them as for any successful write. The
    flushers are asked in the order the mode builds the blocs (people, roles, locations,
    elements) and each one is asked even after another failed, so a failure on a person never
    costs the edit typed into a role sheet: the other views write theirs. The mode's flush hooks
    answer false when a view failed, so a version preview, a package export or a workbook export
    does not run on a database missing a typed edit; a selection still moves, the pending edit
    being keyed by its record. A write that fails outside a flush is reported the same way, and
    the error is the mode's, never a view's, so a failure is shown once whichever view it came
    from. A failed read after a write that landed is not a failed flush: the mode raises the write
    error, the view forgets what it wrote and the flush goes on to the other views.
  - **`OcptResourcesExportBloc`** runs the workbook and the contact list and owns the transient
    notice. Each one first has the mode write what is pending (`flushAllPendingWrites`), then reads
    the snapshot the mode holds.
  - **The widgets.** `resources_mode.dart` wires the shell and owns the dialogs: every confirmation
    (deleting a record, removing a candidacy, merging two roles), the export panel and its options,
    the version creation and the project settings. Each slot of the shell is one view widget in
    `widgets/`: `OcptResourcesListPanelView` (left dock), `OcptResourcesCentre` (the role alert
    banner over the active tab), `OcptResourcesRightDockView`, `OcptResourcesReadOnlyBanner` and
    `OcptResourcesSearchToggle`. The centre picks one sheet view per tab (`OcptResourcesPersonSheetView`,
    `OcptResourcesRoleSheetView`, `OcptResourcesLocationSheetView`,
    `OcptResourcesElementSheetView`); each reads the mode state it is handed and wraps its sheet in
    a `BlocBuilder` on that tab's view bloc alone, so a keystroke redraws the sheet and not the
    shell. A sheet view only *asks* for an irreversible action, through a callback the mode answers
    with `OcptConfirmDialog`. The one `MultiBlocListener`-style effect of the view blocs is the
    export notice (`OcptResourcesViewEffects`). The folder holds one public type per file, and no
    widget builds a piece of itself with a `_build…` method: a part used once is a private widget
    of its file, a part shared is a widget of its own.

## The files of documents

A signed release, a permit, a photo are all copied beside the project when added (`foundations.md`,
"Binary assets", ADR 0046). The picker reads the file at once, so a refused one (too large, of a
type not admitted, unreadable) says so and adds nothing; the person, location and element services
write the file first and the row after, and take the file back when no row came to name it.

A signed release or a permit is a file of the project that arrives on another device by name only.
`OcptDocumentFileLine` shows where it stands (`OcptDocumentFileState`, `sync.md`): **Open** when it
is here, **Download** when it is not, the reason under the name when a download brought nothing.
Both are answered by `OcptDocumentFilesBloc` (`lib/ui/pages/workspace/blocs/`), one per mode that
shows documents (this one and the budget). It reads no data of the mode and writes nothing, so it
stays under a read-only preview, and a file arriving redraws its line alone: what is typed and what
is selected stay. A file deleted by hand is announced by nothing: the bloc reads the states again
after a failed opening, and the line looks at the disk again when its state changes. It registers no
flusher and takes no mode bloc, having nothing to hold back. A dialog is a route of its own, so it
is handed the bloc.

## Conflicts

Each list row (people, roles, locations, elements) carries the dot of `OcptConflictRowMark` for the
record and what it holds (positions, unavailabilities, availabilities, sets, documents), and the
four tabs carry a dot when a record of the tab has one (`ocptResourcesTabsInConflict`). The sheet
opens, inside its scroll view, with `OcptConflictInspectorGroup`. A long-text field in conflict
tints its label and border (`OcptResourcesSheetField`); the unavailability and availability rows
keep a local copy of their fields, so they hand their pending edit to the flush the conflicts bloc
runs before a decision (`ocptRegisterEditHandover`) and show the decided value when their row
changes. `OcptResourcesConflictHost` opens the tab and selects the record of an object a conflict
is about (`OcptResourcesObjectRevealedEvent`).

## On a phone

The lists are the mode's home screen (`isLeftPanelFirst`, see `foundations.md`): the mode opens on
them while no record of the active tab is chosen (`OcptResourcesState.isCentreEmpty`), picking or
creating one shows its sheet, and deleting it, or the system back, returns to them. A mode reached
to reveal a record shows its sheet.

A sheet is one column there: the person's and the element's photo sits above their fields, the cards
of a line follow one another (`OcptResourcesCardRow`), and the permit status of a location and the
name of an element take lines of their own. The role sheet needs none of it.

## The help

The mode has help pages (the common mechanism is in `foundations.md`, "The help of a mode").
`ocptResourcesHelpPagesOf`
(`lib/ui/pages/workspace/modes/resources/widgets/ocpt_resources_help_pages.dart`) builds five: the
four lists with the add button at the foot of a list (on a tablet's compact layout, where the lists
are in a left panel closed at first, the page says to open it with the toolbar's left panel button;
on a phone, which opens on them, it says so and how to come back to them), the
roles that come from the screenplay and whose name is not typed, the candidates card of a role where
retaining a person, already in the address book, casts them, the unavailabilities card of a
person's sheet, whose days the shooting schedule reads, and the gear to give back, with what the
sheet of a camera body says. The drawings are the mode's own widgets over invented data:
`OcptResourcesTabBar`, `OcptRoleSheetHeader`, `OcptRoleSheetCandidatesCard`,
`OcptPersonSheetUnavailabilitiesCard` and `OcptElementsList`, the last one read at a fixed moment.
The first page reads the layout from the width of the dialog's context, so it follows a window
resized while the help is open.

`ocptResourcesCanOpenHelp` refuses a read-only preview and a mode reached by a request to reveal a
record or a conflict's object, which has a place to go to: the view latches that at its first build,
since the workspace clears the request at once; an empty address book does not prevent it. The entry
`Help for this mode` is the first of the `⋮` menu, which the reset of the panel layout follows.
`resources_mode_help_test.dart` makes each gesture in the mounted mode (the tabs and add buttons,
the drawer on a compact layout and on a phone, a role from the screenplay, a retained candidate, an
unavailability); the resources scenario harness and `resources_mode_test.dart` turn the automatic
help off in their set-up.
