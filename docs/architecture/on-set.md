<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# Architecture — the on-set mode

Following the shoot from the set: which shot is being shot today, and whether it is done.

The decisions behind it are recorded in ADR 0039 (owned photos), 0040 (the live state of the
shoot), 0041 (recording devices, reels and verified numbers), 0042 (take notes and planned sound
are rows) and 0043 (files travel through the relay as blobs).

## What the mode is

- The mode lives in `lib/ui/pages/workspace/modes/on_set/` and sits between the schedule and the
  budget in the mode switcher (`OcptWorkspaceMode.onSet`). It is **phone first**: the centre
  (`OcptOnSetView`) is one column of at most 480 px, centred, on a narrow area, and takes the other
  two layouts of "The three layouts" below on a wider one, with no dock. The toolbar carries a chip
  naming the day followed (`D2` and the role, with a chevron icon), which opens the day sheet; the
  bottom bar opens `Next up`.
- It reads **the whole schedule and every episode's shot list**, like the schedule (ADR 0019): a
  shooting day belongs to no episode, so the shell draws no episode selector. The read is the one
  the schedule uses, `ocptReadShotLists` (`lib/ui/pages/workspace/blocs/ocpt_shot_lists_read.dart`),
  and the day's order and hours come from `OcptSchedulePlanSnapshot` built over empty catalogues,
  since this mode only reads blocks, hours and shots.
- It follows **one day at a time**. `ocptOnSetDefaultDay` (`lib/models/rules/ocpt_on_set_day.dart`)
  picks today's day, failing that the next one to come, failing that the last one shot. A project
  with no day gets a screen saying so and a button that switches to the schedule: no shot can be
  designated without a day.
- It has no dock, so no `Conflicts` tab of its own. A conflict about one of its objects is opened
  from the tab of a mode that has one, and `OcptOnSetConflictHost` then brings the object into view
  once the mode is loaded (its day followed, its shot looked at); a decision waits for what the
  mode holds unsaved (`OcptConflictFlusherScope`).

## The data

- **`active_shots`** (`OcptActiveShotsTable`) holds the shot being shot on each day. It is
  synchronised, so every device of the crew sees the same current shot, and the row's **id is the
  shooting day's id**: two devices designating a shot on the same day write the same row, which the
  field-level merge settles (the last designation wins, no conflict is raised — the table is
  `ocptConflictModelessTables`, every column ignored by `ocpt_conflict_policy.dart`). A cleared
  designation is a row with a null `shotId`, never a delete (ADR 0010).
- `active_shots` is **out of the version payload and its digest**, on purpose: it is the living
  state of the shoot, and restoring a version would move the screen of the whole crew to the shot
  that was current when the version was saved. The reason is written beside the table.
- **`takes`** (`OcptTakesTable`) holds the takes of the shots: one row per attempt, with its
  number, the shooting day it was made on, the verdict of the script supervisor (`result`:
  undecided, good, partly good, no good), whether it is circled, whether it was shot without sound (copied
  from the shot when the take is created), how long it ran and when it was recorded. It is
  synchronised, **and in the version payload** (format 5) and its digest: unlike the designation,
  the takes are the record of the shoot, which a version must be able to bring back. Its id is
  deterministic (`ocptTakeId`: the shot's id and the number), so two devices that write take 3 of a
  shot at the same time write the same row. A take stays a row of its shot whatever the day it was
  made on: the `shootingDayId` only says when.
- **A shot that has live takes cannot be deleted** (`OcptShotListService.deleteShot` answers
  false). Its takes are the record of what the cameras and the recorders hold, which the script
  supervisor's report owes the editor, and the shots after it would take numbers the slates
  already used: the takes are deleted first. The two gestures that delete a shot (the shot list's
  `Delete shot` and the duplicate banner's `Delete mine`) say so in a notice and ask nothing. A
  sound-only take improvised on set is no take of the shot it is attached to: it holds nothing
  back, and only loses the attachment. **An episode whose shots have takes is kept the same way**
  (`OcptScreenplayService.deleteEpisode`): the project settings count them at each request
  (`countTakesOfEpisode`) and say so instead of asking. So `OcptTakeCascadeOps`, which both
  deletions still run, buries the notes and the photos about the shots and frees the sound-only
  takes attached to them.
- **The recording devices** are six synchronised tables, all in the version payload (format 5),
  its digest, `applyPayload` and `hydratePreview`, and in the conflict registries (the two that
  came last, `media_cards` and `on_set_settings`, are described in the next bullet):
  `recording_devices` (a camera or a sound recorder, its short name, how it numbers its files:
  in sequence or after the slate), `recording_inputs` (a microphone of a recorder: its name, its
  kind `boom`, `lavalier`, `plant` or `other`, and for a lavalier the role that wears it, a
  nullable reference; a deleted role leaves the microphone without its wearer, and a merged role
  hands it over), `media_loads` (a reel of a device: its label, the day it was
  mounted, the physical card it sits on and the offload columns, written by the card tracking
  below) and `take_media`
  (what one device recorded of one take: its reel, the number of the file, the lens, the camera
  body as a nullable reference to the element that is it, `elementId`, whether the number was
  verified, and the opinion on the file). The body is on the line and not on the camera, which is a
  position of the set: who shot what stays readable after a change, even in the middle of a reel. A
  body removed from the catalogue leaves its id on the lines. Their ids are deterministic
  (`OcptTakeMediaOps.deviceId`, `loadId`, `lineId`), so two devices that declare camera A, open
  reel A003 or write the line of a take write the same row. Deleting a shot, an episode or a take
  buries its lines; a device that has live lines cannot be deleted
  (`OcptOnSetMediaService.deleteDevice` answers false), and deleting a recorder buries its
  microphones. **The opinion of a device is its own**:
  it never changes the verdict of the script supervisor on the take.
- **The physical cards and the offload tracking** (the screens are described in the next bullets).
  - **`media_cards`** is a physical card the crew holds in hand (`OcptMediaCardsTable`): a `kind`
    (camera or sound recorder, as the devices), the `label` stuck on it ("Card 2") and a `sortKey`.
    Its id is deterministic on the kind and an ordinal (`OcptOnSetMediaCardsService.cardId`). **A
    card stores no state**: it is told apart from a reel, which is the number written in the file
    names and never reused, and which a card holds one after another. `media_loads.cardId` is a
    real reference to it, and what a reel's offload columns say (`offloadedAt`, `offloadedBy`,
    `backupCount`) is what the card's state is read from. A card that has ever held a reel, even a
    buried one, cannot be deleted (`deleteCard` answers false).
  - **`on_set_settings`** is one synchronised row with a deterministic id, holding the crew's
    choices about the mode; its one column, `tracksMediaOffload`, is **off by default**. It is
    synchronised and not a `project_info` column, which stays on one device, because the script
    supervisor's device must know that the camera department tracks its cards. A version written
    before these two tables (still payload format 5, whose keys are then absent) reads as no card
    and the option off, and restoring one buries the cards and the row.
  - **The rules** are in `lib/models/rules/ocpt_media_card_rules.dart`. *Only reels that carry a
    card count*, in the states, the counts and the alert, so that turning the option on in the
    middle of a shoot does not raise the reels from before. A device's **current reel**
    (`ocptCurrentReelOf`) is its latest reel unless that reel is offloaded, in which case it has
    none. A card's state (`ocptMediaCardStateOf`, an `OcptMediaCardStatus` naming the reel and the
    device) is read from its latest reel: *to offload* (out of its device and not offloaded),
    *single copy* (offloaded with one copy), *in a device* (the reel its device shoots) and
    *reusable* (two copies or more, or never used). The card list is ordered in that same sequence
    (to offload, single copy, in a device, reusable), each by `sortKey` (`ocptMediaCardStates`).
    `ocptNextMediaCardLabel` gives the next free label ("Card 1", "Card 2"…) from an already
    translated pattern holding `{number}`, since no model sees a `Tr`.
  - **The alert** (`ocptMediaCardAlert`, for the script supervisor and the director) rises in two
    cases only, and never when the option is off: a reel of an earlier shooting day is not offloaded
    (the red `earlierDay` level), or the last shot of the day is validated and a reel of the day is
    not offloaded (the amber `endOfDay` level; a card still in its device counts, since it is to be
    offloaded before leaving). Only the latest reel of each card counts, as on the cards row and in
    the list: a card put back in service without being offloaded leaves its old reel out of the
    alert. The first wins over the second. Nothing rises during the shoot for a reel of the day: a
    card in the camera is no alert, while a reel of an earlier day that was never offloaded raises
    the red level even when the card is still in its device.
  - **`OcptOnSetMediaCardsService`** (exposed as `OcptProjectsManager.onSetMediaCardsService`)
    writes it: `setTracksMediaOffload`, `createCard`, `renameCard`, `deleteCard`, `putCardInDevice`,
    `markReelOffloaded` (now, by whom, one copy), `addReelCopy`, `setReelOffloadedBy` and
    `undoLastReelAction` (a copy taken back, then the offload). An action with nothing to act on
    writes nothing. `OcptOnSetMediaService.loadMedia` reads the live cards and the option into
    `OcptOnSetMedia`. `putCardInDevice` goes two ways. **With a take**, the take's line goes on the
    reel (attaches the card to the current reel when that one has none and the reel asked for is the
    same, otherwise opens the reel asked for with the card and moves the take's line to it as
    `startNewReel` does; "no card" is a valid choice; "not formatted" goes back to the card's latest
    reel and carries its numbers on). **With no take**, which is how a card is changed *between*
    two takes, no line moves: the current reel's card is set (even replacing one, or removed with
    "no card"), another label opens a reel with the card and no shooting day, and "not formatted"
    mounts the card's latest reel again (its own device) or opens its label on this device.
  - **The reel after an offload, and after a card mounted between takes.** A take carries on the
    reel of the device's previous line, unless that reel is offloaded: it then opens the following
    one by itself (`A003` gives `A004`, first clip `C001`, no card, number unverified; a recorder
    opens its next folder of the day, `261209-2`, its file number running on as it does without
    it). The reel a device goes on with is decided by one rule, `ocptReelMountedAfterLastLine`,
    which every pre-fill shares (the new take, a camera added to a take, the first take of a
    camera, a recorder's line): the device's *latest reel when it is still open and was mounted
    after the `recordedAt` of the take of its last line*. It is taken first, which also covers a
    later reel left by a deleted take; a camera that counts on follows the last live file already
    on that reel (`OcptTakeMediaOps.numberAfterLastFileOf`) and restarts at the first clip when it
    has none, a recorder's number always runs on, and a mounted folder is taken only when its
    base is the day of the take (`ocptDayFolderBase`): when the day changed and the latest folder
    holds no live line yet, the folder of the new day takes over its card. Otherwise a label the
    device already carries is passed over (`OcptTakeMediaOps.reelAfterOffload`). A card put back
    "not formatted" makes its reel the latest of the device again (`mountedAt` moves), so the takes
    after it stay there. **The first line put on a reel with no shooting day gives it the day of
    the take** (`OcptTakeMediaOps.claimReelDay`), so an empty reel counts in no alert, and a card
    whose latest reel has no day and is out of its device is *reusable*, not to offload. With the
    option off every pre-fill is unchanged.
- **The cards screens.** Everything about a card is **absent, not greyed out** while the option is
  off, with two exceptions that both open the short sheet of the option
  (`OcptOnSetPanel.cardTracking`: a switch row and the sentence saying it applies to the whole
  crew). The first is a row of the day sheet, `Card tracking · off` (`on`) with a chevron icon:
  last for the roles that do not note cards, and right under the roles for the director of
  photography and the sound. The second is the dashed row `Card tracking · off` that
  `OcptOnSetCardsRoleRow` draws, for those two roles alone, at the very place where it draws its
  state once the option is on, so that the option is found where the cards will be; it is withheld
  under a read-only preview, which cannot turn it on. Under a read-only preview the row reads
  and the switch is withheld. The option turned off keeps its data. With it on:
  - **The cards row** of the director of photography and the sound (`OcptOnSetCardsRoleRow`) is
    one 56-pixel row under their devices: an icon, one phrase and a chevron, opening the cards
    sheet on the segment of the role. The phrase is the answer of `ocptMediaCardsSummaryOf` for
    the kind of device (`OcptMediaCardsSummary`: a level, a count and the age of the oldest reel
    to offload, in `lib/models/rules/ocpt_media_card_rules.dart`), worded by
    `ocptOnSetCardsSummaryTextOf`: `Cards · none declared`, `Cards · nothing to offload`,
    `N cards to offload` (`1 card from yesterday to offload`, `N cards to offload, some from a
    past day`), `N cards with a single copy`. A red warning triangle (the error colour of the
    cards sheet) goes with cards to offload and an amber one with single copies, with an outline of
    the same colour; the quiet states have neither, and no state is green. The alert row stays the
    script supervisor's and the director's.
  - **The cards sheet** (`OcptOnSetPanel.cards`, `OcptOnSetCardsSheet`) has two segments,
    `Picture` and `Sound`, and one 56-pixel row per card in the order of `ocptMediaCardStates`,
    the cards to offload first (a card still in its device that rings the alert goes with them,
    above the single copies): its label and one sentence naming the reel (`to offload · reel
    B001, yesterday`, `single copy · reel A002`, `in camera A · reel A003`, `reusable`, `never
    used`; `folder 261208` for a recorder; a card in its device that rings the alert reads `to
    offload, in camera A · reel A003`). Red triangle for the cards to offload and for those cards in
    their device, amber for the single copies, and nothing is ever green. `Add a card` proposes the
    next name from `ocptNextMediaCardLabel` (`Card 3`, `Card S1` for sound); a name is unique
    among the live cards of the project, case apart (`ocptIsMediaCardLabelTaken`). **Read only**
    (the list the alert and the production row open, and a preview): the same rows, none opens,
    no add button.
  - **The record of a card** shows its latest reel (`Reel B001 · D1 · 8 clips`) and what its state
    asks for: `Offloaded` for a card to offload, `+ 1 copy` for a single copy, `Put in a camera…`
    for a reusable one (a grey sentence when no device is declared, a device being born with the
    first take; a pick sheet when there are several), `Change card…` with a secondary `Offloaded`
    for a card in a device. Under them, once the latest reel is offloaded, the field `By`
    (pre-filled on the mark with the name of this device when it has one, written through a
    debounce and flushed on submit or blur) and `Undo the last action`, then the history of its
    reels, `Rename`, and `Delete` for a card that never held a reel, confirmed through
    `OcptConfirmDialog`.
  - **The change of card** (`OcptOnSetCardChangeSheet`, full height) asks which card is now in the
    device. Cards that can be reused are single-choice rows with why (`Card 4 · never used`, `Card 1
    · backed up`); `N other cards` unfolds the rest with the reason, one in a device shown and not
    choosable; then `New card…` (declares it and chooses it) and `Do not track the card`. A card
    whose reel has one copy or is not offloaded is asked about first through `OcptConfirmDialog`,
    then offers `Formatted` (the default) and `Not formatted: carry on reel A002`; the reel stepper
    (`OcptOnSetReelStepper`, shared with the new reel sheet; a recorder has none) is hidden for the
    second. The proposed reel is `ocptReelProposedForCardChange`: the device's current reel when
    it has no card or, between takes, no live line yet, otherwise the next free label. It is
    reached from the `⋯` menu of a device in the devices sheet of a take, where `Change card`
    replaces `New reel` and the card passes that take, and from the record of a card, which passes
    none (`putCardInDevice` with `takeId: null`) and preselects the card. A card that left its
    device before it was offloaded is told once in a transient line (`Card 2 (reel A003) goes to
    the offload.`), in the devices sheet or in the list. The devices sheet's device card reads
    `Card 2 · Reel A003`.
  - **The rows and the alert.** The bodies of the director of photography and of the sound carry the
    cards row described above, under their devices and above the storyboard, present before the
    first take. It counts as to offload a card still in its device in exactly the two cases of the
    alert (its reel is of a day before the one followed, or of that day once its last shot is
    validated), through the one predicate `ocptIsMediaCardAlerting`, and never otherwise during the
    shoot; the list of the cards marks those cards with the red triangle too. The production body
    has `1 reel to offload` with a chevron icon when any is to offload, over every kind, opening
    the list read only. The script supervisor and
    the director get the alert as the first row of their body (`OcptOnSetCardAlertRow`, a triangle
    and one sentence from `ocptMediaCardAlert`: red `1 card from yesterday is not offloaded` — `from
    a past day` when a reel is older than the day before the day followed — or amber `2 cards to
    offload before leaving` once the last shot of the day, in running order, is validated), opening
    the list read only. When it shows, the line of a sound-only take in progress is not shown. The
    alert and the states are computed once in `OcptOnSetState` (`mediaCardAlert`,
    `mediaCardStates`), not in a `build`.
- **Sound-only takes.** A take is a `picture` or a `soundOnly` one (`takes.kind`, `OcptTakeKind`).
  A sound-only take also carries its nature (`soundOnlyKind`: lines, ambience, room tone, effect),
  a free `label`, and what it is attached to: a shot (`shotId`) and one of its takes
  (`relatedTakeId`), a location (`locationId`), a set (`setId`) and any number of sequences, which
  are the rows of the synchronised table **`take_scenes`** (a deterministic id on the take and the
  sequence, `OcptTakeSceneOps`; a detached sequence is a tombstone). `take_scenes` follows
  `take_media` everywhere: the version payload (format 5), its digest, `applyPayload`,
  `hydratePreview`, the version JSON and the conflict registries.
  - **Two kinds of sound-only take share the table.** The take of a *planned* sound-only shot (a
    shot with a `soundOnlyKind`) is keyed like a picture take on its shot, copies the nature and
    the title of the shot (its `framing`) and is proposed an attachment to the sequence of the
    shot. A take *improvised* on set has the id `ocptSoundOnlyTakeId`, a hash of the day and its
    number, numbered per day across every nature, and is attached to nothing by default. The two
    are told apart without a column: a sound-only take whose id is not the one of its shot's take
    is improvised (`ocptIsImprovisedSoundOnlyTake`).
  - **An improvised take may name a shot and is still not a take of it.** Everything that counts
    or lists the takes of a shot (the take body, the next number, the circled check, the status
    bar, the validation, the camera lines) therefore reads `takesByShotId` of the mode state,
    which holds the picture takes and the takes of a planned sound-only shot only; the improvised
    ones are the separate `soundOnlyTakes` list. Deleting a shot buries its own takes and only
    loses the improvised one's attachment, and a take it was related to loses that link too.
  - A sound-only take has recorder lines only (`prefillRecorders` with `isSoundOnly`; the recorder
    `Son` is born when there is none) and consumes the next number of each recorder. A recorder
    numbering after the slate is proposed the prefix of its last number, the rest left to type.
  - **The script verdict and `Circled` exist for lines only** (`ocptSoundOnlyHasVerdict`); an
    ambience, a room tone and an effect carry neither. The attachments proposed at creation come
    from `ocptProposeSoundOnlyAttachments`: lines go to the current shot (and to its last take when
    a recorder said it was no good or partly good for sound, `ocptIsFlawedForSound`: a spoiled line
    is why wild lines are recorded), an ambience or a room tone to the set of the
    shot's slot, else to its location, an effect to the current sequence.
- **Notes on a take are tags.** A note is a row of the synchronised table **`take_tags`**: the take,
  a phrase of the seeded vocabulary stored by its **key** (`phraseKey`, worded in both ARB files; a
  rewording never rewrites a project) or a text typed on set (`label`, kept as typed), the family
  it is listed under (`OcptTakeTagFamily`: image, sound, acting, dialogue, continuity, form,
  directing, other), and what it names when it needs to: a character (`roleId`), a camera
  (`deviceId`) or a microphone (`inputId`). The id is deterministic on the take, the key (the
  phrase key, or the typed text trimmed and lower-cased, under a `phrase:` or `text:` prefix so a
  typed word never collides with a phrase), the role, the device and the input
  (`ocptTakeTagId`): two devices that note the same thing write the same row, a cross is a
  tombstone and adding the tag again revives that row. Every column is `ignored` in the conflict
  policy, tombstone included, so a tag is never a conflict. "False start" and "Incomplete" are
  ordinary tags of the form family. `take_tags` follows `take_scenes` everywhere (payload format
  5, digest, `applyPayload`, `hydratePreview`, version JSON, registries, ownership references);
  deleting a take, a shot or an episode buries its tags (`OcptTakeTagOps`). A role that is merged
  or deleted is not rewritten in the tags that name it, since the id contains it: the tag keeps
  its text and loses the name.
  - **What the sheet offers.** `ocptMostUsedTakeTags` builds the six chips ("False start" and
    "Incomplete", the two tags most placed in the project, the two placed most recently, a tag
    never shown twice and a freed place filled by the next most placed, then the vocabulary order),
    and `ocptSearchTakeTags` the proposals of a typed text (every phrase one of whose words starts
    with it, in any family, and the tags typed in the project; case and accents ignored).
  - **One question at most.** `OcptOnSetTagsBloc.questionFor` asks only when there is something to
    hesitate about: "Who?" for a dialogue tag on a shot with characters, "Which camera?" for an
    image tag on a take with two cameras or more, "Which microphone?" for a sound tag when the
    recorders of the take carry two microphones or more; every question has its way out ("Without
    saying", "All cameras"). Nothing is asked otherwise.
  - **Where it shows.** The notes sheet is the `notes` panel of the mode; it opens from the take
    screen and from the sound-only sheet, and closes back onto the one it came from. The take
    screen lists the tags with their crosses under an "Add a note" button, and the takes journal
    shows them in grey under each take. Under a read-only preview the crosses and the button are
    withheld.
- `OcptOnSetService` (`lib/managers/projects/services/`) reads and writes both, answering an
  `OcptDatabaseStatus` like every project service, and refuses a write on a read-only preview.
- **What validating a shot writes is the shot list's own `status` column**
  (`toShoot`, `shot`, `retake`). The shot list and the schedule show it without being told, and
  nothing else keeps the progress of the shoot. Undoing a validation writes `toShoot`; `To redo`
  writes `retake`.
- The size of the text is a preference of the device (`OcptPropertiesManager.onSetTextSize`),
  never shared.

- **Continuity notes are rows of `on_set_notes`.** A note is a synchronised row holding a topic
  (`OcptOnSetTopic`, stored by name: continuity, costume, hair and make-up, props, set dressing,
  axis and eyelines, dialogue, editing), a text, an optional character (`roleId`) and what it is
  about: one shot (`shotId`) or a whole sequence (`sceneId`), never both. Its ids are lookup
  references, so a merged role or a deleted shot is not rewritten; deleting a shot or a take's
  episode buries its notes (`OcptOnSetNoteOps`). The table follows `take_tags` everywhere: payload,
  digest, `applyPayload`, `hydratePreview`, version JSON, conflict registries and ownership.
  `OcptOnSetNotesService` writes it, and a note is ordered by `sortKey`.
  The rules are in `lib/models/rules/ocpt_on_set_continuity.dart` (a sequence's notes grouped by
  topic, its characters) and `ocpt_on_set_note_suggestions.dart` (earlier texts proposed while
  typing, matched on the start of a word, accents and case ignored).

- **Continuity photos are rows of `assets`** that the app owns (ADR 0039). A photo is an asset of
  kind `onSetPhoto` about exactly one of a sequence (`sceneId`), a shot (`shotId`) and a take
  (`takeId`; the screens only offer the first two), under a topic (`OcptOnSetTopic`, the notes'),
  naming a character (`roleId`) when it does, with `label` as its caption. Its two files are the
  app's own, written once beside the `.ocpt` (`assets/<assetId>/<short digest>.jpg` and the sibling
  `….thumb.jpg`), and the row carries the SHA-256 of each and the size of the image
  (`contentDigest`, `thumbnailDigest`, `byteLength`). The columns follow the notes' everywhere
  (payload, digest, `applyPayload`, `hydratePreview`, version JSON, conflict registries, ownership
  references); a folded sequence and a merged role re-point `sceneId` and `roleId` like they do a
  note's, and deleting a shot or a take buries its photos (`OcptOnSetPhotoOps`), a sequence's photos
  staying. Removing a photo tombstones the row and **never deletes a file**.
  - **Size.** 2048 px on the long side, JPEG quality 60, a 320 px thumbnail at quality 50 made from
    the reduced image (`OcptOwnedImageSpec.onSetPhoto`, `ocpt_owned_image_spec.dart`, which sizes
    each kind of owned image). On Android and iOS `image_picker` reduces at capture and the encoder
    only makes the thumbnail, keeping the bytes when they are a JPEG of the right size, under the cap
    below, with no rotation to bake in; on a desktop, which has no camera, a file chooser (the ACT
    `FileSelectorManager`) hands over any picture and `OcptOwnedImageEncoder` decodes it, rotates it
    upright, lays it on white where it is transparent, resizes it and encodes it, in an isolate. An
    image heavier than 2 MiB, what a relay accepts for one file by default, is encoded at quality 55
    (70 first for a kind above it), then loses a quarter of its long side until it fits. The same
    source gives the same bytes, hence the same digest. **What is written must be a JPEG**: the
    first bytes are read, and a picture that does not come out as one (a HEIC iOS did not convert)
    is refused with a notice rather than stored in a format Linux and Windows cannot show.
  - **Who does what.** `OcptOnSetPhotosService` writes the two files through `OcptOwnedImageStore`
    (to a temporary name then renamed, an existing file left alone), then asks `OcptAssetsService`
    for the row; the platform picker is the `OcptOnSetPhotoPicker` seam
    (`OcptPlatformOnSetPhotoPicker`), which `OcptOnSetMode` takes from a test.
    `ocptAssetLocalPathOf` resolves what a row's `path` names.

## The blocs

- `OcptOnSetBloc` is the mode bloc (ADR 0034). It holds the data, the day followed
  (`selectedDayId`), the shot looked at (`consultedShotId`, this device's alone), the open sheet
  (`OcptOnSetPanel`) and the text size. Its reload scopes are `plan` (the schedule and the shot
  lists) and `onSet` (the designations); a change applied from a replica reloads both. A reload
  drops a day or a shot looked at that disappeared.
- The mode owns twelve view blocs, one per view with a selection or writes of its own. The ones
  described under their screens are `OcptOnSetTagsBloc` (notes on a take), `OcptOnSetNotesBloc`
  (continuity notes), `OcptOnSetAllShotsBloc`, `OcptOnSetSoundOnlyBloc` and `OcptOnSetExportBloc`;
  the others follow.
- `OcptOnSetShotBloc` writes what a tap on the shot does — designating,
  validating, undoing, redoing — through `writeImmediately`, then asks the mode bloc to read the
  data again. A failed write sets `hasWriteError`, which the mode turns into a notice.
- `OcptOnSetTakesBloc` writes the takes — adding one, setting its
  verdict, circling it, deleting it, starting and stopping its timer — through `writeImmediately`,
  then asks the mode bloc to read the data again. It holds three things that are this device's
  alone and never written: the take being reviewed (`reviewedTakeNumber`, null for the latest),
  the number the next take was asked to start at (`skipToNumber`) and the timers' start instants
  (`startedAtByTakeId`). A move of the selection forgets the first two; a reload forgets a reviewed
  take that is gone, and the number asked for once the shot being shot has a take at that number
  or above (a gesture of this device or of another), as the mode forgets it when the shot being
  shot changes (it keeps the shot it was asked for, `askedTakeShotId`).
- `OcptOnSetPhotosBloc` is the view bloc of the photos, apart from the notes' because it has a
  selection of its own (the photo the viewer shows), a draft that lives while a picture is reduced
  off the UI thread, and writes through another service. It holds the draft (the two encoded files,
  the scope, the topic, the character and the caption), writes it on "Save" through
  `OcptOnSetPhotosService`, pushes the gesture like the notes' bloc, and opens the three panels
  `photoSource`, `photo` and `photoViewer`. The mode reads the photos with the `onSet` scope.
  It also holds the **transfer overview** (`OcptAssetTransferOverview`) of the photos: it listens
  to the sync manager's `assetTransferChanges`, asks it to prefetch the images of the day's
  sequences, reads the overview back (`describeAssetTransfers`) and hands each tile its state. A
  project with no sync manager or no running session simply has an empty overview, and every tile
  shows the files as they are. Opening the viewer on a photo whose image is not here asks the
  manager to fetch it.
- `OcptOnSetNewShotBloc` and `OcptOnSetShotSheetBloc` are the view blocs of the shot added on set
  and of the shot sheet, described under the take body below.
- `OcptOnSetMediaBloc` is the view bloc of the sheet of the devices (`OcptOnSetPanel.devices`,
  opened from the devices line of the take screen, or from an equipment line of the director of
  photography or the sound, which narrows it to one trade: `sheetScope`, widened by a row of the
  sheet; opening a sheet already open keeps its corrections, and asks what they owe the following
  takes before moving it to another take). It writes through `OcptOnSetMediaService`,
  asks the mode bloc to read the data again, and pushes each gesture at once
  (`OcptOnSetGesturePush`). It holds the take the sheet is about, the short sheet open over the
  cards (`OcptOnSetMediaSubSheet`: add a camera, rename, new reel, the shift question), the numbers
  corrected since the sheet opened and what the last verification did.
- `OcptOnSetCardsBloc` is the cards view bloc: the option, the sheet of the cards
  (`OcptOnSetPanel.cards`), the option sheet (`OcptOnSetPanel.cardTracking`) and the change of card
  that the devices sheet of a take also shows in its own place. It owns every write of
  `OcptOnSetMediaCardsService`, and holds the segment, the sheet over the list
  (`OcptOnSetCardsSubSheet`), the card and the device it is about, the choice made in the change of
  card, who offloaded a reel as typed (a debounce, a flush, `flushPendingWritesWithoutState`) and
  the card that just left a device. It never references the other view blocs.
- **File numbers** (`lib/models/rules/ocpt_take_prefill.dart`, `ocpt_trailing_number.dart`,
  `ocpt_media_verification.dart`). A new take is born with one line per device that had a line on
  the previous take of the project, all shots together: the number follows the device, not the shot.
  A device numbering in sequence is proposed the number that follows (`C012` gives `C013`, the zeros
  kept), the reel, the lens and the camera body are carried on. Setting a body
  (`OcptOnSetMediaService.setCameraBody`) writes that take's line alone; see "The camera body"
  below. The very first take of a
  project starts the camera A on reel `A001` at `C001`. A line is born **unverified**; a verified
  number cannot be typed over. **Verifying a line verifies the earlier unverified lines of the same
  device and reel in one transaction**, and the transient line
  `Verified, along with N earlier takes · Undo` takes them all back; opening the lock of a verified
  line touches that line only. A number corrected during the sheet raises, once, when the sheet
  closes, the question `Shift the N following takes too?` if later takes exist on the same reel:
  `Shift` moves them by the same gap and puts them back to unverified, `This one only` leaves them.
  A `New reel` restarts the file number at the first clip of the reel and unverifies the line; the
  takes that follow carry the new reel.
- **Sound** (`lib/models/rules/ocpt_recorder_numbering.dart`). The first take of a shot copies
  `takes.isMos` from the shot, and every later one from the shot's last take, so that sound put
  back or taken off on set holds for the takes that follow while the shot list stays as planned.
  The sheet's `With sound | Without sound` control changes it for that take alone: going
  to `Without sound` buries the take's recorder lines, coming back writes them again, proposed and
  unverified. A take with sound has a line per recorder; a take without sound has none, so the
  recorder's counter does not advance. The first recorder, `Son`, is born with the next take with
  sound whenever the project has none. A recorder's reel is a **day folder** `YYMMDD` (a second
  card of the day is `YYMMDD-2`), the recorder follows the latest take that has a line of its own,
  and a new folder never resets the number, which starts at `0001`. Sequential numbering behaves
  as a camera's; slate numbering composes the shot code and the take (`2-3-T04`) and never
  shifts. **The shift question, the cascade of a corrected number and the verification of the
  earlier lines run across the folders of a recorder**, where a camera's stop at its reel: the
  number runs on from one folder to the next, so a correction in `261209` moves the later lines of
  `261209-2` too, and verifying a line vouches for every earlier one. Slate recorders are never
  asked. A recorder's opinion never changes the verdict of the take.
- **Take numbers.** The next take is the highest number among the shot's live takes plus one
  (`ocptNextTakeNumber`), so deleting the last take gives its number back and deleting one in the
  middle leaves a hole. `Skip to number…` is honoured upward only: a number not strictly above the
  computed one is refused, and the request is dropped once the take exists.
- **The timer** lives in `OcptTakeTimers`, held in memory by `OcptProjectsManager.takeTimers` and
  cleared when the project closes, so it keeps running when the mode is left and comes back. Only
  the instants are held; the duration is written when the timer stops. A take keeps the duration
  it was given: `Start` on a take timed already creates the next take of the shot being shot and
  times that one, and is withheld on a timed take of a shot only looked at. A `Start` on the take
  just stopped is ignored while its duration is being saved and for 600 ms after the stop, the
  time a second tap on the same spot takes, since `Start` sits where `Stop` was; a deliberate
  `Start` later makes the next take.
- **The first take of a shot is shown ready, and written by its first gesture.** While the shot
  being shot has no live take and is not validated, `OcptOnSetState.pendingTake` holds the take it
  would get (`OcptPendingTake`: the take with its deterministic id, and the recording devices as
  the creation will leave them). It is **planned, not read**: a pure rule
  (`ocptPlanNewTake`, `lib/models/rules/ocpt_new_take_plan.dart`) plans the rows of a new take
  (the take, its lines, and the devices, reels and inputs it brings) from the takes and the media
  it is given. The state plans the pending take from what the mode bloc already holds, in a
  `late final` getter, so a designation emits **one** state carrying the new shot and its ready
  take, and looking at a shot reads nothing and writes nothing (no transaction, hence no table
  notification: a test watches the tables while the mode is reloaded and a shot looked at).
  `OcptTakeCreateOps.create` plans with the same rule from what its transaction reads and writes
  that plan, so what is shown is by construction what the first gesture writes. `ocptPendingTakeTarget`
  (`ocpt_pending_take.dart`) says whether there is one and which number it carries, the one
  `Skip to number…` asked for (the takes bloc tells the mode with
  `OcptOnSetAskedTakeNumberChangedEvent`, mirrored on the mode state as `askedTakeNumber` with the
  shot it was asked for) or 1. The take is **kept apart from the shot's takes** (`takesOf`,
  `takesByShotId`, `hasAnyTake`, the progress, the log, the report and the all-shots filter never
  see it); `takeById`, `mediaForTake` and `pendingTakeFor` do answer it, which is how the sheets
  and the bodies read it: a sheet about a take (a change of card, the devices of a take) reads
  `mediaForTake`, never the project's own media, which holds no device before the first take.
  There is none for a shot only looked at, for a validated shot, with no day, or under a
  read-only preview. A **sheet about a take keeps the pending take it was opened on**
  (`retainedPendingTakes`, filled when the notes, the devices or the cards sheet opens and emptied
  when it closes; two when one opened over another after the shot changed): if another device
  designates another shot meanwhile, what is typed in the sheet and a timer started under it are
  written on that take, with its own shot and day. A write whose take is neither saved nor kept is
  reported (the view's write error), never dropped silently.
  The rows a creation brings are **defaults nobody typed** (the verdict, the circle, the proposed
  file numbers, the reel it opens, the devices it declares): when no row exists yet they are
  stamped at the floor (`floorColumns`, as the other creations do), so they never beat what a
  person typed on the same take on another device, whatever its clock, and never journal a
  conflict. Only the columns that say which take or line a row is, and the gesture's own columns,
  carry a real stamp; a row a deleted take left behind is rewritten with real stamps. A take
  judged then deleted on another device, which this one had not heard of when its first gesture
  recreated it, therefore comes back with what was said of it: nothing is lost.
  The **first gesture** on it creates it and applies, in one transaction:
  `OcptOnSetService.writeOnTake` runs `OcptTakeCreateOps.ensure` and then the gesture's own write,
  and a failure of either rolls both back. `ensure` leaves a live take of that id **exactly as it
  is**: two devices making the first gesture end on the same row (the id is deterministic), and the
  second gesture applies to the take the first one made and judged, where `createTake` would have
  rewritten it. A tombstone under that id is rewritten fresh. The gestures that go through it,
  by event (every other event of a view carries no take, or a take that exists). `Start` on a
  displayed take reads it back once ensured: if another device saved and timed it meanwhile, the
  next take is created and timed instead, never overwriting a duration:

  | Event | On the pending take |
  | --- | --- |
  | `OcptOnSetTakeTimerStartedEvent` | ensures, reloads, then starts the timer |
  | `OcptOnSetTakeAddedEvent` | ensures it (never `createTake`) |
  | `OcptOnSetTakeVerdictSelectedEvent`, `…CircledToggledEvent` | ensure + write |
  | `OcptOnSetTakeTimerStoppedEvent`, `…DeletedEvent`, `…ReviewedEvent` | cannot target it: it has no timer, no row and no neighbour |
  | `OcptOnSetTagsOpenedEvent` | opens the sheet, writes nothing |
  | `OcptOnSetTagsChoiceSelectedEvent`, `…TypedEvent`, `…AnsweredEvent` | ensure + the tag |
  | `OcptOnSetMediaSheetOpenedEvent` | opens the sheet (with the trade it is scoped to), writes nothing |
  | `OcptOnSetMediaSheetScopeWidenedEvent` | widens a scoped sheet to every device, writes nothing |
  | `OcptOnSetMediaNumberSteppedEvent`, `…NumberTypedEvent`, `…VerificationToggledEvent`, `…VerdictSelectedEvent`, `…LensSetEvent`, `…CameraBodySetEvent`, `…CameraBodyCreatedEvent`, `…CameraAddedEvent`, `…CameraCreatedEvent`, `…RemovedFromTakeEvent`, `…NewReelStartedEvent`, `…RecorderAddedEvent`, `…RecorderCreatedEvent`, `…NumberingSetEvent`, `…TakeSoundSetEvent` | ensure + write (`OcptOnSetMediaBloc._write`) |
  | `OcptOnSetMediaDeviceRenamedEvent`, `…InputSavedEvent`, `…InputRemovedEvent` (no take of their own) | ensure + write when the sheet open is the pending take's |
  | `OcptOnSetMediaShiftAnsweredEvent`, `…VerificationUndoneEvent` | about lines that exist, so a take that exists |
  | `OcptOnSetCardsChangeRequestedEvent` (opens), `…CardChangedEvent` (writes) | opens writes nothing; the change of card ensures + writes |
  | `OcptOnSetSoundOnlyOpenedEvent`, `…TimerStartedEvent`, `…TimerStoppedEvent`, `…VerdictSelectedEvent`, `…CircledToggledEvent`, `…DeletedEvent`, `…LabelChangedEvent`, the attachment event | concern the sound-only takes improvised on set, which are never a shot's take: never the pending one |

  A continuity photo is attached to a shot or a sequence, never to a take, so it has no pending
  case. Opening a sheet and leaving it without a gesture writes nothing.
- A verdict button is a toggle: pressing the verdict a take already has sets it back to undecided.
- Deleting a take is the one confirmed gesture of the take screen: the mode opens
  `OcptConfirmDialog` from the `⋯` menu. Every other gesture on a take is undone by the next one.
- **A shot added during the shoot.** `New shot`, at the foot of the `Next up` sheet, opens
  `OcptOnSetPanel.newShot`, owned by `OcptOnSetNewShotBloc`. The sheet announces the code the shot
  will get (`2/5`, the sequence's number and the next rank of its image shots), names the sequence
  (a 56 px line that opens the day's sequences, the current shot's by default) and offers `Take
  over the current shot (2/3)`, ticked by default only while the chosen sequence is the current
  shot's and absent when there is no current shot. Two 64 px buttons close it: `For later` places
  the shot after the current one and leaves the current shot as it is, `Shoot now` does the same
  and then designates it through the shot view's own designation (`OcptOnSetShotDesignatedEvent`,
  dispatched by the panel from `shotToDesignateId`, since a view bloc never knows a sibling).
  `Shoot now` is left out for the roles that `ocptOnSetRoleDesignates` refuses: they add a shot, and
  only the script supervisor and the director say it is the one being shot; `For later`, alone, is
  then the filled button. There is no `Not today`. Whichever button added it, the new shot's sheet
  opens at once, since the creation sheet asks nothing of the shot itself and this is where it is
  filled in: the panel hands `createdShotId` to the shot sheet view, which, after `Shoot now`, waits
  for the shot to be the current one before it opens (`isOnceLive`), since a designation closes
  whatever is open.
  `OcptOnSetService.createShotOnSet` (`OcptOnSetShotOps`) does it in **one transaction**: the shot
  is appended at the end of its sequence through the shot list's own creation
  (`OcptShotListCreateOps.appendShot`), so nobody is renumbered, with `needsCheck` and the
  check reason `addedOnSet`; the take-over copies the characters, the shot size, the abbreviation,
  the lens, the recording format, the sound note and `isMos`, and never the coverage, the
  storyboard, the estimated duration or the status; and a `shot` block is placed through
  `OcptScheduleBlocksOps.placeShot` right after the current shot's last block of the day, in that
  block's slot, or at the end of the day's first slot when there is no current shot. A preview
  refuses it.
- **The duplicate alert** is an alert, never a merge: two devices that add `a new shot` at once
  make two shots. Who added a shot is the device id of the row stamp of its `checkReason` column
  (`OcptOnSetShotOps.addedOnSetOrigins`), and the name comes from `sync_devices`
  (`OcptSyncDeviceService.loadNames`, `another device` when there is none). A stamp carries a
  Lamport tick and no clock, so *when* is the moment this device first read the shot: the first
  read is a baseline that never alerts, and a shot of another device that then appears is an
  arrival, dated by the bloc's clock. Before: while the sheet is open, an arrival in the chosen
  sequence less than two minutes old puts an amber line under the code (`2/5 was just added by
  Léa, 20 s ago`), and the announced code already counts it. After: an arrival in the same
  sequence within two minutes after this device's own creation puts an amber banner at the top of
  the body with `Keep both` and `Delete mine`; the second is confirmed by `OcptConfirmDialog`,
  opened by the banner's host and not by the widget, then tombstones this device's shot through
  `OcptShotListService.deleteShot` (and designates the other when this one was current). Without
  sync nothing arrives, so the alert never shows. The rules are in
  `lib/models/rules/ocpt_on_set_new_shot.dart`.
- **The shot sheet.** Tapping the banner opens `OcptOnSetPanel.shotSheet`, owned by
  `OcptOnSetShotSheetBloc`, for the shot shown (a dot on the banner says the shot still needs a
  check, and the word `Without sound` follows its description). It edits every shot of the day,
  planned or added on set, through `OcptShotListService`: the shot size, the framing, the camera
  move, the characters (chips over the roles the project's shots hold), a `With sound` switch (on
  unless the shot is planned without sound, `isMos` staying the stored flag) and a note, plus the
  first storyboard image with its marks, in the frame of the shot, read only; a planned sound-only
  take shows its nature, title, characters
  and sound note instead. A text field is written once the typing pauses (600 ms) and its text
  waits in the bloc's `pendingFields`, which the flusher writes when the sheet closes or the mode
  is left; the switch, a character, the nature and the completion are gestures, written at once
  and pushed. A 64 px `Mark as complete` appears only on a shot flagged `addedOnSet` and clears
  the flag. The sheet closes when its shot is deleted.
- **Shown shot.** The banner and the body are about `OcptOnSetState.shownShot`: the shot looked at
  while there is one, else the current one. Looking at another shot never changes the current shot;
  `Make it the current shot` does, and `Live` (the band, or the bottom bar, with an icon) goes back
  **while a shot is being shot**: with none there is nothing to go back to, so the band and `Live`
  are absent, the bottom bar's gesture shoots the shot looked at (`Shoot 2/3`) and the body keeps
  `Make it the current shot`, filled and first.
- **`OcptOnSetExportBloc` (the export).** It builds the script supervisor's report and writes it,
  and holds only the outcome of the last export (`OcptOnSetIoNotice`), which the mode words and
  shows through `ocptShowNotice`. It flushes the mode through `flushAllPendingWrites` first, reads
  the data the mode bloc holds (`plan`, the takes, the tags, the media, the notes, the photos, the
  places), and a cancelled save dialog reports nothing. The mode bloc also mixes
  `MixinOcptProjectPackageBloc` in, so the panel's standing project card works here as in every
  other mode, and it reads the page setup (`ocptLoadPageSetup`) with the plan.
- **Read-only preview.** A gesture that writes is withheld, not disabled, under a read-only
  preview: the widgets take null callbacks.

## Reaching the other devices

A write is pushed by the sync session only once a burst has paused (two seconds after the last
write, five at the latest), which is right for typing and too slow for a set: when the script
supervisor designates the shot or judges a take, the other phones must follow within about a
second. So the view blocs that write (`OcptOnSetShotBloc`, `OcptOnSetTakesBloc`,
`OcptOnSetMediaBloc`, `OcptOnSetCardsBloc`, `OcptOnSetSoundOnlyBloc`, `OcptOnSetTagsBloc`,
`OcptOnSetShotSheetBloc`, `OcptOnSetNewShotBloc`, `OcptOnSetNotesBloc` and
`OcptOnSetPhotosBloc`) call `OcptOnSetGesturePush` (`on_set_gesture_push.dart`) once a discrete
gesture wrote successfully, which calls
`OcptSyncManager.pushLocalEditsNow` (`sync.md`) without waiting for it. The gestures are the
designation of a shot, its validation, the undoing of it, `To redo`, the creation of a take, a
verdict, a circle, the stop of a timer (the one moment a duration is written) and the deletion of a
take; starting the timer of a take that is not saved yet creates it (and pushes), starting the
timer of a saved take, skipping to a number and reviewing a take write nothing and push nothing.
A typed text (a note, a caption, a label, a field of the shot sheet) stays out of this path and
keeps the debounce.
A failed write pushes nothing, and neither does a project that is not paired or a read-only
preview, which has no session or refuses the write.

Each of these blocs takes an optional `OcptSyncManager` in its constructor, like every other
collaborator, and the helper resolves the registered one only when a push is made, answering
nothing when none is registered, which a test that registers no sync manager relies on.

**What it concludes.** Two devices designating two shots of the same day write the same row (the
day's id): the field merge keeps one designation on both, with no conflict raised. Two devices
creating take 4 of the same shot while apart write the same row, so the log shows one take 4 and
the marks each device gave it survive. A device that keeps writing while the relay is out of reach
shows offline with its pending count, and everything arrives once the relay is back
(`ocpt_on_set_convergence_test.dart`).

**Latency.** Measured by `tool/measure_on_set_latency.dart` (`flutter test
tool/measure_on_set_latency.dart`), from the write of the sender's service to the moment the other
device's session announces it applied the row, with two devices each running a real sync session
over the real HTTP and WebSocket transport against a real relay (`packages/ocpt_sync_relay`, in
memory) served on the loopback interface of the same machine, the defaults of the session:

| Gesture | Pushed at once | Left to the debounce |
| --- | --- | --- |
| Designating a shot | 65 to 149 ms, median 80 ms (12 runs) | 2075 to 2079 ms, median 2077 ms (4 runs) |
| Creating a take | 66 to 126 ms, median 87 ms (12 runs) | 2074 to 2081 ms, median 2081 ms (4 runs) |

The debounce adds its full two seconds to the round trip; the push at once removes it. What these
figures do not cover: a real Wi-Fi (its latency and losses come on top of the figures, once per
HTTP request and once for the ping), a relay on another machine or behind a TLS terminator, the
relay hosted on a phone, the application of the row by the other device's screen (the figures stop
at the database), and several devices at once. `test/managers/sync/services/ocpt_on_set_latency_test.dart`
does not assert these figures: it asserts only that a gesture pushed at once is applied in under
two seconds, a bound no run of the debounce can meet and no loopback run misses, so that it fails
when the push at once stops working and never because the machine was slow.

## The screen

- **The three layouts.** `OcptOnSetView` measures the width of the area the mode is drawn in (a
  `LayoutBuilder`, never the screen) and `OcptOnSetLayout.ofWidth` picks one: under 720 px the
  **phone**, from 720 to 1099 px the **portrait** layout, from 1100 px the **landscape** one. The
  mode's state, its blocs and every gesture are the same in all three; only where things are
  drawn changes, and the roles' `OcptOnSetMetrics` heights never depend on the width.
  - *Phone* (`OcptOnSetBarredDay`, not portrait): the column of at most 480 px, a sheet opening as a
    bottom sheet over the shot area (the short text sheet stacked over it), the bottom bar under it.
  - *Portrait* (`OcptOnSetBarredDay`, portrait): the shot area takes the full width over the same
    five-target bottom bar. A sheet opened from the bar, or any other, is an `OcptOnSetDrawer` under
    the banner, which keeps the whole width, over the right 60 % of the area at most and never
    leaving the shot body less than 328 px, so the shot stays whole and usable on its left (the text
    beside the take); no scrim covers it. The three viewers (photo, floor plan, storyboard) cover
    the whole area.
  - *Landscape* (`OcptOnSetWideDay`, no bottom bar): a 280 px left column holding what is next up
    (`OcptOnSetNextUpPanel`, always shown, no close button); the centre, which is the shot area
    with the role's central gesture (`ocptOnSetCentralGestureOf`, the one the bar holds
    elsewhere) as a large button to the right of the banner, and, for the script supervisor and
    the director, the log of the shot's takes under the body; and a 380 px right column
    (`OcptOnSetSideColumn`) with three segments, `Text`, `Continuity` and `Takes`, so the four
    accesses of the bar are all on screen. Its left edge is dragged wider, up to half of the
    area; the width lives in the state of `OcptOnSetWideDay` and is not stored, and so does the
    segment, in `OcptOnSetSideColumn`, which the mode keys by role. Every sheet the columns do
    not hold opens as an `OcptOnSetWindow`, 480 px wide, centred over the mode over a scrim,
    drawn from `state.panel` inside the mode with no dialog route. The viewers cover the area.
  - *The seven roles share the landscape frame.* The centre of the cinematographer, the director
    and set and props is one column over its whole width, with a larger floor plan. When the shot
    has a floor plan and the centre is 720 px wide or more, it splits in two halves (the rest of
    the body on the left; the storyboard strip and the floor plan on the right): without a floor
    plan the right half would stay all but empty, and under that width, a tablet's, each half would
    be narrower than a phone. Production, hair, make-up and costume and set and
    props show what to prepare in the centre (the body drops its segments, as the continuity is
    in the right column) and open the right column on `Continuity`, narrowed to the topics the
    role reads (`ocptOnSetTopicsOf`); the other four open it on `Text`. A panel the columns hold
    (`text`, `continuity`, `takes`, `nextUp`) never opens over them.

- **Text, continuity and all shots.** The bottom bar reaches the `text`, `continuity` (with its
  `note` sheet) and `allShots` panels. The text sheet (`OcptOnSetTextSheet`, 360 high over the bar,
  draggable to full height) recomposes the whole episode of the shot shown with `ocptOnSetScriptOf`
  (`lib/models/rules/ocpt_on_set_script.dart`): one 48 high heading per sequence, the shot's passage
  marked by a 4 wide accent rule, a tint and a "Shot 2/3" label, and opens on that passage through
  fixed-pitch geometry (`OcptOnSetScriptGeometry`) so a lazy list can jump to it without laying out
  what precedes. A cue, a parenthetical, a speech and a lyric are set in by half of what the
  screenplay page sets them in from its action (11, 8, 5 and 5 columns), at every width. The lines
  of a block that does not fit on one are counted by laying out the very span it draws (cached),
  since a line breaks after a hyphen as well as at a space, and the text takes no style from around
  it, so that no letter spacing makes it wider than measured. Room is left under the text so that
  the passage reaches the top even near the end. A "back to the passage" chip shows only when it
  is out of view. "Note a text change" opens the notes sheet of the reviewed take (else the last)
  on the dialogue lines that concern the text, then asks "Who?"; on a first take shown ready it is
  a first gesture, which saves the take, and it is withheld when the shot shown has none. A shot
  with no coverage opens at the start of its sequence and says so; with no shot shown nothing is
  said of a passage. The reader is keyed by the shot shown: it opens again on the passage when the
  shot changes, and stays where it was scrolled to when only the text does. When the text size or
  the width changes, the line being read stays at the top, the offset being worked out again
  before the list is laid out. The text view has no bloc: it only reads, and writes through the
  tags bloc.
  The continuity sheet (`OcptOnSetNotesBloc`) lists the notes of
  the sequence of the shot shown by topic, narrowed by character chips; a note about a shot shows
  that shot's code in grey; the "Note" sheet defaults to the shot shown and can be about the whole
  sequence; a body is written as it is typed (debounced) when editing, and a removal is confirmed by
  `OcptConfirmDialog`. "All shots" (`OcptOnSetAllShotsBloc`) is opened by the magnifier of the
  banner, of the continuity sheet and of the takes sheet: a search, a "Shot only" chip on by default
  (a shot validated or with takes), a sequence menu, and the shots grouped by sequence; touching one
  consults it and reopens the sheet it came from, when that sheet holds no object of its own (the
  day, the next up, the takes, the legend, the text, the continuity); a sheet of a take, a note or a
  photo comes back to no sheet, since it would come back blank. The simple shot list of the
  sound-only attachment keeps its own sheet: it picks a shot to attach a sound to, and has no use
  for search or sequences yet.

- **Photos in the continuity view.** In each topic group the photos come first, as a grid of three
  (a square thumbnail, one line under it: the character if any, then the shot code or the sequence,
  then the typed caption), then the notes. The footer (80 high) holds **Photo** beside **Note**,
  both large. **Photo** opens, on a phone, a short sheet with `Take a photo` and `Choose from the
  gallery`, and, on a desktop, the file chooser at once. Once the picture is chosen the sheet **What
  does the photo show?** opens on a progress while the picture is reduced, then shows its
  thumbnail, the two segments of the note sheet (`This shot (2/3)` by default, `Whole sequence`),
  the topic buttons, the character chips, a caption field and **Save**. A tile opens the viewer: the
  whole image in an `InteractiveViewer` that zooms up to four times, a close button and a delete
  button, which the panel confirms through `OcptConfirmDialog`. A thumbnail or an image missing from
  the device is a grey tile saying so. The tile follows where the photo's files stand
  (`OcptAssetTransferState`, decided by `ocptAssetTransferStateOf` from the files on the device,
  the transfer records and the relay's answers):
  - *on the device*: the thumbnail, and the sharp image in the viewer;
  - *thumbnail only*: the thumbnail, and the viewer shows it enlarged and blurred under a progress
    ring while the image downloads, then the image; if the relay was asked often enough and does
    not hold the image, the ring gives way to a line saying so;
  - *thumbnail on its way*: a grey tile with a cloud and `On its way`, a tap does nothing;
  - *waiting to be sent*: the thumbnail with an upward arrow badge, the viewer works;
  - *not on the relay*: a grey crossed tile, `On <device>'s device` (the device that wrote the
    photo's path, named in the sync devices table, or `On another device`), a tap explains;
  - *project not shared*: the thumbnail and the viewer, as before.

  A relay too old to carry files is said once, in a banner at the top of the gallery (`This relay
  does not carry photos yet`), and the tiles show the files as they are. The empty line is
  `Nothing to match yet. Take a photo of what must be identical in the next shot.` Under a
  read-only preview the two footer buttons and the delete button are withheld; a photo can still
  be looked at. The viewer fills the mode's body, the bottom bar and the shell staying visible, as
  every other sheet does.
- Three control heights only, which depend on the pointer and never on the width of the window.
  `OcptOnSetMetrics` (`lib/constants/ocpt_on_set_metrics.dart`, a `ThemeExtension`) holds two
  instances: `touch` (48 for a chip or an icon button, 56 for a list row, a secondary button or a
  sheet header, 64 for the buttons that decide, gap 8), and `pointer` (28, 36 and 48, gap 8: the
  density of the rest of the app, except for the buttons that decide, whose round ones must still
  hold their word). `OcptOnSetMode` picks `touch` when `PlatformManager.isMobile`
  (a phone or a tablet) and `pointer` otherwise, and hands it to `OcptOnSetView`, whose
  `ocptOnSetThemeOf(base, metrics)` applies it to the mode's subtree and puts it in the theme's
  extensions; every widget reads it back with `OcptOnSetMetrics.of(context)`, and none declares a
  size of its own. A list row holds one line of text, so it keeps its height whatever the metrics.
  The shot banner is at least one large height and grows when its two lines need more (the pointer
  metrics, a larger text size), never with the shot's status; the bottom bar is one medium button
  plus 24 of padding (80 with the touch metrics), and the body takes what is left.
  `test/ui/pages/workspace/modes/on_set/on_set_mode_heights_test.dart` freezes both sets, the touch
  one on a 390 by 844 phone.
- **Typography.** Codes and figures are set in Roboto Mono (bundled, `ocptRobotoMonoFontFamily`,
  never Courier Prime, which stays the screenplay's): the shot code of the banner, the title and
  the timer of a take, the shot codes and the take numbers of the lists, and the durations and
  clock times beside them. Everything else stays in Roboto, and the colours stay the app's.
  `OcptOnSetTypography` (`lib/constants/ocpt_on_set_typography.dart`, a `ThemeExtension` like the
  metrics) holds the styles once, in two instances, `touch` and `pointer`, which follow the
  pointer exactly as the heights do: `ocptOnSetThemeOf` installs the one matching the metrics, and
  a widget reads it with `OcptOnSetTypography.of(context)` and declares no size of its own. The
  labels of the buttons reach them through the component themes (an ordinary button) and the style
  helpers (`ocptOnSetLargeButtonStyle`, `ocptOnSetSmallButtonStyle`, `ocptOnSetRoundButtonStyle`).
  A `ButtonStyle.textStyle` replaces the label's whole style, so each is a complete style (family,
  size and weight), and `ocptOnSetBoldLabel` stays a weight alone, merged on the `Text`. The sizes
  are the ones before the text size of the device. No label sits in a `FittedBox`: the heights of
  the mode follow the chosen text size (`OcptOnSetMetrics.scaledBy`, applied by `OcptOnSetView`),
  and a label that cannot fit wraps on two lines or its control grows. The bottom bar's access
  label has its own style, `accessLabel` (11, semi-bold).
- **The look of a control.** What can be tapped has a fill and a border (radius 12), and what has
  none cannot be tapped. `OcptOnSetControl` (`widgets/ocpt_on_set_control.dart`, looks `resting`,
  `on`, `tinted`, `accent`) is the one place that draws it, from the colours of
  `lib/constants/ocpt_on_set_surfaces.dart` (an extension on the theme's `ColorScheme`, never a hex
  value); the neighbour chips, the toolbar day chip, the bar's accesses, the banner's magnifier and
  the header squares all use it or its square button style. The list rows (`OcptOnSetRowFrame`), the
  take rows and the role bodies follow it. The accent fill is for the one decisive gesture of a
  surface (the central gesture, the timer start, the continuity's `Note`); `Validate shot` is an
  accent outline.
- **Bottom bar.** Text, Continuity, the gesture, Takes, Next up, under a hairline. The four
  accesses share one width, icon and label size: the width the longest label needs at the current
  text size (at least 56), and if that does not fit at 360 px the label scale is capped, equally
  for the four. An open access is tinted with the accent. Above 480 px the five are centred as a
  group (accesses 96 wide, icon 24, a wider gesture).
- **Banner.** 64 high with the touch metrics, tinted with an accent hairline below; a viewed shot
  has no fill and two hairlines, and a `Viewed` tag. At the right a bordered status pill, then the
  magnifier opening `All shots`. The pill is a button only where it offers something, and only to
  the script supervisor and the director, who alone decide where a shot stands: a validated shot
  offers undo and redo, a shot to redo offers validation; elsewhere, and for the five other roles,
  it is a plain tag. Its word is in the text colour, which the tinted fill and border keep readable
  in both themes.
- **Sheets.** On a phone a panel is a real bottom sheet over the shot area (`OcptOnSetSheetFrame`):
  a scrim, a lighter surface, 16 radius on top, a grab handle, a short slide-up (none under reduced
  motion). The banner stays visible under the scrim and the bar stays usable. The sheet closes by
  its cross, the scrim, a drag down, the system back, the Escape key and a tap on its access (a
  toggle event for that panel, which closes it while it is open): all but the last call what the
  cross does, which the header registers in `OcptSheetScope`, so nothing typed is lost
  whichever way. The back and Escape are `OcptOnSetSheetExits`, shared by the phone frame, the
  drawer and, through `OcptOnSetClosableSheet`, the window and the viewers. Escape is left to a
  menu or a dialog open over the sheet, but not to a text field, which would swallow it. The frame
  forgets what was registered whenever the panel changes, so a callback of a sheet that is gone
  never runs. A sheet with no way out but its answers (the question about shifting the later
  numbers) locks the scope: no handle is drawn and the scrim, a drag, the back and Escape do
  nothing. A
  sheet that resizes (the text) registers a drag, so its handle and its heading resize it alike. The
  notes sheet uses the shared header with a back button. The text sheet keeps its short height and
  can be dragged to full height. The portrait drawer and the wide window share the surface, the
  hairline and the shadow; the drawer has no scrim and no shadow, only the hairline.
- The toolbar chip lives in the shell's own 44 px toolbar and keeps its height; the shell's status
  bar (the validated shots of the day, `3/8`) is a few pixels shorter than 24 on the test theme
  (23), which the body absorbs.
- The bottom bar's central gesture appears only when it means something: `Start` with a stopwatch
  while the first take of the shot is not saved, `{done}/{total}` with a skip icon once the current
  shot is validated and a next shot exists, `Live` with a sensor icon while another shot is looked
  at, `Shoot 2/1` while no shot is being shot (the first shot of the day in the schedule's order
  that is not validated, not marked to redo and has no take made on this day, so a shot carried
  over from an earlier day is offered although it has takes; failing that the first one marked to
  redo; failing that nothing; the roles that designate a shot, the script supervisor and the
  director; absent when nothing is left, and under a read-only preview). When the room is under
  120 px the icon sits above the word, like the four accesses beside it and within the same
  height, and the word stays whole at every text size (the face shrinks to fit rather than cut it).
- `Next up` lists the day's blocks in the schedule's order and hours: a shot is a row to tap, a
  planned sound-only take shows a microphone instead of its size, anything else (a meal, a move)
  is a grey line that only gives its hour.
- A shot **looked at** with no take shows `No take for this shot` and a full-width `Validate shot`;
  so does a validated shot with no take. The current shot with no take shows its first take ready
  instead (above); the hint `No circled take` needs at least one saved take. With no shot being
  shot the area says `No current shot` (with room under it) with a filled
  `Shoot 2/1` (the roles that designate, while a shot is left) and `Choose another shot`, which
  opens `Next up` (absent from the wide layout, which shows that list in its left column).
- **The take body.** A title row (previous and next chips, with chevron icons, to review the past
  takes, the title, the `⋯` menu with `Skip to number…`, the legend and the deletion, and the round
  start/stop button of the timer), the elapsed time, a verdict row (the three verdicts and a round
  `Circled`, which a long press explains), then `Validate shot`. A shot that has takes, none of them
  circled and is not validated shows a hint saying so. A past take shows no timer button. Under a
  read-only preview the marks are shown and every button is withheld.
- **The devices.** Under the verdict row a single 64-pixel button, the devices line, holds a
  40-pixel square per camera (its letter, coloured by its opinion), one sentence (`N numbers to
  check` or `Numbers verified`) and a chevron icon. It opens the sheet `Devices · take N`: a card
  per camera (when the sheet is opened from the director of photography's or the sound's equipment
  line it is scoped, `OcptOnSetMediaState.sheetScope`, to the cameras or to the sound control and
  the recorders, adds a device of that kind straight away, and ends on a row `Sound · N recorders`
  or `Picture · N cameras` that widens it to every device with
  `OcptOnSetMediaSheetScopeWidenedEvent`; the script supervisor's and the director's sheet has no
  scope; header with the square, `Camera A`, the grey `Reel A003` and `⋯`; a number row with
  `−`, the number in Roboto Mono, `+` and the lock; a row `Good` / `Partly` / `No good`, where a
  second tap clears the opinion), then `Add a device`. The number is framed dashed while it is to
  be checked, solid with a closed lock once verified (`OcptFileNumberMark`, the fourth mark of the
  legend; the lens, once typed, is written in the card's subtitle after the reel). `⋯` offers
  `New reel` (`New folder` for a recorder), `Numbering`, `Mounted lens`, `Body` (cameras only,
  right after the lens; the card's grey line names the body after the lens),
  (cameras only; its dialog proposes the lenses already typed on the project, from
  `ocptKnownLenses` through `OcptOnSetState.knownLenses`, as chips, and starts from the lens the
  shot list plans when none is mounted yet), `Microphones…` (recorders only), `Rename` and
  `Remove from this take` (confirmed through `OcptConfirmDialog`, which `OcptOnSetDevicesPanel`
  opens; with the card tracking on `Change card`
  stands in for `New reel`, and the grey line reads `Card 2 · Reel A003`). `Add a camera` lists the
  cameras the take lacks as 56-pixel single-choice rows, then `New camera` with a name field
  proposed with the next free letter; `Add a device` first asks `Camera` or `Recorder`. The sheet
  opens with the 64-pixel two-position control `With sound | Without sound`, with a grey `planned in
  the shot list` line when the shot was planned without sound. The recorder card reads `Son`, the
  grey `Folder 261209 · 3 microphones`, a number row and an opinion row. `Microphones…` opens a list
  sheet (`No microphone declared. Not needed if the recorder has only one.` when empty) and a short
  sheet with the name, the four kinds and, for a lavalier, the roles of the project as chips,
  suggesting `HF <role>`; `Remove` is confirmed through `OcptConfirmDialog`. The devices line shows
  `Without sound` in place of the `Son` square on a take without sound. Under a read-only preview
  the cards only show.
- **The camera body** is an element of the Resources, named by the take's line. The control of the
  equipment line (`Body…`, dashed, while the line names none, or names an element gone from the
  catalogue) and the menu entry `Body` open `ocptOnSetAskCameraBody`: the `camera` elements not yet
  returned, and the one mounted, those already on a take of the project first, then by name
  (`ocptCameraBodyChoicesOf`, `lib/models/rules/ocpt_camera_body_choice.dart`), each with its code
  and its return; then `No body`, and a `New body` field. A name typed that a camera element
  already carries, case and surrounding spaces aside, mounts that element, one not returned first
  (`ocptCameraBodyCalled`); otherwise an owned `camera` element is created and mounted in one
  transaction (`OcptOnSetMediaService.mountNewCameraBody`), and the mode reads its plan again, the
  elements being read with it. Both write through `OcptOnSetMediaBloc`, on a pending take too, and
  change nothing about the file numbers. On the control the name is cut when too long, and is
  followed by `return 18:00` or `return today` (amber), `return overdue` (red), or `returned`
  (amber) for an element marked returned that the camera still carries, following the clock
  (`OcptMinuteClock`). `To return` in the production body lists `ocptElementsToReturn`, every
  category together, one row per element with its hour, and its day when that was before today,
  red once overdue; the ending goes under a name the row has no room to hold beside it.
- **The bottom bar** holds `Takes` (the log), the central gesture and `Next up`. The gesture is
  `Start` while the first take is not saved, then `+ Take n`, unless another shot is looked at
  (`Live`, or `Shoot 2/3` with no shot being shot) or the shot is validated and a next one exists
  (`{done}/{total}`); that precedence is the order of the sentence. `Start` on a take already timed
  still creates and times the next one.
- **The log** (`Takes`) has three 48-pixel segments. `This shot` lists the takes of the shot shown,
  most recent first: the circled number, the verdict, the duration. `The sequence` lists the other
  shots of its sequence that have takes, one 56-pixel line each (the code, the value, the status
  and `3 takes · take 3 circled`); a tap makes the shot the one looked at. `Sound only` starts with
  `New sound only` then lists the day's improvised takes (`Sound only 2 · Ambience`, the duration,
  the label and what it is attached to). Its header's `?` opens the legend.
- **A sound only improvised.** `New sound only` opens a short sheet of four 64-pixel buttons
  (`Lines`, `Ambience`, `Set silence`, `Noise`); a tap creates the take, starts its timer and
  shows its sheet. The sheet holds the timer, the verdict row (lines only), the devices line
  (recorders only, with no `With sound` control), a one-line label field (written once the typing
  pauses, like every typed edit of a view bloc) and `Attached to`: one chip with a cross per
  attachment, or `Attached to nothing`, and `Attach…`, which offers sequences (a checklist, the
  day's first), a shot (the episode's shots by sequence, then its takes as chips when it has
  some), a location or a set. The `⋯` of its header deletes it, confirmed through
  `OcptConfirmDialog` which `OcptOnSetSoundOnlyPanel` opens. While one runs and the live shot is
  something else, a 56-pixel line `Sound only 3 in progress` at the head of the body reopens it.
  Its view bloc is `OcptOnSetSoundOnlyBloc`. It is called `Sound only 1` in its own sheet and
  `J2 · Sound only 1` everywhere else.
- **A planned sound-only shot** is the live shot like any other: the banner shows a microphone,
  the body reads `Sound only 1 · take 1` with `Ambience · no picture`, the central gesture is
  `+ Sound only` and the validation button is `Validate sound only`.
- **Roles.** The day sheet's "Role" group lists seven roles (`OcptOnSetRole`: script supervisor,
  director of photography, director / 1st AD, sound, production, costume / hair / make-up, set and
  props), stored per device by `OcptPropertiesManager`
  (`onSetRole`) like the text size, and the toolbar chip shows the chosen one. A role is a view,
  not a permission: changing it loses nothing and the four bottom-bar accesses stay for all. Each
  role has its own body in the shot area, fed by the same state and writing through the same blocs:
  - the director of photography (`OcptOnSetCinematographerBody`) shows one 64 high row per camera
    of the take (opinion through the media bloc), a note button opening the notes sheet on the
    image family with that camera already known, the take's image tags, the shot's pictures
    (below) and "Next shot" (shot sheet). The central gesture is the photo flow.
    Under each camera's row the **equipment line** (`OcptOnSetDeviceStrip`) puts side by side, or
    the first two over the third when the room is narrow, the camera body, the mounted lens (a
    dashed `Lens…` while none is typed, `50 mm planned` while only the shot list plans one, a grey
    `planned 50 mm` beside a lens that differs from the planned one, compared by `ocptLensDiffers`)
    and the support: card, reel and file number in its mark, with its lock. The lens opens the lens
    dialog and the support the devices sheet, scoped to the cameras. A take set without sound says
    `without sound` in its title. A take with no camera shows a dashed `No camera on this take ·
    Add` row, which opens the devices sheet scoped to the cameras, where `Add a camera` stands.
  - the director (`OcptOnSetDirectorBody`) shows the read-only verdict and device squares, the
    circled toggle, the take's notes with their crosses or "No note", "Validate shot" and "New
    shot", then the shot's pictures (below). The central gesture is the script supervisor's. The
    marks keep their size and go to further lines when the width is short of them, the circled
    toggle staying at the top right.
  - the sound mixer (`OcptOnSetSoundBody`) shows the with/without sound control, one row per
    recorder, a note button on the sound family, the take's sound tags, the cards row, the shot's
    sound note and "Sound only of the day" (the takes sheet opened on its sound-only segment).
    Each recorder row carries the same equipment line, its prefix being the folder of the day, its
    support closing with the number of microphones, and no body nor lens. The central gesture is the
    sound-only one.
  - the three roles that prepare what follows read the breakdown and the schedule instead of the
    take, and all three keep the photo flow as their central gesture (withheld, like every write,
    under a read-only preview and while no shot is being shot). They need no current shot: with
    none they start from the first sequence of the day. Production (`OcptOnSetProductionBody`) is
    a column of 56 high rows: the next meal, the next move with the location it leads to, the
    expected wrap, "n shots shot out of m" and, when some shot is flagged to be completed, "n
    shots to complete", both opening the `nextUp` sheet (which marks a shot to complete with the
    orange dot of the banner), then `To return` when something rented or borrowed goes back
    today or is overdue, then what the following sequences ask of production, catering and
    vehicles. A row whose data does not exist is absent. The costume / hair / make-up body
    (`OcptOnSetHairMakeUpBody`) and the set and props body (`OcptOnSetSetPropsBody`) have two 48
    high segments, "To prepare" and "Continuity". The first lists, for the sequence being shot
    (first, its title marked "Now") and for the two following sequences, the elements of their
    categories (props, set dressing, vehicles, animals and special equipment; or costumes and
    make-up grouped by present character, with that character's latest continuity photo beside,
    opening the photo viewer), one grey line saying so when a sequence has none; the second is the
    continuity view embedded (`OcptOnSetContinuityPanel` with `isEmbedded` and `topics`: no
    header, no footer), narrowed to costume and hair and make-up, or to props and set dressing.
    The chosen segment is `OcptOnSetState.prepSegment`, never stored and never written. The set
    and props body opens "To prepare" on the pictures of the shot shown (below).
  Before the first take the verdict rows give way to "No take for this shot"; what depends on no
  take stays.
  The equipment lines need a take, as the devices sheet is a take's, so they are withheld without
  one. Each body follows the latest take of the shot, or the past one reviewed.
  **The pictures of a shot** are one body, `OcptOnSetPicturesBody`, for the three roles that frame
  or dress it: a 96 high strip of its storyboard panels that have an image, in order, each a button
  opening full screen, read only, in the `storyboard` panel, titled with the shot's code and the
  panel's rank and total among all the shot's panels (`Storyboard · 12/2 · 2/3`, as in the shot
  list's viewer; once no image is left it says there is no panel yet), and a 200 high read-only
  floor plan opening full screen (the `floorPlan` panel). Each role gives it the blocks that stand
  before and after: the director of photography keeps them between the cameras and "Next shot", the
  director under the decisions and "New shot", where they do not push a gesture down, and set and
  props at the top of "To prepare", where they are what is looked at first. A shot with no panel or
  no floor plan leaves no room for it. The panels carry their arrows and labels, on the strip, full
  screen and on the shot sheet (`OcptStoryboardPicture`), and full screen is `OcptStoryboardPager`,
  both described in `shot-list.md`; a file that is not on this device shows the missing image icon
  on the strip and the sheet, under the marks, and says so full screen. The floor plan is the shared
  painter of `lib/ui/widgets/`, read only, for the set linked to the sequence that holds a symbol of
  the shot itself (its cameras, characters or lights), else the first one that holds any drawing
  (`ocptOnSetFloorPlanSheetOf`).
- **The two readings behind these bodies are pure rules.** `ocpt_on_set_progress.dart` says a shot
  was *shot this day* when it is validated and the latest of its takes carries that day (or, with
  no take, the schedule placed it there), *retaken this day* when it has takes that day and on an
  earlier one (days ranked by their position in the schedule), *to redo* when its status is
  `retake` and *to complete* when it is flagged `needsCheck`; `OcptOnSetState.progress` applies it
  to the day's shots. `ocpt_on_set_prep.dart` gives the *current sequence*
  (`OcptOnSetPrep.current`: the whole sequence of the current shot, since the breakdown links an
  element to a sequence, even when the day does not schedule that shot, or null with no current
  shot) and the *following sequences* (the sequences of the shot lines after the current shot,
  each once, never the current shot's own, at most two; the first sequence of the day when no
  shot is current or the day does not hold it), their elements from
  `scene_elements` (the sequence's own quantity over the element's), the present characters'
  costumes and make-up through `role_elements` and the shots' characters (those linked to no
  present character going apart), and the first meal, move and wrap after the current shot with
  the hour the day timeline gave them. A move leads to the location of the next slot, failing that
  of its own slot. `OcptOnSetState.prep` applies it; the elements are read with the `plan` scope.
- **The marks** are three widgets of `lib/ui/widgets/`, never mistaken for each other: the verdict
  is a coloured rectangle carrying its word (`OcptVerdictMark`), a device's opinion is a square
  carrying an icon and never a word (`OcptDeviceOpinionMark`), and a circled take is its number in a
  gold ring (`OcptCircledNumber`). The colours are in `lib/constants/ocpt_take_marks_palette.dart`
  and the theme; no mark relies on colour alone.
- **Three verdicts.** `OcptTakeVerdict` is `undecided`, `good`, `partial` (« Partly » /
  « En partie »: good things and weaker ones) and `noGood`, stored by name in the same text columns
  (no schema change). Every widget offers them in the order of the one constant
  `ocptTakeVerdictChoices` (good, partly, no good); pressing a lit one again clears it. The
  partly good fill is a deep orange (`ocptVerdictPartialFillColor`, 5:1 with white text) with its
  light tint for an unlit label on a dark surface, apart from the circled gold, the alert amber
  and the no good red. The verdict buttons carry a narrow side padding
  (`ocptOnSetVerdictButtonSidePadding`) so that the three of them and `Circled` share one line on
  a 360 px phone at the normal text size. The report prints `PG` / `EP` for it, and its useful
  time falls back from the circled take to the last good one, then to the last partly good one.
- No check mark icon is used any more: a followed day and a validated shot say it in words.

### Rows, lists and the portrait layout

- **One framed row.** Every list of the mode draws its rows with `OcptOnSetRowFrame` (a filled,
  bordered control of radius 12, 8 px between rows, 12 px of side margin), or with
  `OcptOnSetListRow`, its drop-in for a `ListTile`. A row that cannot be tapped (a meal, a move)
  is the `bare` variant: grey text, no frame. A selected or current row takes the accent tint, and
  a switch or a check box sits inside its framed row. A sheet's footer is an
  `OcptOnSetSheetFooter`, separated from the list by a hairline.
- **The take row.** `OcptOnSetTakeRow` is shared by the takes sheet and the wide layout's log. Its
  first line holds the number (a gold ring when circled), the verdict (or an outlined "In
  progress" while being timed, an outlined "No verdict" when undecided), a 26 px square per
  device coloured by its own opinion (a camera by its letter, the recorder by its short word) and
  the duration; its second line, grey and ellipsised, holds the tags or, without tags, what
  identifies the take (lens, reel, file numbers). The take looked at is tinted.
- **Next up.** A framed "New shot" row, then one framed row per shot (hour, code, size and
  description, the status tag or the "to complete" dot); the current shot is tinted and the other
  blocks are bare lines. Two folded rows, "Shot (n)" and "To redo (n)", unfold the validated shots
  and the shots to redo and are absent at zero; a validated shot leaves the main list, a shot to
  redo stays in it too. The schedule's order and hours are kept.
- **The status.** A status nobody can change (shooting, to shoot) is a small rounded tag, about
  26 high, tinted, with no border. Only Validated and To redo are bordered controls with an arrow,
  since they open the menu of choices.
- **The head** is one strip: the fill and the hairline run across the banner and the central
  gesture. A control 36 px high or less has a radius of 8.
- **Portrait with a panel.** On a tablet held upright the banner keeps the whole width and the
  panel is a drawer under it, at most 60 % of the width and never leaving the shot less than
  328 px, so the shot beside it stays usable at every text size. No scrim covers the shot; the
  drawer closes by its cross, by its access, by the system back or by Escape.
- **Text and symbols.** No string carries an arrow glyph: the chevrons are icons. The texts that
  are already large (take title, timer, shot code, gesture label) are capped at 1.1 times the
  text scale so that "Take 3" stays on one line at 360 px. Sheet titles are bold, 17 px.

- **A draft is never thrown away by a gesture.** A new continuity note with something typed, or a
  photo just taken and not saved, is a draft: every way of leaving the sheet (the cross, the
  scrim, a drag, the system back, Escape, another access of the bar, the toolbar chip) asks through
  `OcptConfirmDialog`, opened by the mode (`ocptOnSetLeaveAfterAsking`), with `Discard` as the
  destructive answer. On a refusal the sheet is still there, whole. An empty draft closes with no
  question.
- **Semantics.** `OcptOnSetControl`, the round button and the scrim are buttons for a screen
  reader (enabled, selected where the look says so), a row holding a check box or a switch is one
  merged node, and a device square reads `Device A, good`. The shot area is excluded from the
  semantics and the focus while a sheet covers it, so the keyboard never reaches a control under
  a sheet. A square carries its opinion by a second cue besides the colour: a bar across a no good
  square, two halves (the orange and a much deeper one) for partly good, a fill for good, an
  outline for none.
- **The banner's code** keeps its natural width; its tags wrap under it when they do not fit.
  The take title row moves the neighbour chips under the title when the title would not fit
  between the controls, and the verdict row moves the `Circled` button under the verdicts when the
  words of the verdicts would not fit beside it: a word is never cut.

## The help

The on-set mode has help pages (the common mechanism is in `foundations.md`, "The help of a
mode"). `ocptOnSetHelpPagesOf` (`widgets/ocpt_on_set_help_pages.dart`) builds four:
the shot being shot and `Next up`; noting a take (the timer, the three verdicts, circled, the
notes; the first gesture saves the take, and pressing a lit verdict clears it); the bottom bar; the
day, the role and the text size. The pages follow the role, through `OcptOnSetHelpKind`
(`lib/types/`, an exhaustive switch on the role): the script supervisor (timer, verdict buttons,
circled), the director (verdict marks and circled, no verdict button, no start button), the devices
(the cinematographer and sound: the opinion buttons of their own device and the equipment line under
them, `OcptOnSetDeviceStrip`) and the trades (production,
hair-make-up-costume, set-and-props: no verdict, the one gesture of their big button). The first
page says that a tap in `Next up` only shows a shot and names `Make it the current shot` only for
the roles that `ocptOnSetRoleDesignates` allows; the third page names the big button of the role
(`ocptOnSetCentralGestureOf`). The first page ends, for the director and set and props, by saying
where the shot's storyboard panels and floor plan are, when it has some. Production's second page
adds a sentence on the rented or borrowed gear listed under `To return`.
`on_set_mode_help_roles_test.dart` ties each claim to what the mounted mode offers, role by role.
The drawings are the mode's real widgets (`OcptOnSetShotBanner`, `OcptOnSetVerdictRow`,
`OcptOnSetBottomBar`, `OcptOnSetHead` (the banner and the big gesture), `OcptOnSetBarAccess`,
`OcptOnSetDayChip` and `OcptOnSetTextSizeChoice`, which the mode and the help both build (the last
stacks its buttons in a column when a word does not fit, so none is cut), a `SegmentedButton` of the
side column) inside an `OcptOnSetHelpScope`, which installs the metrics, typography and text scaler
the mode itself uses; the title and the words take the text size chosen for the mode too, unless the
system asks for a larger one. The wide layout has no bottom bar, so there the third page is "the
three columns", drawn as such, and the first page's words say where `Next up` is. The pages are
built in the dialog's context, so a rotation changes them.

`_OnSetShell` sends `ocptOnSetCanOpenHelp`: the help does not open by itself under a read-only
preview, while a sheet is open, or on a project with no shooting day (the screen then shows none of
what the pages describe). In none of those cases is the mode marked seen, and the entry `Help for
this mode` in the `⋮` menu stays. Escape closes only the dialog: it is a route above the mode, and
`OcptOnSetSheetExits` acts only on the current route.

In the tests, `OnSetScenarioHarness` turns the automatic help off in its set-up, so the existing
scenarios need not dismiss it; `on_set_mode_help_test.dart` turns it on.

## The script supervisor's report

The mode's `Export` panel (every role sees it, and the phone folds it into the `⋮`) offers one
document, the script supervisor's report: a landscape PDF, one part per shooting day, with every
take of every shot in the order it was shot. The card is greyed with its reason while the project
holds no take at all, and stays offered under a read-only preview, an export only reading.

- **The options dialog** asks for the days (`Day D2`, the day the mode follows and the default; `All
  days`, every day that has a take; `Choose days`, a list, the export disabled while none is ticked;
  while a single day holds a take the dialog names it and offers no choice), the order of the shots
  (`Shooting order`, ticked, and `Script order`, unticked, the export disabled while neither is),
  the page format and the title page. The title page follows the days until the user touches it: off
  for one day, on for several.
- **The model** is pure (`lib/models/rules/ocpt_script_report*.dart`, entered through
  `ocptBuildScriptReport`) and reads an `OcptScriptReportSource` made of what the mode holds. Set
  names come from `OcptOnSetPlaces`, the plan snapshot of this mode having empty catalogues. A shot
  of the plan that is missing from the shot lists is skipped.
- **Each shot** lists its takes with the circle, the verdict, the time, the length, the tags and
  one cell per recording device (the reel and file, and the opinion), then the notes. A device with
  no reel is left out of the summary. A take of a planned or improvised sound-only shot sits under
  its shot when it is printed, else after the last printed shot of its sequence, else in the
  closing list of sound-only takes; a take that is neither picture nor line (an atmosphere, a
  wild track) always goes to that closing list. A MOS take with no recorder column says `no sound`
  in its notes.
- **Both orders.** Shooting order prints the days one after the other with the shots as they were
  shot, a retaken shot appearing where it was retaken; script order prints, on its own page, the
  shots in the screenplay's order, with the takes of a shot gathered over every day it was shot.
  A continuity note appears at each occurrence in shooting order and once in script order; a
  sequence note after the last printed shot of the sequence.
- **The summary** of a day counts the picture takes, the sound-only ones, the false starts and the
  incomplete takes, the useful time against the planned time, and the reels still to offload (a
  reel on a card not yet offloaded). A count at zero is not printed.

## What is not here

The mode shows no log of every take of the day: the log lists the shot, its sequence and the
improvised sound-only takes.
