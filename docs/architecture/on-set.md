<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# Architecture — the on-set mode

Following the shoot from the set: which shot is being shot today, and whether it is done.

## What the mode is

- The mode lives in `lib/ui/pages/workspace/modes/on_set/` and sits between the schedule and the
  budget in the mode switcher (`OcptWorkspaceMode.onSet`). It is **phone first**: the centre is one
  column (`OcptOnSetView`), at most 480 px wide and centred on a wider window, with no dock. The
  toolbar carries a chip naming the day followed (`D2 ▾`), which opens the day sheet; the bottom
  bar opens `Next up`.
- It reads **the whole schedule and every episode's shot list**, like the schedule (ADR 0019): a
  shooting day belongs to no episode, so the shell draws no episode selector. The read is the one
  the schedule uses, `ocptReadShotLists` (`lib/ui/pages/workspace/blocs/ocpt_shot_lists_read.dart`),
  and the day's order and hours come from `OcptSchedulePlanSnapshot` built over empty catalogues,
  since this mode only reads blocks, hours and shots.
- It follows **one day at a time**. `ocptOnSetDefaultDay` (`lib/models/rules/ocpt_on_set_day.dart`)
  picks today's day, failing that the next one to come, failing that the last one shot. A project
  with no day gets a screen saying so and a button that switches to the schedule: no shot can be
  designated without a day.

## The data

- **`active_shots`** (`OcptActiveShotsTable`) holds the shot being shot on each day. It is
  synchronised, so every device of the crew sees the same current shot, and the row's **id is the
  shooting day's id**: two devices designating a shot on the same day write the same row, which the
  field-level merge settles (the last designation wins, no conflict is raised — the table is
  `ocptConflictModelessTables`, every column ignored by `ocpt_conflict_policy.dart`). A cleared
  designation is a row with a null `shotId`, never a delete (ADR 0010).
- `active_shots` is **out of the version payload and its digest**, on purpose: it is the living
  state of the
  shoot, and restoring a version would move the screen of the whole crew to the shot that was
  current when the version was saved. The reason is written beside the table.
- **`takes`** (`OcptTakesTable`) holds the takes of the shots: one row per attempt, with its
  number, the shooting day it was made on, the verdict of the script supervisor (`result`:
  undecided, good, no good), whether it is circled, whether it was shot without sound (copied
  from the shot when the take is created), how long it ran and when it was recorded. It is
  synchronised, **and in the version payload** (format 5) and its digest: unlike the designation,
  the takes are the record of the shoot, which a version must be able to bring back. Its id is
  deterministic (`ocptTakeId`: the shot's id and the number), so two devices that write take 3 of a
  shot at the same time write the same row. A shot or an episode deleted tombstones its takes
  (`OcptTakeCascadeOps`). A take stays a row of its shot whatever the day it was made on: the
  `shootingDayId` only says when.
- **The recording devices** are four synchronised tables, all in the version payload (format 5),
  its digest, `applyPayload` and `hydratePreview`, and in the conflict registries:
  `recording_devices` (a camera or a sound recorder, its short name, how it numbers its files:
  in sequence or after the slate), `recording_inputs` (a microphone of a recorder: its name, its
  kind `boom`, `lavalier`, `plant` or `other`, and for a lavalier the role that wears it, a
  nullable reference; a deleted role leaves the microphone without its wearer, and a merged role
  hands it over), `media_loads` (a reel of a device: its label, the day it was
  mounted, and the offload columns, kept for the card tracking that is not here) and `take_media`
  (what one device recorded of one take: its reel, the number of the file, the lens, whether the
  number was verified, and the opinion on the file). Their ids are deterministic
  (`OcptTakeMediaOps.deviceId`, `loadId`, `lineId`), so two devices that declare camera A, open
  reel A003 or write the line of a take write the same row. Deleting a shot, an episode or a take
  buries its lines; a device that has live lines cannot be deleted
  (`OcptOnSetMediaService.deleteDevice` answers false), and deleting a recorder buries its
  microphones. **The opinion of a device is its own**:
  it never changes the verdict of the script supervisor on the take.
- `OcptOnSetService` (`lib/managers/projects/services/`) reads and writes both, answering an
  `OcptDatabaseStatus` like every project service, and refuses a write on a read-only preview.
- **What validating a shot writes is the shot list's own `status` column**
  (`toShoot`, `shot`, `retake`). The shot list and the schedule show it without being told, and
  nothing else keeps the progress of the shoot. Undoing a validation writes `toShoot`; `To redo`
  writes `retake`.
- The size of the text is a preference of the device (`OcptPropertiesManager.onSetTextSize`),
  never shared.

## The blocs

- `OcptOnSetBloc` is the mode bloc (ADR 0034). It holds the data, the day followed
  (`selectedDayId`), the shot looked at (`consultedShotId`, this device's alone), the open sheet
  (`OcptOnSetPanel`) and the text size. Its reload scopes are `plan` (the schedule and the shot
  lists) and `onSet` (the designations); a change applied from a replica reloads both. A reload
  drops a day or a shot looked at that disappeared.
- `OcptOnSetShotBloc` is the only view bloc: it writes what a tap on the shot does — designating,
  validating, undoing, redoing — through `writeImmediately`, then asks the mode bloc to read the
  data again. A failed write sets `hasWriteError`, which the mode turns into a notice.
- `OcptOnSetTakesBloc` is the second view bloc: it writes the takes — adding one, setting its
  verdict, circling it, deleting it, starting and stopping its timer — through `writeImmediately`,
  then asks the mode bloc to read the data again. It holds three things that are this device's
  alone and never written: the take being reviewed (`reviewedTakeNumber`, null for the latest),
  the number the next take was asked to start at (`skipToNumber`) and the timers' start instants
  (`startedAtByTakeId`). A move of the selection forgets the first two; a reload forgets a reviewed
  take that is gone.
- `OcptOnSetMediaBloc` is the third view bloc, for the sheet of the devices (`OcptOnSetPanel.devices`,
  opened from the devices line of the take screen). It writes through `OcptOnSetMediaService`,
  asks the mode bloc to read the data again, and pushes each gesture at once
  (`OcptOnSetGesturePush`). It holds the take the sheet is about, the short sheet open over the
  cards (`OcptOnSetMediaSubSheet`: add a camera, rename, new reel, the shift question), the numbers
  corrected since the sheet opened and what the last verification did.
- **File numbers** (`lib/models/rules/ocpt_take_prefill.dart`, `ocpt_trailing_number.dart`,
  `ocpt_media_verification.dart`). A new take is born with one line per device that had a line on
  the previous take of the project, all shots together: the number follows the device, not the
  shot. A device numbering in sequence is proposed the number that follows (`C012` gives `C013`,
  the zeros kept), the reel and the lens are carried on. The very first take of a project starts
  the camera A on reel `A001` at `C001`. A line is born **unverified**; a verified number cannot
  be typed over. **Verifying a line verifies the earlier unverified lines of the same device and
  reel in one transaction**, and the transient line `Verified, along with N earlier takes · Undo`
  takes them all back; opening the lock of a verified line touches that line only. A number
  corrected during the sheet raises, once, when the sheet closes, the question `Shift the N
  following takes too?` if later takes exist on the same reel: `Shift` moves them by the same gap
  and puts them back to unverified, `This one only` leaves them. A `New reel` restarts the file
  number at the first clip of the reel and unverifies the line; the takes that follow carry the
  new reel.
- **Sound** (`lib/models/rules/ocpt_recorder_numbering.dart`). `takes.isMos` is copied from the
  shot, and the sheet's `With sound | Without sound` control changes it for that take alone: going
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
  times that one, and is withheld on a timed take of a shot only looked at.
- A verdict button is a toggle: pressing the verdict a take already has sets it back to undecided.
- Deleting a take is the one confirmed gesture of the mode: the mode opens `OcptConfirmDialog` from
  the `⋯` menu. Every other gesture is undone by the next one.
- **Shown shot.** The banner and the body are about `OcptOnSetState.shownShot`: the shot looked at
  while there is one, else the current one. Looking at another shot never changes the current
  shot; `Make it the current shot` does, and `Live ▸` (the band, or the bottom bar) goes back.
- **Read-only preview.** A gesture that writes is withheld, not disabled, under a read-only
  preview: the widgets take null callbacks.

## Reaching the other devices

A write is pushed by the sync session only once a burst has paused (two seconds after the last
write, five at the latest), which is right for typing and too slow for a set: when the script
supervisor designates the shot or judges a take, the other phones must follow within about a
second. So `OcptOnSetShotBloc` and `OcptOnSetTakesBloc` call `OcptOnSetGesturePush`
(`on_set_gesture_push.dart`) once a discrete gesture wrote successfully, which calls
`OcptSyncManager.pushLocalEditsNow` (`sync.md`) without waiting for it. The gestures are the
designation of a shot, its validation, the undoing of it, `To redo`, the creation of a take, a
verdict, a circle, the stop of a timer (the one moment a duration is written) and the deletion of a
take; starting a timer, skipping to a number and reviewing a take write nothing and push nothing.
The mode has no typed text yet; when one comes, it stays out of this path and keeps the debounce.
A failed write pushes nothing, and neither does a project that is not paired or a read-only
preview, which has no session or refuses the write.

The two view blocs take an optional `OcptSyncManager` in their constructor, like every other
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
  are the ones before the text size of the device, which scales the whole mode, so a single line
  that must hold in a fixed height sits in a `FittedBox` that only scales down.
- The toolbar chip lives in the shell's own 44 px toolbar and keeps its height; the shell's status
  bar (the validated shots of the day, `3/8`) is a few pixels shorter than 24 on the test theme
  (23), which the body absorbs.
- The bottom bar's central gesture appears only when it means something: `{done}/{total} ▸` once
  the current shot is validated and a next shot exists, `Live ▸` while another shot is looked at.
- `Next up` lists the day's blocks in the schedule's order and hours: a shot is a row to tap, a
  planned sound-only take shows a microphone instead of its size, anything else (a meal, a move)
  is a grey line that only gives its hour.
- A shot with no take shows `No take for this shot` and a full-width `Validate shot`. The text of
  the scene and continuity are not part of the mode.
- **The take body.** A title row (previous `‹` and next `›` to review the past takes, the title,
  the `⋯` menu with `Skip to number…`, the legend and the deletion, and the round start/stop button
  of the timer), the elapsed time, a verdict row (the two verdicts and a round `Circled`, which a
  long press explains), then `Validate shot`. A shot that has takes, none of them circled and is not
  validated shows a hint saying so. A past take shows no timer button. Under a read-only preview the
  marks are shown and every button is withheld.
- **The devices.** Under the verdict row a single 64-pixel button, the devices line, holds a
  40-pixel square per camera (its letter, coloured by its opinion), one sentence (`N numbers to
  check` or `Numbers verified`) and `›`. It opens the sheet `Devices · take N`: a card per camera
  (header with the square, `Camera A`, the grey `Reel A003` and `⋯`; a number row with `−`, the
  number in Roboto Mono, `+` and the lock; a row `Good` / `No good`, where a second tap clears
  the opinion), then `Add a device`. The number is framed dashed while it is to be checked, solid
  with a closed lock once verified (`OcptFileNumberMark`, the fourth mark of the legend). `⋯`
  offers `New reel` (`New folder` for a recorder), `Numbering`, `Mounted lens` (cameras only),
  `Microphones…` (recorders only), `Rename` and `Remove from this take` (confirmed through
  `OcptConfirmDialog`, which `OcptOnSetDevicesPanel` opens). `Add a camera` lists the cameras
  the take lacks as 56-pixel single-choice rows, then `New camera` with a name field proposed with
  the next free letter; `Add a device` first asks `Camera` or `Recorder`. The sheet opens with the
  64-pixel two-position control `With sound | Without sound`, with a grey `planned in the shot
  list` line when the shot was planned without sound. The recorder card reads `Son`, the grey
  `Folder 261209 · 3 microphones`, a number row and an opinion row. `Microphones…` opens a list
  sheet (`No microphone declared. Not needed if the recorder has only one.` when empty) and a short
  sheet with the name, the four kinds and, for a lavalier, the roles of the project as chips,
  suggesting `HF <role>`; `Remove` is confirmed through `OcptConfirmDialog`. The devices line
  shows `Without sound` in place of the `Son` square on a take without sound. Under a read-only
  preview the cards only show.
- **The bottom bar** holds `Takes` (the log), the central gesture and `Next up`. The gesture is
  `+ Take n` unless another shot is looked at (`Live ▸`) or the shot is validated and a next one
  exists (`{done}/{total} ▸`); that precedence is the order of the sentence.
- **The log** (`Takes`) lists the takes of the shot shown, most recent first: the circled number,
  the verdict, the duration. Its header's `?` opens the legend. It is `This shot` only.
- **The marks** are three widgets of `lib/ui/widgets/`, never mistaken for each other: the verdict is
  a coloured rectangle carrying its word (`OcptVerdictMark`), a device's opinion is a square
  carrying an icon and never a word (`OcptDeviceOpinionMark`), and a circled take is its number in
  a gold ring (`OcptCircledNumber`). The colours are in `lib/constants/ocpt_take_marks_palette.dart`
  and the theme; no mark relies on colour alone.
- No check mark icon is used any more: a followed day and a validated shot say it in words.

## What is not here

Sound-only takes, a take's tags or notes naming a microphone, the cards table and the offload are
absent, not greyed out; so are roles and card tracking in the day sheet,
a `New shot` gesture, folds, the log of the other shots and of the day, and the screenplay text and
continuity tabs.
