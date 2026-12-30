<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# Architecture — collaboration and sync

How a project becomes shareable between people and devices. The decisions are argued in
[ADR 0009](../adr/0009-offline-first-sync-through-a-domain-blind-relay.md) (offline-first through a
domain-blind relay) and [ADR 0010](../adr/0010-sync-ready-data-model-prerequisites.md) (what the
schema needed first); this file says what the code does because of them. The changeset engine, the
relay, live push, presence, the portable on-set server and in-app relay hosting have all shipped —
see [`../on-set-server.md`](../on-set-server.md) for the operator's own "day on set" runbook.

**The shape in one breath.** Every device keeps a full local replica and is completely usable
offline; changes queue and merge on reconnect. Merge is **client-side and per column**, so the
director editing a shot's framing and the assistant director setting its shooting day both survive.
The authority everyone syncs against is a **single-tenant, domain-blind relay** — one self-hostable
Dart server per person or per production that never parses a changeset and never learns a table
name, so the domain model evolves without ever redeploying it. The all-in-one desktop build needs no
server at all: sync is opt-in per project.

## The two packages

Two pure-Dart packages beside `packages/fountain_kit`, both free of any Flutter import (dependencies
never reference their dependents), each a CI matrix row gated by `dart analyze` + `dart test`:

- **`packages/ocpt_sync_protocol`** — the wire format alone, shared by the app and the relay and by
  nothing else: `OcptChangesetEnvelope`, `OcptStoredChangeset`, `OcptSequenceNumber`,
  `OcptLamportStamp`, `OcptSnapshotDescriptor`, `OcptBlobId` (the shape of a blob id: a lowercase
  hex SHA-256), `OcptSyncError`, and their JSON codecs. It carries no
  table name and no domain type.
- **`packages/ocpt_sync_relay`** — the server: `shelf` + `shelf_router`, a `sqlite3` file of opaque
  payloads, the routes, token checking. It depends on `ocpt_sync_protocol`; **the
  app never depends on it** — the client talks to it purely over HTTP and a WebSocket.

## The client — `OcptSyncManager`

`OcptSyncManager extends AbsWithLifeCycle`, registered with a builder factory (`dependsOn` the
projects, properties and secrets managers) and resolved through `globalGetIt()`. It follows the
one-service-per-responsibility split `OcptExportManager` set:

- **`OcptChangesetService`** — turns a replica's own un-pushed local edits into a changeset and
  appends it (`pushLocalEdits`), and applies every changeset a relay holds that this replica has not
  seen (`pullAndApply`); `syncOnce` is push-then-pull. Applying runs in a transaction with
  `PRAGMA defer_foreign_keys = ON`, since a changeset can violate a foreign key part way through.
  **A changeset never blocks the others** (ADR 0036): one that cannot apply is parked in the local
  `sync_parked_changesets` table (reasons: `missingDependency`, `newerPeer`, `olderPeer`,
  `unreadable`), the pull cursor moves on, and every parked changeset is tried again at the start of
  each pull and after its batch, only the ones waiting for another changeset (`missingDependency`,
  which a foreign key or a NOT NULL failure raises) — through whichever relay what it waits for
  arrives; the other reasons change only with a new build and are retried once per session start.
  Those of one device on one relay keep their order; the other devices are not held back.
  `parkedSummary` gives the count and the dominant reason, which `OcptSyncSession` puts in the
  in-sync and offline statuses (`OcptSyncParked`): the status bar's badge counts the waiting
  changes in its warning tone, and the panel it opens says why, by reason. The same service
  carries the upgrade step of a project shared before scenes were synchronised:
  `stampUnstampedScenes`, which the session runs at start, after a pull, when a scene row has no
  stamp.
- **`OcptMergeService`** — per-column resolution against `row_field_versions`, plus tombstone
  handling. The winner is the column's own `(counter, deviceId)` Lamport stamp, never a relay
  sequence number — so the same edits converge on the same value whichever relay carried them and in
  whichever order they arrived. A changeset applies **in two phases**: every generic row first
  (`scenes`, the rows naming them and the `screenplay_revisions` included), then, for each
  screenplay the changeset touched, the merge of its text from its revisions and one derivation
  (scene index, cast, coverage, breakdown), so the derivation matches the rows its author wrote
  instead of minting its own. A stamp naming a column local to the replica
  (`screenplays.fountainText`), and a group naming a table an older build still synchronised
  (`screenplay_snapshots`), are ignored, not refused. So is, with a warning, a whole row group
  carrying a primary key value that does not make its `rowId`, which would write one row under
  another's stamps (deciding a conflict never writes a key column either). It answers an
  `OcptAppliedChanges` — the tables written and the screenplays rewritten — which the session
  announces. A refusal comes back as a status — `unknownTable`, `unknownColumn`,
  `missingDependency` (a foreign key failing at commit) — and leaves the file untouched.
  A calendar day is brought to the stored form
  ([ADR 0048](../adr/0048-a-day-is-stored-as-the-day-it-names.md)) before it is compared or
  written, since an earlier build sends it with its zone; what this replica holds, and the values
  and decisions already in `sync_conflicts`, are read the same way, so one day written in two zones
  is never a conflict.
- **`OcptScreenplayMergeService`** — the text half of the engine, see [The text of a
  screenplay](#the-text-of-a-screenplay): `sealAll` records the working text of every screenplay in
  its history before each push, `mergeScreenplay` merges the leaves of the history into the text
  the replica holds, writes what that set aside to `sync_conflicts` and writes the text through
  `OcptScreenplayService.reconcileScreenplayText`, so scene reconciliation reruns after a merge
  exactly as after typing.
- **`OcptSnapshotService`** — turns the project into snapshot bytes and back by **reusing the
  portable package** (`OcptProjectPackageService`): the zip of the `.ocpt` and its assets *is* the
  opaque snapshot payload, so nothing new is serialised. `buildSnapshot` packages the project and
  stamps a descriptor (a fresh id, the relay sequence it reflects — the replica's own
  `lastAppliedSequence` of that relay, held short of the lowest changeset parked for it,
  `OcptChangesetService.appliedSequence`, never its Lamport clock, since the relay keeps the copy
  reaching the furthest and an older relay prunes its log up to that number —, the byte length, a
  sha256 digest);
  `applySnapshot` verifies the digest and unpacks the bytes into a fresh project.
- **`OcptPairingService`** — reads and writes a project's pairing: the relay base URL in the local
  `sync_pairings` table, the project token through `OcptSecretsManager` (secure storage), never in
  the `.ocpt`. The secure storage may not exist (a Linux session with no Secret Service). ACT
  answers a failed result for it, `OcptSecretsManager.isAvailable` remembers what the last operation
  found, and `checkAvailability` asks again, which the Share and Join screens do when they open: a
  read answers "nothing stored" (the project then reads as not paired), a deletion is a no-op, and a
  write raises `OcptSecretsUnavailableException`, which `joinFromRelay` turns into
  `OcptSyncFlowStatus.secureStorageUnavailable` before it downloads anything. The Share and Join
  screens read `OcptSyncManager.isSecureStorageAvailable` and show
  `OcptSecureStorageUnavailableCard` in place of their forms; every other screen works.

**Writes target the working copy, never a preview.** The database-touching services write through
`OcptOpenProjectModel.fileDatabase`, not its `database` slot: a changeset arriving while the user
reads an old version belongs to the working copy, not the read-only replica on screen. The
`isReadOnly` guards in the domain services are scoped to user edits and never swallow an incoming
merge — `OcptProjectDatabase.refusesUserWrite` asks "was this handed the preview database?", not "is
this project read-only?".

### The transport seam

`OcptRemoteStorage` is the seam the engine exchanges work through — append a changeset, read
changesets since a sequence, upload a snapshot, fetch the latest snapshot, a stream announcing new
work, and, for presence, a `sendPresence`/`presenceStream` pair carrying opaque frames a replica
broadcasts to and receives from its peers, and the three history calls (see
[below](#the-history-a-relay-keeps-of-erased-people)) — speaking only `ocpt_sync_protocol`'s wire
types and opaque bytes, never a table name. The request operations never throw for a failure of the
transport: each answers an `OcptRemoteStorageStatus` — `rejected` when the relay answered with an
`OcptSyncError` (carried in the result's `extraInfo`), `unreachable` for anything else the transport
hit (a refused connection, a body that is not the JSON it should be, a directory that cannot be
read), carried as an `OcptSyncTransportFailure` — and `OcptChangesetService.pushLocalEdits`,
`pullAndApply` and `syncOnce` pass that status up unchanged, leaving the cursors where they were. Two
implementations, both converting the exceptions of their third-party layer (`package:http`,
`dart:io`, `dart:convert`) at their own edge:

- **`OcptFolderRemoteStorage`** — a plain directory (`changesets/`, `snapshots/`, which keeps the
  last copy alone, `history-mark`), no network at all.
  It exercised the whole engine before any server existed, and stays as the desktop fallback over any
  file-sync client. Its `newWorkStream` is empty (nothing to observe between launches), and it has no
  peer, so `sendPresence` is a no-op and `presenceStream` is empty too.
- **`OcptRelayRemoteStorage`** — the HTTP + WebSocket transport to the relay. The four request
  operations go over `package:http`; the `events` WebSocket carries everything live, over one
  reconnecting socket kept open while either `newWorkStream` or `presenceStream` has a listener. Its
  read loop routes each inbound frame — the `new-work` ping to `newWorkStream`, any other frame (a
  peer's opaque presence payload) to `presenceStream` — while `sendPresence` writes this replica's
  own frames back up it; a drop reconnects with a small backoff and emits nothing meanwhile (the
  engine falls back to polling `readSince`). The bearer token rides the socket's request headers —
  which works because the client is `dart:io`'s `IOWebSocketChannel`. Without an injected client, a
  connection that gets no answer is given up on after `OcptRelayRemoteStorage.connectionTimeout`
  (ten seconds), for the HTTP client (`IOClient` over an `HttpClient` with that
  `connectionTimeout`) and the socket alike, instead of the operating system's own wait, which is
  over two minutes on Linux.

### The text of a screenplay

`screenplays.fountainText` is **local to each replica** (ADR 0036): the working text, never stamped
nor pushed. What the replicas exchange of it is the history in `screenplay_revisions`, a synchronised
table of **immutable** rows (`id`, `screenplayId`, `parentId`, `mergedParentIds`, `delta`,
`textDigest`, `authorVersion`, `authorDeviceId`, `createdAt`, `isDeleted`). A revision holds a line
delta against the text of what it was written over (`ocptComputeLineDelta`, which keeps what it
removed so it applies backwards too), or the whole text for a root; `textDigest` checks every
reconstruction. `screenplay_sync_heads` is the local table saying where this replica stands: the
leaves of the history it integrated and the text they merge into.

- **Sealing.** At every push (`OcptChangesetService.pushLocalEdits` first calls `sealAll`) a text that
  differs from the head is recorded as a revision written over the head's leaves, authored by this
  device at its stamp tick. A replica with no head records its text as a **root** whose id derives
  from the text's digest, so two replicas that hold the same text when they start sharing make the
  same root: that is what brings a project shared by an older build up to date, and what the
  first push of a newly shared one does. A project nobody shares holds no revision. A text a
  version restore wrote differs from the head and is sealed like any edit. A replica with no head
  and no text records nothing, and adopts the revision another replica sent.
- **Merging.** `mergeScreenplay` seals first, then takes the **leaves** of the history (the complete
  revisions nothing descends from; one whose ancestry has not all arrived waits). One leaf is the
  text, whether it is the replica's head or a revision that descends from it. Several are merged by
  `ocptMergeFrontier`: in id order, each into what came before, by a three-way line merge
  (`ocptThreeWayMerge`) against the maximal common ancestors of the two sides. **The merge is
  written nowhere**: it is a function of the revisions, so replicas that hold the same revisions hold
  the same text whatever order they received them in, and no replica's merge is a new fact the
  others have to merge in turn. The next edit records it, as a revision written over all the leaves
  (`parentId` plus `mergedParentIds`), whose delta is against their merge: that takes them off every
  replica's frontier. (Writing a merge revision per replica was tried first and does not settle:
  replicas that merge different subsets build different merge trees, and keep merging each
  other's.) Reconstruction climbs from the target up its first parents to the nearest text already
  known (the head, a checkpoint, a root, a revision written over several parents) and applies the
  deltas forwards from there; an unreconstructible revision (digest mismatch, missing parent) leaves
  the merge waiting.
- **Overlaps.** The three-way merge keeps every clean region of both sides. On a passage both
  changed differently the side whose revision has the greater `(authorVersion, authorDeviceId)`
  stays in the text, whichever replica computes it; the other is written to `sync_conflicts`, one
  row per passage, with an id derived from the step of the merge and the passage
  (`ocptHunkConflictId`) so the replicas that detect it write one row. With no common ancestor (an
  older build, a history not whole) the whole text of the later side stays and the other whole text
  is a conflict of kind `screenplayFullText`; a blank loser is none. A replica that merged a subset
  of the revisions before the rest arrived may have written a conflict row the final merge does not
  repeat, so a passage can be told more than once. The author of a side is its latest **non-empty**
  revision (`OcptRevisionGraph.authorOf`): a decision that left the text alone is sealed with a high
  version but wrote nothing, and must not decide who keeps a passage it did not touch.
- **`sync_conflicts`** is synchronised: `kind`, `targetTableName`/`rowId`/`columnName`,
  `screenplayId`, `revisionId`, `stepId` (the merge step that wrote the row), the base, winning and
  losing passages with their context and start line, the device and version of each side,
  `detectedAt` (the creation time of the leaf merged, so every replica agrees). Nothing on the row
  says it was decided: the decisions are rows of `sync_conflict_decisions`, and what they say is
  derived.
  `OcptSyncSession` keeps no list in memory any more; the rows survive the session. Both history
  tables stay out of the version payload (see [`foundations.md`](foundations.md)).
- **The name of the project.** A rename is the one row of `project_names`, synchronised and out of
  the version payload (`foundations.md`). Its `name` follows the `short` policy and the table is
  modeless, like `project_dictionary_words`: two renames made apart converge on the later one, and
  the name it replaced is told in the journal, which a modeless table lists only under the
  all-modes scope of the conflicts panel and from which it can be taken back like any short value.
  When the changes a session applied include `project_names`, `OcptSyncManager` reads the name
  again into the open project (`OcptProjectsManager.refreshCurrentProjectName`, from the project
  file, so a version preview stays on screen) **before** it announces the changes on
  `appliedChanges`. Every announcement goes through one path, `OcptAppliedChangesPipe`: a sync's
  and a local decision's (`announceLocalChanges`, which a conflict taken back from the journal
  uses) alike, handled one at a time in the order they were added, so the modes that hear of a
  change find the new name already on the open project, and a rename taken back from the journal
  is read as one received. The manager depends on the projects manager, never the reverse.
- **The editor.** `OcptScreenplayService.saveScreenplayText` takes the `baseText` the editor's
  buffer was loaded from and answers the text it saved. A stored text that is no longer the base
  changed since (another replica's text was merged in): the three are merged (the stored text on one
  side, the buffer on the other, the buffer's version kept on an overlap and the stored one recorded
  in `sync_conflicts` against the head) and the merged text is saved and handed back, instead of the
  buffer overwriting it. `OcptSyncManager.appliedChanges` announces what each run applied
  (`OcptAppliedChanges`); every production mode bloc listens through `MixinOcptModeBloc`
  (`reloadScopesForAppliedChanges`, all of the mode's scopes) and reads its data again, and the
  editor replaces a clean buffer with the stored text silently (`ocptMapCaretOffset` keeps the
  caret on the same place of the raw text; the styled editor puts it back on the block its line now
  lives in). A buffer with typing in it is left alone, its next save merges.
- **Older builds.** A changeset of `format` 1 applies like any other: the text it stamps as a column
  is a local column and is dropped, and its snapshot rows are ignored; it is parked (`olderPeer`)
  only on a real failure. Its text reaches the others once its sender updates and seals its own
  text as its root. Two replicas whose texts had already diverged get a whole-text conflict, which
  is the truth of their state.
- **Roots, waiting, conflicts.** A root has a fixed authorship (version 0, no device, a fixed
  creation time) so its row is the same everywhere. A revision whose text cannot be rebuilt (a delta
  that does not apply, a digest that does not match, a common ancestor that cannot be rebuilt) makes
  `mergeScreenplay` answer `waiting`: the changeset that brought it is rolled back and parked as
  `missingDependency`, shown by the sync panel and tried again after each pull. A conflict row is
  written only when absent, so a resolution is never reopened; a superseded step can leave a
  duplicate of the same lost passage, which the conflict view groups.
- **Rebuilding costs a distance.** `OcptRevisionTexts` starts from the nearest text known — the
  head, a checkpoint (`screenplay_text_checkpoints`, local, the four deepest revisions at a
  multiple of fifty in their chain plus the leaves last integrated), a root — and applies the deltas
  back down on the lines, checking the digest of the target and of the checkpoints it makes.

### The sync session and its status

`OcptSyncSession` drives a paired project: an initial `syncOnce`, a `pullAndApply` on every
`newWorkStream` ping, and a `syncOnce` shortly after this replica's own writes: the session watches
`row_field_versions` and `screenplay_revisions` through drift's table updates (the two tables every
local synchronised edit stamps) and pushes two seconds after the last write of a burst, five at the
latest after its first (`ocptDefaultLocalEditPushDelay`, `ocptDefaultLocalEditPushMaxWait`). What
the session's own runs write — a pull applying another replica's changes stamps rows too — never
schedules a push. A periodic `syncOnce` stays as a long-interval fallback (sixty seconds), and
`syncNow()` is the manual trigger. That debounce is right for typing and too slow for a gesture the
crew must follow, so `pushLocalEditsNow()` (reached through `OcptSyncManager.pushLocalEditsNow`,
which does nothing when no session runs) pushes the pending edits at once: it cancels the two
timers, waits for the runs in flight to settle so that two never overlap, and runs one `syncOnce`;
calls made meanwhile share one more run, started when it settles. The on-set mode calls it after
each gesture that wrote (see `on-set.md`), never for typed text. The session is started and stopped
explicitly — the workspace starts it when it opens a paired project and stops it on close. A
`syncOnce` that succeeds may start the cleaning of the relay's history, detached from it. It
exposes `OcptSyncStatus` (a sealed value: in sync, syncing, offline with a pending count, or an
error): the relay rejecting a request (`rejected`) is an error, anything else — a refused
connection, a dropped socket (`unreachable`), the project database failing under a run — is offline,
and a later success recovers to in sync; a transport failure never throws out of the session.
`start()` answers an `OcptSyncSessionStatus` (`alreadyRunning` rather than a `StateError`), and so
does `OcptSyncManager.syncNow` (`notRunning` when no session runs). The `relayId` keying
`sync_relay_cursors` is the relay's base URL, stable per relay so the same project behind two relays
keeps two independent delivery cursors. Since the key names no project, `pairProjectToRelay` brings
that relay's cursors back to zero and drops its parked changesets before it pushes
(`OcptChangesetService.forgetRelay`; the cursor row is kept, as the trace that the project was
shared): its project id is new, so the relay's log of it is empty, even at an address this replica
already used under another id. A project unshared and then hosted again is that case. Without it,
the old cursors hold back every edit, and the relay, which creates a project on its first append
only, refuses the snapshot.

A locked phone suspends the app, and the relay's `events` socket dies with it, often without ever
reporting it, so only the sixty-second fallback or a tap on the indicator would recover.
`OcptSyncForegroundRecovery` (`lib/managers/sync/`), started and stopped by `OcptSyncManager` from
its own `initLifeCycle` to `disposeLifeCycle`, listens to `AppLifeCycleManager` (and does without
when none is registered, as in a test). It reports a return when the app is `resumed` after having
been `paused` or `hidden`, never after a mere `inactive`, which a desktop emits at every window
focus change and which a healthy socket must survive. Android and iOS report `paused` for a locked
screen, macOS reports `hidden` for a window another one covers fully, and Windows and Linux for a
minimised one, so those reconnect too. On a return with a session running, the manager calls
`OcptRelayRemoteStorage.reconnectEventsSocket` (drop the socket, cancel a pending reconnection,
connect now; the dropped socket's late `onDone` is ignored by the active-socket guard; the HTTP
client the transport owns is replaced too, the old one closed by force, so a request left on a
pooled connection the network dropped cannot hang the sync that follows, while a client handed in
is left alone), has the presence service send a heartbeat (`OcptPresenceService.beatNow`), re-arms
the file transfers (the next in-sync status, whichever run brings it, makes them catch up, since a
photo upload the cut connection failed is resent by nothing else) and runs `syncNow`. The HTTP
calls of the changesets carry no response timeout: a snapshot may legitimately take long. A
request in flight when the owned client is retired by that return ends at once as unreachable, at
the transport (one completer per request, let go of as soon as it settles so that no answer stays
in memory, body read included), since closing a client by force does not end a request over TLS
until its write buffer drains: the digest guard of a cut upload is freed and the catch-up that
follows resends it, and a hung changeset run cannot delay the sync of the return. The late answer
of the abandoned request is ignored. A client handed in keeps its requests. Apart from any return,
a blob request (get, put, list, head or delete) is given up on after
`OcptRelayRemoteStorage.defaultBlobTimeout`, 5 minutes, answering unreachable, so a relay gone
silent cannot block the catch-ups for ever.

### What a pending edit does to a changeset

A field the person is typing in holds its text in a debounce, in no row yet. Written after a peer's
changeset was applied, that edit would be stamped as knowing what the peer wrote, and the peer's text
would be replaced without a conflict. `OcptSyncManager.pendingEdits` (an `OcptPendingEditsRegistry`)
prevents it: the conflicts bloc registers the flusher of every mode and of every row that holds an
edit of its own (the ones `OcptConflictFlusherScope` hands over), and the session passes
`pendingEdits.flushAll` to `OcptChangesetService` as `beforeApply`. A pull awaits it **once**, before
the first changeset it applies (a replayed parked one included): flushing before each of a backlog's
changesets would write, and have the mode read its data again, once per changeset while a field is
typed in (two hundred changesets, two hundred reloads), and what is typed meanwhile is told by the
**bases** of its save (below) instead. A flusher that failed or timed out is therefore not asked
again in the same pull. The edit is then a stamped
row, and the peer's write meets it as a conflict or a journal entry. The registry never throws and
waits three seconds at most for a flusher: one that fails or is slow lets the apply go on and keeps
its edit pending in its field. Nothing is asked when nothing is registered, and a flusher with nothing
to write answers at once. The screenplay editor registers for the decisions only: it merges a
received text by its base text, which is its own path.

A flush waits for what it asks for. A row of a card hands its edit over through
`ocptRegisterEditHandover` (its callback is awaited by `OcptConflictFlusherScope`), and the view
bloc that receives the edit tracks it with `AbsOcptViewBloc.writeImmediately`: the view's flush
awaits the writes in flight, and answers `failed` for one that failed, so a decision does not go on
over an edit that was not written and the typed text stays in its field. Opening the `Edit` dialog
of a conflict flushes first (`OcptConflictsBloc.flushBeforeEdit`): when that fails the dialog stays
shut and the person is told as of a failed decision.

### What a save started from

The flush above only covers an edit that is pending when a changeset arrives. A save that was typed
or loaded **before** a peer's write was applied, and reaches the database after it (a flush that
timed out, a dialog opened on a snapshot, two windows), still carries a stamp that knows the peer's
write and would replace it in silence. `OcptRowStampService.writeAndStamp` therefore takes the
**bases** of a save: per Dart column, the value the edit started from, either as the `bases`
argument or from `ocptRunWithEditBases`, which a view bloc wraps around a service call so the
services keep their signatures (a `scene_breakdowns` row, found by its scene, reads the bases under
the scene id). For every column the save changes:

- when the new value is its base, the person did not change it: the stored value stays, nothing is
  written and nothing is stamped (a form that rewrites every field only changes what was edited).
  The columns of a coupled group (`ocptCoupledColumns`: a debit and a credit, a position id and its
  free label, a slot's anchor, the day and the hour an element goes back) are written whole or not
  at all: when one of them is written, the others are written from the person's values too,
  recording what they replace, so that a debit of 120 never sits beside the peer's credit of 50;
- when the stored value is neither the base nor the new value, someone else wrote it since the edit
  began, and when **another device** stamped it, `OcptReplacedValueRecorder` tells what the save
  replaces, as `OcptConcurrencyDetector` does: an open conflict for a long text, a journal entry for
  a short value, under the id derived from the stamp that is replaced, so two replicas that record
  it write one row (`OcptFieldConflictOps` records what a decision replaces through the same
  class). A person erased (or a row only they own) is never told;
- a column whose stamp is this device's own, or that carries none, records nothing: a lone person
  never meets a conflict with themselves (two windows, a restore, an undo), and a project nobody
  shares has no stamp of another device.

Every save asserts that its bases name keys of the row (`edit_bases_keys_test` also reads the
source of the whole app for the literal bases and the column maps), since a key no row has is
compared with nothing and tells nothing.

The view blocs remember the base when a pending edit begins (`rememberEditBase`, the value the
field showed, read from the mode's data) and give it back to the write (`withEditBases`), which
forgets it once the write answered ok. A flush that wrote several keys and failed on one, or whose
reload failed, does not write the keys that landed again (`AbsOcptViewBloc.writeEachEdit`, until the
mode has read its data again): a second write would carry no base. A number typed as text and
parsed before it is written (a shot's duration, a person's presence and commute, an element's cost,
a location's coordinates, a quote line's quantity, price and rate, a poste's estimate) keeps the
number it replaces as its base.
The dialogs of the budget carry the columns they were opened on in the `bases` of their
`…UpdateConfirmedEvent` (`ocpt_budget_edit_bases.dart`), and the rows of the resources mode that
keep a text of their own (position, unavailability, availability, a role's thing, an element's
scene link) pass the columns they started from, read when the row is built and kept while it is
typed in (a `late` field read at the first change would read what a peer wrote already).

A pick, a date or a document chosen from what the mode shows takes that as its base too: the
resources mode's picks (an element's category, source, owner and flags, a location's permit status,
date and contact, a role's cast and kind, a candidacy's status and audition date), its photos and
documents (a person's, an element's, a permit, the validity of a document), a storyboard panel's
image, the schedule's day date and status, a slot's place and anchor, a crew position, an event's
hour and a block's duration, anchor and sequence, and the episodes and mileage rates of the project
settings (which hold what the page read). These bases are what the mode showed, so a peer's write
the mode has not read yet is told; one already read and shown is what the person chose over.
What a value replaces is recorded as the raw cell value (`OcptRowStampService` reads it back from
the companion), a date as its stored text and an enumeration as its stored name. A floor plan's
geometry (position, size, rotation, field of view, an arrow's curve, an underlay's frame) is
`ignored` by the policy: the last writer wins and nothing is told, by design. A coverage range, a
role merge and the project's own settings (`project_info`, local) write or tombstone whole rows and
never replace a value in place, and a tombstone meeting an edit is the matter of an
edit-versus-delete card.

### Resolving a conflict

`OcptConflictService` (`lib/managers/sync/services/`) reads the rows and writes the decisions.
`ocptGroupConflicts` (`lib/models/rules/`) groups the rows of one lost passage into a card
(`OcptConflictGroup`): rows are one card when the same device and version lost the same text over
the same base text and one side of their context is the same, whichever leaf the step that wrote
them ended on, and **never** when they come from one merge step (the same `stepId`), however alike.
The row standing for the card is one whose kept passage is found in the text. Cards are ordered by
place in the script (episode, then line). A card also says whether **the passage in the text can
still be found** (`ocptLocatePassage`): the passage is looked up by its text, and its context and
recorded line only choose between several occurrences (a renumbered neighbouring heading or an
adjacent edit must not hide the action); a tie is refused rather than guessed. An occurrence needs a
non-blank line of context next to it unless it is the only one and distinctive (several non-blank
lines, or 40 characters), so a short line its author rewrote is not mistaken for another place
saying the same. When it cannot be found, "take the other" is withheld and Keep and Edit remain; an
Edit then starts from the passage found between the lines around it (`ocptLocateGap`) and replaces
it, or, when that place cannot be found either, from the first candidate and is only recorded. A
whole-text card offers Keep and Take the other only, the latter confirmed first and after a safety
snapshot.

- **A decision is an immutable row** of `sync_conflict_decisions` (synchronised, out of the version
  payload): the conflict, the choice, the passage it leaves in the text and the one it took out,
  the device, the time, the revision it sealed, and the ids of every decision that stood when it
  was made (and of those they replaced). Rows are never updated, merged or deleted: the table is a
  grow-only set, so nothing depends on the order replicas receive them in.
- **Where a conflict stands is derived** (`ocptConflictVerdict`, a function of the set alone): the
  decisions no other decision replaces *stand*; none is open, standing decisions with one outcome
  are resolved, several outcomes **reopen** the conflict, the candidates being the standing
  outcomes with the one found in the text first. An informed decision replaces what it knew, so it
  wins. A property test runs random causal histories over three and four replicas in every
  delivery order.
- **Deciding is one transaction**: the open editor's unsaved buffer is written first (the conflicts
  bloc awaits the flushers the modes register), then the text is changed through the ordinary save
  when the decision changes it, a revision is **always** sealed over the leaves of the history (an
  empty delta for Keep), and the decision rows are inserted, one per conflict of the card. A later
  stale save merges against that revision instead of recomputing the hunk under a new id.
- **A merge between two sides that each carry a decision about the same conflict records no new
  row** (`OcptDecidedConflicts`, read by `OcptScreenplayMergeService`): a side is the revisions
  reachable from it minus the common ancestors of the step, each side must hold the revision of a
  decision of that conflict, and what each side kept must be a contiguous run of the lines that
  decision left in the text (a hunk covers the differing lines only). The decisions, standing side
  by side, reopen the conflict; decisions both sides know hide nothing. The text keeps the usual
  deterministic winner. The decision rows come in the changeset of the revision they sealed, before
  the texts are merged; without them a replica would write one row more, never a different text.
- **Nothing is purged.** A conflict decided more than thirty days ago is simply not shown. A
  decision whose choice this build does not know is kept and ignored, the conflict showing as it
  was. A conflict that reopens is told of again, once.
- **The modes follow.** A local decision, like a local save, is announced on
  `OcptSyncManager.appliedChanges`, so the editor and the other modes read their data again; the
  conflicts bloc reads again a moment after the last announcement.

### Concurrent edits of columns

The per-column merge converges on the stamp that wins; what loses is kept
([ADR 0037](../adr/0037-concurrent-edits-of-columns-are-detected.md)).

- **What each replica applied.** `sync_device_knowledge` (local) holds, per device, the versions of
  its writes this replica applied: a prefix and ranges beyond it (`OcptVersionCoverage`), grown in
  the transaction that applies a changeset by the range that changeset covers (above its `since`
  version, up to the highest it carries). A "highest version seen" would claim a write waiting
  parked or on another relay. `OcptKnowledgeOps.seed` fills it for the devices of a file that has
  no row (an upgraded project, a copy of another replica's file). Every pushed changeset carries it
  (`knowledge`), with `since` and the quiet ticks of its range; one without them (an older build's)
  is applied as before and raises nothing.
- **Detecting.** `OcptConcurrencyDetector`, built by `OcptMergeService.applyChangeset` when the
  service has a `deviceId`, looks at each row group before it is overlaid: a column where the
  replica holds a stamp it wrote, the incoming stamp is not a replay (its version is not in the
  coverage held before the changeset), the values differ, and the writer's `knowledge` of this
  device does not contain the local stamp. It also reads an edit meeting a tombstone, from either
  side. Candidates are **settled after every row of the changeset is applied** (`settle`): written
  to `sync_conflicts` under an id derived from the table, row, column and the stamp that lost, only
  when absent, as this replica's own stamped writes, unless both writes belong to decisions about
  one conflict (the `write` columns of `sync_conflict_decisions`). A long text is
  `fieldOverwritten`, a short value `fieldJournal`, an edit meeting a delete `editVersusDelete`
  (the edited columns as JSON, the deleting stamp as the winner). The value columns hold the JSON of
  the raw SQL cell value (`ocptEncodeFieldValue`), which is lossless for dates, numbers, enum names
  and references.
- **The policy** (`ocpt_conflict_policy.dart`) classifies every column of every synchronised table
  as long text, short or ignored; `ocpt_conflict_policy_test` fails on a column nobody classified.
  The table-to-mode mapping stays in `ocpt_conflict_mode.dart`.
- **Quiet writes.** `sync_quiet_ticks` (local) holds the versions of the replica's own stamps that
  were written while applying a changeset, or by the copy of a picture a row only referenced
  (`foundations.md`, "Binary assets") (`engine`), and the tick of a version restore (`restore`).
  Neither is read as an edit: an engine write never raises anything, a restore is told in the
  journal and never as a card.
- **Deciding.** `OcptConflictService.resolveField` keeps (the decision alone), takes the other
  value or edits (a stamped write of the column in the same transaction, the decision carrying its
  stamp), restores or leaves deleted. Whether to write is a comparison with the value in place. A
  restore lifts every `isDeleted` stamped by the tick of the deletion, and answers
  `parentStillDeleted`, writing nothing, when the row, or one it belongs to, belongs to a row
  another deletion took. Another row of the tick in that case stays deleted instead: a task comes
  back without the assignment of a person erased since, a role without their candidacy.
  Taking back a journal entry is taking the other value, and with it the columns coupled with it
(`ocptCoupledColumns`) that the **same overwrite** replaced (the same loser device and version): a
sibling that refuses rolls the whole group back with its outcome. The rows of an edit that met a
delete are ordered by the version of the edit they tell of, never by the moment this replica
detected them, so that a restore of a card of several edits of one text leaves the newest edit in
place on every replica and writes no column a newer edit of the card writes. `OcptConflictService.loadFieldConflicts`
  reads them as `OcptFieldConflict` models (typed values, devices, versions, the decisions and
  their verdict), the journal apart, with the thirty-day rules.
- **Erased people.** An erasure is a **fact**: `deletePerson` writes a `person_erasures` row (grow-only,
  synchronised, out of the version payload) in its transaction, with the scrub of the conflicts and
  decisions about the person and of the parked payloads that can be read as JSON. A person row
  tombstoned by a version restore is no erasure. Every replica records the facts it receives in
  `local_erasures` (`OcptErasureScrub.scrub`, run after a changeset that touches what an erasure
  concerns, and at the session start by `OcptChangesetService.syncErasureFacts`, which also writes
  the fact of an erasure recorded only locally), so that a restore never brings the person back,
  and blanks again what a concurrent edit brought back: the row, the rows only they own
  (`ocptPersonOwnedColumns`) and the roles cast with them. A conflict is about a person when its
  row is theirs or only theirs, or a value it kept holds their id; a row that merely links them
  keeps its conflicts, and a card of another row loses only the edited value that is their id,
  keeping its other values and its decisions. A parked payload is **blanked, never stripped of a
  stamp** (`ocptStripErasedFromChangeset`): the person's stamps take the values of the erasure, an
  owned row's owned columns are emptied, a conflict's or a decision's texts are emptied, and each is
  tombstoned, while identity, references and bookkeeping stay, so that the payload still applies and
  the later changesets of its device are not held behind it for ever. It is blanked when it is
  parked, and again only for a person a changeset newly says is erased; the conflicts rescanned
  after a changeset are the ones it brought or the engine wrote for it. An old `local_erasures`
  entry of a person who is live and not blank (a version restore brought them back under an older
  build) is forgotten, not made a fact. No edit-versus-delete conflict is raised about them.
- **Restoring and leaving deleted.** A restore of a deleted row lifts the tombstones of the very
  tick of the row's own deletion, except for the history tables (every `sync_*` table,
  `screenplay_revisions` and `person_erasures`), which a decision writes in its own tick and which
  are never lifted nor deleted again. A conflict records whether the deletion came from a project
  version restore (`sync_conflicts.isFromRestore`, set from the quiet tick that both replicas read
  alike): such a tick tombstones hundreds of unrelated rows, so the card lifts only the row, the
  rows it belongs to that fell in the tick, and the rows that belong to it (transitively) that fell
  in it. In every restore, a row that came along and that also belongs to a row which stays deleted
  stays deleted; only the row itself and the rows it belongs to answer `parentStillDeleted`, writing
  nothing, when one of them belongs to a deleted row outside the set. Ownership is
  `ocptOwnershipReferences`, with a guard test over every foreign key of the schema. The edited
  values the card shows are written where the row does not hold them, **on a live row too**, and
  every non-ignored value so replaced is recorded under an id derived from the stamp it replaced
  (the journal, or an open conflict for a long text), so another card of the same row, or an older
  card of a row restored otherwise, edited and deleted again, never overwrites in silence. Restore
  is refused (`referenceDeleted`) when a value it writes names a deleted row; taking back or editing
  a reference is refused the same way. Leaving a row deleted answers `changed` for a live row no
  standing restore brought back, and puts back exactly the rows a standing restore lifted.
- **Cost.** `row_field_versions` is indexed by `(device_id, version)` and by `version`, so the
  highest version of a device, the engine ticks and the stamps of a range are index reads. The
  knowledge is seeded once per open project, quiet ticks are read for the versions a candidate
  concerns and forgotten once no stamp of theirs is current.

### Who did it: `sync_devices`

The name a person gives their device is stored once per app (`OcptPropertiesManager.deviceName`) and
copied into the `sync_devices` table of every project the replica shares, by the session at its
start and again when the name changes (`OcptSyncManager.setDeviceName`); each row is written by its
own device alone. The first share and the first join ask for it (`OcptNamePromptDialog`, `Later`
allowed, asked again next time); the app settings hold it too. A reader looks a device up by id
(`ocptDeviceLabel`): the name, or the presence label (`platform · last three characters`) when there
is none. The presence avatars use it live, the presence frame itself unchanged. The table is
synchronised but out of the version payload: it records who a device is, not what the user edits.

### What a merge may leave in a project

The merge converges and tells what it set aside; it can also leave a state no service would write
(two rows for one fact, a row inside something deleted). The rule
([ADR 0038](../adr/0038-a-merge-prevents-meaningless-doubles-and-shows-the-rest.md)): **prevent
the double where the row is created, show what cannot be prevented, never rewrite or move what a
person wrote.**

- **Link rows have the id of their pair** (`ocptDeterministicLinkId`, UUID v5 of the table and the
  ids it links) in `scene_sets`, `scene_elements`, `role_elements`, `role_episodes`,
  `role_candidates`, `shooting_slot_cast`, `shooting_block_candidates` and `scene_breakdowns` (one
  per scene). A service looks the pair up first (a live row is answered, a tombstoned one is
  lifted, a row of an older build under a random id is reused) and creates it under that id
  otherwise, so two creations are one row: their notes meet in the per-column detection above, and
  two equal ones raise nothing. Several crew rows of one person, several blocks of one shot and
  overlapping coverage ranges are meant, and keep random ids. Project versions, the portable
  package and project duplication keep ids as they are, so none of them re-mints a link. A pair
  whose id a row of **another pair** holds (a row a merge of roles or a fold of scenes re-pointed
  in place keeps the id it was minted under) is created under the next generation of its id
  (`OcptFreeRowId`), never the taken one: the primary key would refuse it for ever.
- **A creation says nothing of what nobody typed.** Two replicas that create one pair or one
  role of the text write every column, and the defaults of one would beat, by a higher tick, a
  value the other typed. So a creation stamps **at the floor** (`ocptFloorStampVersion`, 0, below
  every tick) the columns nobody supplied (`floorColumns` of `OcptRowStampService.writeAndStamp`),
  and only the identity of the row and what was supplied carry the tick. A floor travels with the
  row it belongs to (the push adds the floors of the rows it sends, which `version > watermark`
  would never select), creates the row on a replica that has none, loses to every other stamp,
  whatever the ticks and the order the replicas meet in, and is no write: it is never counted as
  known by `OcptKnowledgeOps`, never detected, never a reason for a card. Role of the text: every
  column but its id is a floor, so a rename, a casting, notes or a deletion made elsewhere are
  never reverted by a replica that mints the role later with a higher clock. Two floors of one
  column settle by the creator whose `id` stamp wins the row (the loser's floors may never leave
  its device, so the devices alone could leave each replica its own). Rows of an older build keep
  the stamps they have, and a restore writes real stamps, since it is a person's choice. Two
  replicas that retain different candidates leave two retained candidacies and one cast: the
  merge tells it in
  the journal on the cast of the role (`OcptCastDisagreementOps`) and a person decides.
- **Roles of the text.** `OcptRoleIndexReconcileOps` creates a role under
  `ocptDeterministicScreenplayRoleId(name)` and its episode link under the id of the pair: a
  character both replicas wrote is one role. An id that already holds a row (a deleted role of the
  name, which a cue that comes back does not resurrect, or a live role that was renamed) is passed
  over for the next generation of the name (`generation:`), the same on every replica that holds
  the same rows, so the new role is fresh and uncast, as it always was; a role added by hand of
  the same name is another role, as before. The engine path
  mints nothing the user's save would not.
- **Old doubles are read, never repaired.** Reads that list or count a pair
  (`ocptFirstRowPerKey`) keep the lowest id; a write goes to it; removing a scene from a set removes
  every twin. `getSingle` is never used on a pair.
- **Scene folds.** `scene_folds` (synchronised, grow-only, out of the version payload: a restore
  must not forget which scene took another's place) records `sceneId → survivorId`, written by
  `OcptSceneIndexMergeOps.mergeScene` alone. After a changeset that touched a table naming a scene
  (`ocptSceneNamingTables`), `OcptScreenplayService.followFoldsAndDetach` re-points every
  live row under a scene a fold tombstoned onto its survivor (chains followed, survivor live, source
  still tombstoned, engine writes: quiet, and a second run finds nothing). A source that is live
  again keeps what is written under it. Never by heading: a scene a person deleted or cut has no
  fold, so two identical headings stay two scenes and deleting one moves nothing. The shots under
  a scene cut from the text, or folded into a survivor deleted since, are detached as a save
  detaches them, and stay listed with the heading. What a fold writes to the rows that hold what
  people typed (`ocptFoldMergedTables`: a breakdown's notes and status, an element's quantity and
  notes) is not quiet: a concurrent edit of such a row meeting the fold's merge or tombstone is
  told like two people's (a conflict on the column, a card on the tombstoned row), so a note typed
  while two scenes were folded is never lost silently. The fold records who typed what it
  overwrites (`fold_typists`, local), and the conflict names that person, not the replica that ran
  the fold.
- **Work inside something deleted** extends the edit versus delete of this section. A row created
  or changed by a device that did not know of the deletion of one of its owners
  (`ocptOwnershipReferences`, transitively, `OcptOwnershipWalker`) is told on the **topmost deleted
  owner**, once for each deletion and each worker device (the id of `ocptDeleteConflictId`), the
  rows listed under the `@work` key of the card's values (`table/id`, one per line; it names no
  column, so a restore writes nothing for it). Detected by the author of one of the two writes:
  the replica that deleted when it receives the work, the replica that did the work when it
  receives the deletion; both orders, three devices and the pull-only path write the same card.
  Restore lifts the deletion by the rules above, so the work reappears; Leave deleted keeps it
  hidden. Both sides climb the owners of a row through live rows to **every** deleted owner it
  hangs from (`OcptOwnershipWalker.deletedOwnersAbove`: one query a table and a level, whatever
  the number of rows a changeset deletes), and each of them is told. Work that comes to light
  after a card was written joins it while it is open, and opens the card of the next round
  (`ocptDeleteConflictId`'s `round`) once it was decided. Nothing is raised for a deletion that
  leaves rows nobody touched since, for a writer that knew of the deletion, for an engine or
  restore write, for what an ordinary save of a text derives (the tick of the save is a quiet
  tick of the `derived` kind: the scenes, the cast links, the tags it writes are the text's
  consequence, and the conflict of the text tells what two edits of it did) or about an erased
  person. A link a person writes by hand still counts. **A scene** is
  the one thing Restore cannot mean (`ocptCanRestoreDeletedRow`): its heading left the text, and a
  live row with no heading would be deleted again by the next save, so the card offers Leave
  deleted and the list of what was added; the shots written under it are detached and stay listed.
- **Alerts** (`ocptComputeConsistencyAlerts`, computed from the rows by
  `OcptConsistencyService`, never stored, only while the project is paired): duplicates that two
  different devices created by hand (people of one name that no e-mail or phone tells apart,
  locations of one name and town, sets of one location and name, elements of one category and
  name, roles of one name and one origin: added by hand, or introduced by the text) and
  contradictions only a merge produces (a cash entry
  with a debit and a credit, a window ending before it starts (an unavailability, an availability,
  an allowance or a task, whose days are read and compared as the `yyyy-MM-dd` start of the stored
  text, since two devices may write one day with different offsets), a commitment on a line of
  another poste). Nothing on codes, day dates or the placement of a slot. A report is read again
  only when its fingerprint (the count, the sum and the highest version of the stamps of the tables
  the rules read) moved. **Dismissing** writes the key of the alert to `dismissed_alerts`
  (synchronised, grow-only, out of the payload): a digest of the rule, the rows and the values
  compared, so nothing of the project is in it in clear and the alert comes back when a row changes.
  It also keeps a digest of each person the alert compared (`person_tags`), so that erasing a person
  tombstones the dismissals about them on every replica (`OcptErasureScrub`): a key made of what an
  alert compared must not outlive the person, and a plain digest of a name and a row id could
  otherwise be tried against a guess. The only other action is merging two roles of one origin
  through `mergeRole`.

The invariants a service keeps, and what a merge does to each:

| Invariant | Can a merge break it? | Decision |
| --- | --- | --- |
| One live row per pair (the nine link tables) | Yes: two creations apart | Id of the pair: the same row; older twins read once |
| One role per character of the text | Yes: a new cue read apart; different deleted generations | Deterministic role id and link; two generations are an alert, merged by hand |
| One scene per heading occurrence | Yes: two replicas mint a scene | Scene ids of the text, fold recorded as a fact |
| A row under a live scene | Yes: written under a scene folded away | Follows the survivor through `scene_folds` |
| A shot under a scene of the text | Yes: written under a scene cut | Detached, as a save detaches |
| A child of a live owner | Yes: work inside a deleted owner | Edit versus delete card on the owner |
| A line of a poste holds its commitments | Yes: two writes of the references | Alert |
| An entry is a debit or a credit | Yes: two writes of its sides | Alert |
| A window ends after it starts, a task's deadline included | Yes: two writes of its bounds | Alert |
| Two hand-made objects of one name are one | Yes: two devices add it | Alert, dismissable; roles can be merged |
| Codes, day dates, a slot's set and location | Yes, and meant to be changed freely | Nothing |

### What the user sees of conflicts

`OcptConflictsBloc` is provided **once, by the workspace page**, above every mode: the conflicts
of a project are one list whichever mode shows them, so the `Conflicts` dock tab of the seven modes
(one shared `OcptConflictsPanel`), the dots on the mode switcher (`ocptConflictModeOfTable` maps a
table to the mode where its rows are edited), the count and the line of the sync panel, and the
notices all read the same state. (This departs from ADR 0034's view bloc, which takes the bloc of
its mode: this one has no mode to belong to.) It reads again whenever a sync applied rows of
`sync_conflicts`, `sync_conflict_decisions`, `sync_devices`, `screenplays`, `scenes` or any table
the conflict policy classifies, and tells **once** of a batch of new conflicts (passages, fields and
deleted rows together), only when one involves an edit of this device, through the app's one notice
(`ocptShowNotice`). A conflict read during a read-only preview, or by a read that announces
nothing, is told by the next announcing read; only what a project holds when it opens is not news.
A card is told of by its lost passage and the decisions that stand, so a duplicate row joining it is
not told again and a reopening is, once. A read-only preview keeps every card readable and withholds
every action. Putting the other whole text in place of the screenplay is confirmed by the workspace
page, not by the card: the bloc asks (`OcptConflictsConfirmation`) and the page opens the dialog
and sends the decision again, confirmed. `Go to the passage` on a card of another episode or mode
switches to the screenplay and the card's episode with an `OcptScreenplayRevealRequest`, which
lands the caret on the passage once the text is loaded. The open and resolved cards are worked out
once with the state.

**Conflicts about fields and rows, in every mode.** The bloc reads them with the passages
(`loadFieldConflicts`, then `loadFieldContext` for what a person needs to read them: where each
object stands and the project's currency). A chain of merges can leave several rows for one column of
one object; `ocptFieldConflictCards` makes them **one card** (`OcptFieldConflictCard`) whose `others`
list the values still open, newest first, or, once decisions made apart disagree, the outcomes of
those decisions; deciding a card writes one decision per open row (`resolveFieldCard`: the row whose
value is taken writes it, the others keep what is then in place). Counts are per card: the tab badge,
the dots of the mode switcher, the sync indicator and its panel line all read
`openCount`/`openCountOf(mode)`, which include the passages and the field cards of every mode and
**never the journal**; a table that no mode edits (`ocptConflictModelessTables`) counts in the total
only and is listed under `All modes` only. A decision answers `changed`, `parentStillDeleted` or
`referenceDeleted` without writing, and each is a notice (`ocptConflictsNoticeMessage`).

The words are never in a model. `OcptObjectPlace` (`OcptObjectPlaceOps`, from the `ocptPlaceSpecOf`
table spec) is the chain of objects an object belongs to, outermost first, named by what the rows
hold; a deleted or missing parent is a flagged step, never an error, and the episode is left out
when the project holds one. `ocptFieldValueSpecOf` says how a raw cell value is read
(`OcptFieldValueKind`) and `ocptFormatFieldValue` formats it, given an `OcptFieldValueLabels` the UI
builds from `Tr` (`ocptFieldValueLabelsOf`); a value of a shape or an enumeration name this build
does not know is shown as it is. `ocptConflictFieldLabel` and `ocptConflictObjectKindLabel`
(`lib/ui/widgets/helpers/ocpt_conflict_field_labels.dart`) word every long and short column and
every table; `ocpt_conflict_field_labels_test` fails on one left out, and
`ocptShortColumnsWithoutValueSpec` on a short column no spec reads.

**The panel** is a lazy list flattened once per state: the open cards, then `Resolved (n)` (passages
and fields, latest decision first), then `Overwritten automatically (n)`, both collapsed, the latter
grouped by object so that a version restore that overwrote dozens of fields is one line per object.
Taking a journal value back is `takeOther` on its row, an ordinary edit; the columns that only mean
something together (`ocptCoupledColumns`: a debit and a credit, a position id and its custom label,
the three columns anchoring a slot, the day and the hour an element goes back) are taken back
together, and a value is never put back on an object that was deleted since (`rowDeleted`). A card
of several rows is decided in one transaction: a row that cannot be decided leaves none written, and
a decision shown against a value that moved since (`expectedInPlace`) is refused as `changed`. The
conflicts bloc reads again, debounced, after any local save while it holds an open card or a journal
entry (`OcptSyncManager.localEdits`), but only when what the conflicts depend on changed: a sync of
a table no conflict is about, or a save of a value no conflict is about, first compares
`OcptConflictService.loadFingerprint` (three aggregate queries: the conflict and decision rows, and
the stamps of the rows the conflicts are about) with the one of the last read, and stops there when
it is the same. The rows in place and the places of the objects are read a table at a time, and the
places of the journal only once its section is open (`OcptConflictsJournalToggledEvent`).
A document is placed where it shows (`reverseParents` of the place spec): a receipt under its entry,
a panel's image under its panel and a floor plan's underlay under its set, and its conflicts belong
to the budget or the shot list (`ocptConflictModeOfRow`, `OcptObjectPlace.mode`).
`Go to the object` is an `OcptConflictGoToRequest` (table, row, column, card): a mode that has an `onGoToObjectRequested`
handles it when the object is of the episode shown, any other is switched to (the episode first, when
the object is of another one that is neither deleted nor missing) with an `OcptObjectRevealRequest`,
which every mode honours through `OcptObjectRevealHost`. The host also hands an `OcptRevealTicket`
to the lists below, for three seconds: an `OcptRevealScrollTarget` around a list scrolls the object
into view, once per request. A lazy list finds the row by index (`indexOf`; a separated list counts
its separators) and, when it is not built (the 400th of 500), moves to where the rows built say it
should stand, again until the row is built; a list that builds everything, and a row inside another
one (a shot under its sequence), is found by an `OcptRevealAnchor`. A row in view does not move
the list, the nearest container the list shows stands in for an object it does not, and the user
scrolling by hand ends the request for that list.

**Seams for a mode.** `OcptConflictsState.openFor(table, rowId[, column])` is an index built once
with the state; `OcptConflictRowMark` is the dot of a row, `OcptConflictInspectorGroup` the amber
group a mode puts as an ordinary child of the content it scrolls with (never pinned), and both
build nothing without an open conflict.

In the screenplay, `ocptConflictSpans` finds each open passage in the text being edited. The
styled editor draws an accent bar in the left margin through a super_editor document layer
(`OcptConflictBarsLayerBuilder`, page simulation and fluid alike) in the page's left margin, left
of the scene numbers and scaled with the zoom (`ocptConflictBarLeft`), a click on which (or Enter
on the focused bar) opens the same card in a popover (`OcptConflictPopoverHost`, around the styled
editor): under the passage when there is room, over it otherwise, beside it for a passage taller
than either; Escape, a click outside, the system back button, a mode change and the editor leaving
the tree close it, and so does the card being decided. The raw source tints the passage; the scene
list puts a dot on the scene and the inspector a group at its top. When a merge changes the line
under the caret, a short notice says who wrote the change (`ocptChangedAroundLine`).

**Work inside a deleted object.** The card of an edit that met a delete tells what the editor was
doing inside the object in words (`OcptConflictWorkList`): the rows of `OcptFieldConflict.workRows`
counted by kind (`ocptWorkCountsByTable`, `conflictWorkItems`: « Léa y ajoutait ou modifiait 2 plans
et 1 décor »), opening on the places of the first twenty (`ocptWorkPlacesShown`, whose places the
bloc reads with the cards; the rest is counted). `editedValues` never holds the `@work` key: the
model strips it where the rows are read, so no card, announcement key or restore sees it. A scene
(`ocptCanRestoreDeletedRow`) offers only `Leave deleted` and says its heading left the text and,
when shots are among the work, that they are listed under the shot list's orphaned shots.

**Alerts** are the other display of ADR 0038, separate from the conflicts. `OcptConsistencyBloc`
(workspace-level, `lib/ui/pages/workspace/consistency/`) holds the `OcptConsistencyReport` of
`OcptConsistencyService.load`: the alerts, the places of their rows, and per row who created it and
the values the rules compared (`OcptConsistencyRowDetail`, read from the snapshot, never stored),
and whether the project is paired. It reads again after a sync that applied a table the rules read
(`sync_devices` forces it, a name arriving changing no fingerprint), after a local save while the
project is shared (debounced) and when a session starts or stops, and each read answers `null`
when the fingerprint did not move. A duplicate card says what it is (« 2 personnes semblent être la
même »), lists its rows with their place, who added them and what tells them apart, a `View` each
(`ocptGoToObject`, shared with the conflicts panel), `Not a duplicate` (`dismiss`, which says it
applies to everyone) and, for roles, `Merge` (`mergeRoles`, through the page's confirmation). A
contradiction is one sentence and a `View`. The `Alerts` tabs are in
[`foundations.md`](foundations.md).

### Presence

`OcptPresenceService` rides the same transport a paired project already syncs over. It heartbeats
this replica's own `OcptPresenceFrame` — its `deviceId`, platform and current `OcptWorkspaceMode` —
every five seconds through `sendPresence`, listens to `presenceStream` for peers doing the same, and
keeps an `OcptPresenceRoster` of whoever heartbeated within a twelve-second timeout, dropping a peer
gone silent longer on the next tick. Disconnects are handled entirely by that timeout, so the relay
never has to learn *who* left — it only ever rebroadcasts opaque frames. `OcptSyncManager` builds,
initialises and starts the service alongside the sync session, and stops it by disposing it, and
`updatePresenceMode` reports a mode switch so it reaches peers on the next heartbeat. Nothing about
presence is persisted, on the device or the relay: it is entirely ephemeral by construction.

## The data model

Documented as schema in [`foundations.md`](foundations.md); its sync meaning:

- Every **synchronised** table carries `isDeleted` (ADR 0010): no service ever deletes a
  synchronised row — a "delete" is an update to it, and every read filters tombstones out.
- **Ordering is `sortKey`**, a fractional index, so a move writes exactly one row and two concurrent
  insertions at the same index coexist; the legacy `position` column is never renumbered.
- **`row_field_versions`** is the per-column stamp sidecar the merge reads. A per-replica `deviceId`
  lives in `OcptPropertiesManager`. A stamp's column name is the **Dart spelling of the SQL column**
  (`ocptDartFieldName`), and `OcptRowStampService` takes it from the row class's `toJson` keys, so
  a column whose Dart getter differs from its SQL name carries a `@JsonKey` naming the SQL one
  (`storyboard_annotations.text`, the budget `posteId` columns); a guard test fails on any
  synchronised table whose row keys and columns disagree. Before that key existed, an annotation was
  stamped `labelText`, which the push and the merge could not map to a column and refused: schema
  v5 renames those stamps to `text` (keeping the higher one if both exist). A project version
  captured earlier still carries `labelText` in its payload stamps; restoring or previewing it is
  unaffected, since a restore only folds the stamps in as a clock floor and never writes them
  verbatim, and the floor of the `text` column may then sit one step low in the rare case a
  version held a higher `labelText` stamp than the working copy does.
- Some tables are **local to a replica and never synchronised** — no `is_deleted`, so the rule in
  `lib/models/rules/ocpt_synchronised_tables.dart` drops them out on its own: `sync_relay_cursors` (one
  delivery cursor per relay), `sync_pairings` (a project's relay base URL),
  `sync_parked_changesets` (the changesets received and not yet applied, schema v6),
  `sync_device_knowledge` and `sync_quiet_ticks` (what a replica applied of the others' writes, and
  which of its own versions were no person's edit, schema v6) and
  `screenplay_sync_heads` (where this replica stands in a screenplay's history, schema v6) and
  `screenplay_text_checkpoints` (whole texts that spare a walk through it) and
  `asset_blob_transfers` (schema v7, see "Owned files travel as blobs": where each file of an owned
  asset stands against the relay, which another replica can only disagree with, and which a restore
  must not rewind).
  `project_versions` and `local_erasures` are local too. `screenplay_snapshots` keeps its
  `is_deleted` column, which pruning marks, and is local all the same
  (`ocptLocalTombstonedTables`): the safety copies of a device's own text, which a push no longer
  carries and a merge no longer reads.
- **`scenes` is synchronised for its identity** (ADR 0036): `id`, `screenplayId`, `heading`,
  `sceneNumber`, `position` and `isDeleted` are stamped and merged like any table, and the eight
  tables naming a scene by id can therefore be applied anywhere. `charStart` and `charEnd` are
  **local columns** (`ocptSynchronisedLocalColumns`): never stamped, never pushed, ignored when
  received, 0 on a row received for the first time until the derivation measures it. A new scene's
  id is deterministic (`ocptDeterministicSceneId`, UUID v5 of the screenplay, the text's digest and
  the heading index), the engine path of the scene index (`isIncomingMerge`) matches and measures
  but never creates nor tombstones a scene, and — on that engine path only, never on a user's save —
  the live rows of a heading beyond the number of
  times the text holds it are folded into the lowest id (`OcptSceneIndexMergeOps.mergeScene`),
  their children re-pointed and what the user wrote on them merged into the survivor's.
- **A changeset carries a `format`** (`OcptChangeset.currentFormat`, 2; absent reads as 1). A build
  that predates synchronised scenes refuses these changesets (`unknownTable`) and goes offline; a
  current one parks what an older peer sends and cannot be applied, as `olderPeer`.
- **History tables out of the version payload.** `screenplay_revisions` and `sync_conflicts` are
  synchronised yet absent from `OcptProjectVersionCodec`'s payload, `contentDigest`, `applyPayload`
  and `hydratePreview` (ADR 0036): a restore that tombstoned them would remove what the other
  replicas merge against.

## The relay server

One binary, one port, one SQLite file, behind a TLS-terminating reverse proxy. `OcptRelayStore`
holds tables of nothing but opaque payloads — a project's token hash, its changesets keyed by an
assigned per-project sequence, its latest snapshot, its blobs, the record of the blobs deleted and
one opaque mark per project.
`OcptRelayServer` is a `shelf` handler over it with fifteen routes — eight for the log, its snapshot,
its mark and the live socket, seven for blobs (below): `POST/GET …/changesets` (append returns the
assigned sequence; read is since a required `?since=`), `PUT …/changesets/<sequence>` and `GET/PUT
…/history-mark` (below), `POST/GET …/snapshot` (a descriptor plus base64 bytes), and the
`…/events` WebSocket, which is bidirectional: it pings a project's subscribers whenever a replica
appends, and rebroadcasts any *other* frame a subscriber sends — a peer's opaque presence payload —
to that project's other subscribers, never to the sender. It moves opaque bytes and never decodes a
payload — **if a reviewer finds a table name or a domain type in this package, the design has
drifted.**

**Blobs are opaque bytes under a content-derived id.** `blobs(projectId, blobId, bytes)` holds a
file the app wants to share without carrying it through the changeset log (a photo, today — the
relay never learns that), keyed by `blobId`, the lowercase hex SHA-256 of the bytes
(`OcptBlobId`). The table is created by `CREATE TABLE IF NOT EXISTS` like the others, so a database
written before blobs gains it on its next start. The routes, behind the same bearer token and
project authorisation as the rest, in the same error-body format:

- `PUT …/blobs/<blobId>` — the body is the **raw bytes**, not JSON. The relay stops reading a body
  once it passes the per-blob cap, never buffering more than one chunk beyond it, and refuses a
  declared `Content-Length` over the cap before reading anything. `204` when stored and `204` again
  when the project already held it (idempotent, even at its quota); `400 malformed` for a
  malformed id or a body whose SHA-256 is not `<blobId>`; `413 payloadTooLarge` over the cap;
  `507 quotaExceeded` when the project's blobs would pass its quota. A newly stored blob pings the
  project's `events` subscribers, since a device waiting on a missing blob retries on a ping.
- `GET …/blobs/<blobId>` — `200` with the raw bytes (`application/octet-stream`), or
  `404 unknownBlob`.
- `HEAD …/blobs/<blobId>` — `200`, or `404`, with no body. Every refusal of a `HEAD` carries an
  `X-Ocpt-Error` header naming the code (`unknownBlob`, `unknownProject`, `badToken`), because
  it has no body to say why — which is what lets a client tell "this relay does not hold the blob"
  from "this relay has no such route".
- `GET …/blobs` — `200` with the JSON array of the blob ids the project holds, ascending, for
  reconciliation.
- `DELETE …/blobs/<blobId>` — `204`, whether the blob was held or not; `400 malformed` for a
  malformed id. Its bytes, when held, are deleted (and overwritten in the database file, `PRAGMA
  secure_delete`), its room is given back to the quota and a row `blob_deletions(projectId,
  deletionId, blobId, deletedAt, mark)` is written, `deletionId` being a UUID the relay mints
  (`OcptBlobDeletion`). A blob not held is recorded too, so that another relay holding it deletes
  it, unless a deletion of it is already on record since it was last stored: asking again adds no
  row. `mark` is a counter of the store, taken anew by every delete asked, a repeated one included.
  No ping is sent, and a later `PUT` of the same blob is accepted, so that a file may legitimately
  be put back. The relay is never told why a blob is deleted, and deletes it whatever still refers
  to it.
- `GET …/blob-deletions` — `200` with `mark`, the store's last one, and the recorded `deletions`
  (`deletionId`, `blobId`). `POST …/blob-deletions` — applies the `deletions` recorded by another
  relay, `since` being a mark it was given: nothing is done for a `deletionId` already known, and
  otherwise the blob is deleted if held and the deletion recorded. It answers `mark`, the one after
  them, and `deletedSince`, the blobs a delete was asked for after `since` and before them. `400
  malformed` for anything else, and `413` past 500 deletions or 128 KiB in one request
  (`maxBlobDeletionsPerRequest`, `maxBlobDeletionsBodyBytes`), the reconciliation sending as many
  requests as it needs. Both serve reconciliation.
- A `PUT` may carry `X-Ocpt-Unless-Deleted-After: <mark>`: a blob not held whose deletion was asked
  since that mark is then refused, `409 deletedMeanwhile`. Only the reconciliation sends it.

**Limits**: 20 MiB per blob and 2 GiB per project, both held by `OcptRelayStore` (`maxBlobBytes`,
`blobQuotaBytes`; the defaults `defaultRelayMaxBlobBytes` and `defaultRelayBlobQuotaBytes` are
stated once, in `ocpt_relay_store.dart`) and configurable through `OCPT_RELAY_MAX_BLOB_BYTES` and
`OCPT_RELAY_BLOB_QUOTA_BYTES`. The store enforces them, so a blob copied in by reconciliation obeys
the same caps as one uploaded. There is no chunking: the size is capped at the source. A reverse
proxy in front of a relay has to let request bodies of the per-blob cap through (the relay's README
says how). The app's client gives one blob request 5 minutes (below), which 20 MiB fits into from
about 0.6 Mbit/s.

**The log is never pruned, and one copy is kept.** Only a joining device reads a snapshot, so a
changeset removed from the log would be lost to any device that had not read it yet: `uploadSnapshot`
leaves the log alone. It does keep one snapshot per project, the one reaching the furthest
(`sequenceUpTo`), the newer of two reaching as far: in one transaction it deletes the previous one
and writes the new one, and an upload stopping short of the held one is dropped, answered `204` like
any other and pinging nobody. A relay without this still prunes. A device cleaning the history
reads the held copy back for that reason.

**A store opened over an older relay's database takes it over**, in one transaction, so that a start
cut short leaves it as it was. It keeps of each project the snapshot flagged as its latest, which is
what joiners were served, or the one stored last when none is, and deletes the others: apps up to
v0.5.1 numbered their snapshots from their own clock, so how far those reach cannot be compared.
Once, when the database has no `history_marks` table yet, it also numbers above the log, in their
order, the changesets sitting at or below the position that snapshot reaches. The old relay deleted
everything there as it took a snapshot and counted on from what was left, so such a changeset came
later and sat behind the replicas' cursors, read by nobody. A replica reads a moved changeset again:
the app merges it column by column, where a stamp already held changes nothing, and the reconciler
knows it by its `changesetId`. A change that waits on a device for a newer app can then be shown
waiting twice; both apply. That first start also brings every push cursor of reconciliation back to
zero, since the older one could pass a change the upstream never got, which the next run now sends.

**The content of a past changeset can be replaced.** `PUT …/changesets/<sequence>` takes the new
envelope and the digest of the content it was made from, and writes it over the one held at that
position, when both carry the same `changesetId` and `originDeviceId` and the held content has that
digest, compared and written in one transaction: `204`; `404 unknownChangeset` when the log holds
nothing there; `409 changesetMismatch` when the identity differs; `409 changesetContentMismatch`
when the content was replaced since; `400` for what cannot be read, a missing digest included. The
sequence number, the order of the log and the changeset's `createdAt` stay. A row written before
`changesetId` had a column is compared with its stored envelope, and gets the column filled. It has
the authentication, the throttling and the absence of a size limit of the append route, creates no
project, and pings nobody: there is nothing to read again. The relay is not told why.

**Each project holds one mark.** `GET/PUT …/history-mark` reads and keeps `{"mark": string|null}`
(`OcptHistoryMark`), at most 128 characters, in `history_marks`, a table an older database gains on
its first start; a null forgets it. The relay never reads it, and reconciliation never carries it:
it speaks of one relay's log.

**What is superseded or replaced leaves the disk when the request is answered.** The store runs with
`PRAGMA secure_delete`, which overwrites freed content in the database file as the transaction
commits, and truncates the write-ahead log afterwards for a database set to use one. Another
connection reading the database at that moment keeps the log from being truncated: the bytes then
stay in the files until the next write after it is done, or the next start. What the file system
keeps of a deleted journal is out of its reach.

**`append` is idempotent on the envelope's own `changesetId`.** `OcptRelayStore`'s `changesets`
table carries a `changesetId TEXT` column (a legacy database gets it through an idempotent
`ALTER TABLE … ADD COLUMN`, run on every startup) under `UNIQUE(projectId, changesetId)`; `append`
checks for an existing row with that `(projectId, changesetId)` first and, when one is already
there, returns its sequence without inserting a second row — only a first sighting of a
`changesetId` consumes a new sequence number. `OcptRelayServer`'s `POST …/changesets` is
behaviourally unchanged by this (it already returned whatever sequence `append` handed back), but a
duplicate `POST` now answers with the same `{"sequence"}` rather than storing the changeset twice.
This is what lets a set relay re-push a whole day's log to a prep relay every evening with no
growth on a re-run — see reconciliation below.

**Two secrets, neither ever typed into the server** ([ADR 0009](../adr/0009-offline-first-sync-through-a-domain-blind-relay.md),
and `packages/ocpt_sync_relay/README.md`'s own deployment topology). The **instance enrolment
secret** is set by the
operator at deploy time as an environment variable; an append for an unknown project creates it only
when the request carries that secret, so whoever holds it creates projects from the app alone, with
nothing to provision by hand. The **per-project token** is minted by the client at pairing time and
opens exactly that project; the relay stores only a fast hash of it (the token is full-entropy
machine output, not a password), and failed authentications are rate-limited per source, which
doubles as the cheapest denial-of-service guard. `buildRelayServerFromEnvironment` reads the port,
address, database path, the enrolment secret and the two blob limits;
`bin/ocpt_sync_relay.dart` serves it with a
clean SIGINT/SIGTERM shutdown. A multi-stage `Dockerfile` compiles the binary onto a slim runtime
carrying only `libsqlite3`; the `docker-compose.yml` runs one relay, a second person being a second
service — same image, its own secret and volume — never a second tenant inside one.

## Relay-to-relay reconciliation

A set relay on location gathers a day's changesets with no internet at all; at the end of the day it
reconciles them against the prep relay — as a **client** of it, reusing the same wire protocol every
replica already speaks, so no second merge implementation exists. The relay stays domain-blind
throughout: relay-to-relay reconciliation needs no domain merge at all, since the per-column stamps
inside a changeset's payload are relay-independent (ADR 0010) — moving opaque changesets between two
relays and letting *replicas* apply them later through the ordinary per-column merge **is** the
reconciliation.

- **`OcptRelayUpstreamClient`** (`packages/ocpt_sync_relay`) — a slim, pure-Dart client speaking some
  of `OcptRelayServer`'s own routes against an upstream: `readChangesetsSince` and `appendChangeset`
  (carrying an optional `X-Ocpt-Enrolment-Secret` so the very first push can create the project on
  the upstream, exactly as a fresh pairing does). Snapshot routes are deliberately not spoken here —
  reconciliation never exchanges snapshots: the state a set relay's own morning snapshot covers is
  what the prep relay already held when the project was handed to it. The changeset a device seeds
  the set relay with travels upstream with the day's, and applying it changes nothing. It also
  speaks the blob routes (`putBlob`, `getBlob`, `hasBlob`, `listBlobs`), which answer an
  `OcptRelayBlobStatus` instead of throwing: `ok`, `unknownBlob` (a relay that knows blobs does not
  hold this one), `payloadTooLarge`, `quotaExceeded`, and `unsupported` — a `404` that is none of
  this relay's own errors (no `OcptSyncError` body, no `X-Ocpt-Error` header), which is how an
  older relay's router answers a route it does not have. It exchanges deletions the same way
  (`listBlobDeletions`, `applyBlobDeletions`, `deleteBlob`). Any other failure throws as before.
- **`OcptRelayReconciler.reconcileProject`** — push then pull against one `OcptRelayStore` and one
  upstream, both directions deduped by `changesetId`. Per-upstream cursors
  (`reconcile_cursors(upstream, projectId, pushCursor, pullCursor)`, a relay-local table, never
  synchronised) mean a re-run pushes and pulls nothing new in the common case; the `changesetId`
  dedup on both ends is the real safety net when a cursor is stale or absent, so reconciling twice,
  or against a cursor reset to zero, converges to the same state as reconciling once. It returns how
  many changesets were genuinely new on each side this run, careful not to double-count a changeset
  this same run both pushed and then read back as an echo of its own push. The push cursor never
  passes a changeset the upstream does not have: one a device appends here while the run is pushing
  is pushed by the next run, along with what this one pulled after it. A changeset replaced on one
  side keeps its `changesetId`, so neither version of it travels: each relay is cleaned by the
  devices that connect to it. After the changesets it
  reconciles **blob deletions**, before any blob moves, as a union by `deletionId`: each side
  applies the ones it did not know, and one it knows is never applied again, so a blob put back
  after a deletion both know travels like any other. An upstream with no deletion route is reported
  (`deletionsSupported` false) and its blobs reconcile as before, which brings back here what was
  deleted here alone. Both relays keep serving while a run goes on, so the run takes both marks
  before anything moves, and no copy lands on a side asked to delete that blob since: the upload
  carries the upstream's mark, the pulled blob is stored against the local one, and the blob is then
  deleted on the side it was to come from, which a delete that added no record would otherwise never
  reach. It then reconciles **blobs**: it lists the blob ids each side holds, then copies each
  side's missing ones across, both ways (`GET` then `PUT`; the bytes are re-hashed before a pulled
  blob is stored). A blob a side refuses (over its cap or quota) is counted as refused and left for
  the next run without stopping the others. An upstream that does not know blobs is skipped for
  blobs only — the changesets reconcile as ever — and the result says so (`blobsSupported` false).
- **The CLI** — `bin/ocpt_sync_relay.dart` gains a `reconcile` subcommand
  (`runReconcileCommand`/`parseReconcileInvite`): `--invite '<ocpt://join…>'` (the same invite string
  the sharing screen's QR carries, parsed locally since the app's own `OcptRelayInvite` is not
  reachable from this pure-Dart package) or the trio `--upstream/--project/--token`, plus `--db-path`
  (defaulting as `serve` does) and an optional `--enrolment-secret` for a project the upstream has
  never seen. It opens the local store, runs the reconciler once, and prints
  `pushed N, pulled M`, then a line for the blobs (`blobs pushed N, pulled M`, with a refused
  count when there is one, or `blobs skipped` against an older upstream).

## Owned files travel as blobs

Why the relay carries files at all, and why it stays blind to them, is ADR 0043.

The files an owned asset points at (`assets.path` relative, with `contentDigest` and
`thumbnailDigest`: every file added to a project, ADR 0039, 0045 and 0046; a document and a receipt
have no thumbnail) do not travel in a changeset: the row does, the bytes go through the transport's
blob calls (`OcptRemoteStorage.putBlob`, `getBlob`, `hasBlob`, `listBlobs`, `deleteBlob`, answering
an `OcptBlobStatus`: `ok`, `unknownBlob`, `unsupported`, `payloadTooLarge`, `quotaExceeded`,
`rejected`, `unreachable`). The blob id is the digest of the file. `OcptRelayRemoteStorage` speaks
the relay routes above, telling the `404` of a relay that knows blobs and does not hold this one
(`unknownBlob` in the body, or in `X-Ocpt-Error` for a `HEAD`) from the `404` of an older relay with
no such route (`unsupported`) — for `deleteBlob` that last answer covers a relay that carries blobs
and cannot delete them, and says nothing of the other calls; `OcptFolderRemoteStorage` keeps them in
a `blobs/` folder, checking the digest as the relay does.

Only a path of the owned shape (`ocptIsOwnedAssetPath`, `foundations.md`) is moved: a row naming
anything else is passed over, and the others travel.

`OcptAssetTransferService` (`lib/managers/sync/services/`) moves them and knows nothing of what a
file shows. `OcptSyncManager.startSyncSession` builds one beside the session and the presence
service when it is given the project file path, and stops it with them.

- **On add** — `announceAssetAdded` (called by the mode once the row is written): the thumbnail
  goes up, then the session's `pushLocalEditsNow` sends the row, then the image goes up, so that a
  device receiving the row finds its thumbnail already on the relay. `announceAssetsAdded` does the
  same for a group (the copies of a referenced-image adoption): every thumbnail, one push, every
  image.
- **On receive** — the table of assets is watched: every thumbnail whose file is missing is
  fetched. The image of every storyboard panel and floor plan underlay is fetched too, after the
  thumbnails (`ocptIsAssetFetchedAhead`). The images of the continuity photos are fetched ahead for
  the assets the mode names (`prefetchAssets`: the photos of the day's sequences; naming the same
  ones again asks for nothing) and on demand (`requestAssetImage`: opening the viewer). Two assets
  holding one picture share its digest: the second copies the file of the first.
- **When each file is asked for** (`OcptAssetFetchQueue`) — the missing files are read one reading
  at a time, one more queued behind it, and fetched four at once at most: those that failed last,
  otherwise thumbnails, then the images named or asked for, then the images fetched ahead. An
  explicit request does not wait. A file is left alone for one of these reasons:
  - *the relay does not hold it* (`unknownBlob`): tried again after 2, 5 and 15 s, then only once
    the relay is found to hold it;
  - *the relay cannot be reached or answers an error* (a proxy's 502, a busy relay's 429
    included): nothing is fetched for 2, 5, 15, 30 s then every minute, after which one file is
    tried and the rest follows if it arrives;
  - *a file cannot be written* (a full disk): the same, after 30 s, 1, 2, 5 then every 10 minutes,
    and only a written file ends it. The half-written `.part` file is removed;
  - *what the relay hands out is not the file* (a wrong digest): asked again at the next
    connection.

  A fetch that throws is planned again, and so is a reading of the files that fails.
- **What a ping asks** (`OcptAssetRelayPoll`) — a stored blob pings the relay's subscribers. When a
  file is awaited, the service then asks the relay what it holds: `hasBlob` on each when they are
  four or fewer, `listBlobs` otherwise, and only what is held is fetched. One question at a time,
  at most every 3 s, with the last ping answered; the interval doubles up to 5 minutes while the
  answers bring nothing, and goes back to 3 s when one does or a new file is wanted. A question
  that fails is asked again after a growing delay, and none is asked during a write pause.
- **On connection** — the transfers run `catchUp` each time the session reaches "in sync" after
  not being so, and again at the first in-sync status after a return to the foreground (the
  manager re-arms them, see above). One catch-up runs at a time: asked for again meanwhile, one
  more runs after it, and a file goes up once at a time whoever asks (`noteAssetAdded` and the
  catch-up share one guard by digest, which a failed upload frees for the next pass; whoever was
  waiting for an upload that could not reach the relay sends the file once more itself). The relay's
  `listBlobs` says which files it lacks, which are uploaded (thumbnails first, by any device that
  holds them), and what is wanted and missing here is fetched, a file the relay was known to lack
  waiting for the listing to hold it. A listing
  that is `unsupported` marks the relay as carrying no photos and stops every transfer until the
  next catch-up. A listing that fails runs the catch-up again after 2, 5, 15, 30 s then every
  minute.

**Documents and receipts** (`ocptIsDocumentAssetKind`) travel apart. Their author sends them
without being asked, and no other device fetches one unless its user asks (`requestAssetImage`):
neither a catch-up nor a prefetch takes them. They have a fetch queue of their own, and are sent
and fetched **one at a time** on a single lane, so that they never take the four places of the
pictures and that several files of 20 MiB never share a slow line, each then running into the
client's 5 minute limit. On that lane (`OcptPriorityLane`) a download somebody asked for goes
before the files still to be sent, the one being sent finishing first. Neither a catch-up nor
`noteAssetsAdded` holds its caller while documents go, so the pictures of a next run or group never
wait for one, and a document this device cannot write is left out of the relay poll rather than
pausing the pictures'. A blob the relay refused as too large (`413`, as an older relay does past
2 MiB) is not sent again by the same service instance, so it costs one upload per session.

What a device shows of one is an `OcptDocumentFileState`, read by
`OcptAssetTransferReader.describeDocuments` from the file, the row of `asset_blob_transfers` and
the running transfers (`OcptSyncManager.describeDocumentFiles`): on the device (with, on the device
that added it, "refused as too large"), elsewhere, downloading, not on the relay yet, unreachable,
on a relay without files, not writable on this device (a full disk, recorded as `notWritten`), or
missing when nothing can bring it. **Shared means paired**, not transferring: the transfers start
only once the first sync of a session ended, so a project with a `sync_pairings` row and no running
transfer has its files elsewhere, and asking for one answers that it cannot be reached. A missing
on-set photo is told the same way (`OcptAssetTransferEntry.isImageElsewhere`), and so is a resource
photo in its viewer.

A downloaded file is kept only if it hashes to its digest (`OcptOwnedImageStore.writeDownloaded`:
temporary name, then rename). Nothing blocks the interface and nothing is thrown: a failure is a
row of `asset_blob_transfers` (`digest`, `uploadedAt`, `lastAttemptAt`, `attempts`, `failure`),
local like the delivery cursors, out of the version payload and its digest. "Downloaded" is the
presence of the file; "uploaded" is `uploadedAt`, which a catch-up resets for a blob a relay no
longer lists, so a re-pointed project sends its files again.

`OcptAssetTransferReader` turns the files and rows of the continuity photos and the service's live
state into the `OcptAssetTransferOverview` a screen shows (`ocptAssetTransferStateOf` decides
each state, see
[`on-set.md`](on-set.md)); `OcptSyncManager.describeAssetTransfers` answers it, with "not shared"
for a project whose transfers do not run, and `assetTransferChanges` announces that it moved.

**A file that arrives is shown.** `OcptSyncManager.assetArrivals` tells the kinds of the assets
whose files were just downloaded (never a send nor a failure), at most once a second, the last
arrival of a burst included (`OcptAssetArrivalsThrottle`). The modes showing storyboard panels or
floor plan underlays read their data again (`MixinOcptModeBloc.reloadScopesForArrivedAssets`: the
shot list, the on-set mode, the schedule for its thumbnails), keeping their selection and what is
being typed.

**The photos of people, locations and elements** (`ocptIsResourcePhotoAssetKind`) are drawn by the
resources and schedule modes, which do not read anything again for them: each provides an
`OcptPhotoFilesBloc`, whose revision moves when such files arrive and has `OcptReferencedImage` ask
again which file is there. Their thumbnails are fetched ahead like every other; their images are
not, and opening one (`OcptPhotoViewerDialog`) asks for that one alone through
`requestAssetImage`, showing the thumbnail meanwhile, with a sentence saying why when the image
does not come. The viewer holds a copy of the photo, so its bloc watches it and closes the viewer
once it is removed or its person erased.

**A snapshot leaves these files out.** `OcptSnapshotService` asks the package service to skip the
files of owned assets that carry a `contentDigest`: a joining device gets the rows, then downloads
the files through its own transfer service. The portable `.ocptz` export still carries them.

### The files of erased people

Erasing a person is the one thing that deletes files, on every device and on the relay. The
erasure itself is the fact described above: what follows reads it, and there is no message of its
own. A row is **to erase** when it is deleted, its path is empty and its person is in
`person_erasures` or `local_erasures`; the three twin erasures empty its path and label and keep
its digests, which name the blobs, and a version restore keeps those digests too.

`OcptErasedFilesService.sweep` removes the files directly in the folder of each such row, whatever
their names, since an import unpacks a file there under its own name
(`OcptOwnedImageStore.removeFolderOf`: no sub-folder entered, no link followed, the folder once
empty). It runs after a project opens, after a version is restored, after the mode
deletes a person, and, while a sync session runs, on every write of the assets or erasure tables,
which covers what is received. A preview sweeps nothing. The copies of documents handed to another
application are emptied when a file was removed.

The relay's side is `OcptAssetErasurePass`, part of the transfer service. Nothing is asked of the
relay until the session is back in sync (`catchUp`, undone by `fallBehind` when the session goes
offline or errs), so that a row another device wrote meanwhile is not robbed of its blob. After its
local sweep, when the digests to delete or the shared ones moved since the last listing that
answered, it lists the relay, deletes the ones it shows and has sent again, from a file on this
device, a blob a row to keep shares that the relay lacks. It does not wait for that upload, which a
document makes in its turn among the documents. **Every catch-up then deletes
whatever its listing shows of the erased digests**: no note says it was done, so that an offline
erasure, a relay that was unreachable or too old to delete, and a device that sends the file again
before it has heard of the erasure are all answered at the next connection. Nothing is asked when
nothing erased is listed. A digest a row not to erase holds, live or deleted, is never deleted. An
upload that ends after its person was erased is followed by the deletion, and a download that ends
for a row that is gone is taken back.

What this does not reach: a device that never connects again, a project that is no longer shared, a
relay too old to delete, the version payloads and packages already written elsewhere, the files the
user picked on their own disk, and copies another application made of an opened document.

### The history a relay keeps of erased people

The log and the full copy also held their details and file names. A relay stays blind, so a device
does the work ([ADR 0047](../adr/0047-a-device-cleans-what-the-relay-keeps.md)), with the rule that
blanks parked changesets (`OcptErasureScrub.stripPayload`): a stamp is blanked, never dropped, and
the changeset keeps its place, identity and format. The transport has three calls for it
(`replaceChangeset`, `readHistoryMark`, `writeHistoryMark`), each answering `unsupported` on a relay
of an earlier release, which is then left alone. A replacement names the content it was made from
(`OcptChangesetReplacement.digestOf`, the SHA-256 of the payload), and is answered `outdated`, with
nothing written, when the log holds another one by now: a cleaning then ends with no mark and is
tried again after the retry wait. Blanking on read stops the cursor before a changeset whose
replacement did not reach the relay or was answered `outdated`, so that it is read again: a
cleaning that read the log before it arrived may write its mark afterwards. One whose blanking
raises leaves no mark and does not stop the others, and holds the cursor only while the relay is
out of reach.

- **The cleaning** (`OcptHistoryErasureService`, one per session) follows a sync run that succeeded,
  detached from it: nothing waits for it, closing a project included, it never changes the sync
  status, and a session that stops sends nothing more. When the replica records deleted people, it
  compares the relay's mark with `v1:<SHA-256 of their sorted ids>`; a mark of a later rule for the
  same people is left alone. When they differ it brings the erasure facts up to date
  (`syncErasureFacts`, and nothing is cleaned if that fails), and acts on `person_erasures` alone: a
  `local_erasures` row with no fact may be stale. It waits while any changeset is parked, reads the
  log from zero, replaces the changesets the rule changes, publishes a new full copy at
  `appliedSequence`, reads back that the relay holds that very copy, and writes the mark **last**. A
  step that fails leaves no mark. After a relay out of reach the log is not read again in the same
  session before `ocptDefaultHistoryRetryDelay`, doubled each time up to an hour. A refusal, a
  project that cannot be packaged, or a relay that keeps another copy, is not tried again for the
  same people before the next session.
  A changeset whose blanking raises is left as it is: the others are blanked and the copy is
  published, but no mark is written, and the cleaning waits as after an unreachable relay.
- **Blanking as it reads**: `pullAndApply` replaces on the relay every changeset just read, applied
  or parked, that holds data of an erased person, so that what an offline device pushes after the
  cleaning does not stay. It forgets the mark before the first replacement, so that one that does
  not go through is made up for by a cleaning. It runs before the cursor advances, and the cursor
  stops short of a changeset whose replacement did not reach the relay or was answered `outdated`,
  so that the next pull reads it again.
- **Publishing forgets the mark.** `publishSnapshot` (pairing, switching relay, the cleaning) clears
  it before and after the upload, since the publisher may not know of a deletion. A release before
  this one does not, which is a limit.
- **The copy itself** is the portable package, whose scrub runs with `secure_delete`, so that a
  rewritten version leaves no free page holding the old text, and brings each delivery cursor back
  behind the parked changesets it drops.

## Re-pointing to another relay

A device already syncing a project can be pointed at a different relay — the set relay taking over
from the prep relay for the day, or back again — without losing its token or its history.

- **`OcptRelayEnrolment`** (`lib/models/sync/ocpt_relay_enrolment.dart`) encodes
  `ocpt://relay?r=<baseUri>&e=<secret>`: a relay's own address and its instance-wide enrolment
  secret, deliberately carrying neither a project id nor a project token — unlike `OcptRelayInvite`,
  which pairs one specific project to one specific relay, this URI only ever points a device at a
  *relay*. Scanning it therefore never hands out a project's own credential.
- **`OcptSyncManager.repointProjectToRelay`** loads the project's existing pairing to recover its
  current token (an `OcptSyncFlowStatus.notPaired` answer on an unpaired project — re-pointing has no
  token to reuse),
  re-saves the pairing against the new relay with that same token, pushes this replica's own local
  edits (creating the project there when the relay has never seen it, idempotent when it has),
  publishes a snapshot so a joiner can bootstrap, and restarts the sync session against the new
  relay. `relayIdFor` keys the delivery cursor by the relay's own base URL, so re-pointing to a
  different relay starts a fresh cursor there while re-pointing back to one already talked to simply
  resumes its own.
- **The "Switch relay" screen** (`lib/ui/pages/repointing/`, `OcptRepointingBloc` +
  `OcptRepointingQrView`) is a two-state route mirroring the Share screen's own Configure→shape:
  ① scan an `ocpt://relay` QR or type the relay address and enrolment secret, which calls
  `repointProjectToRelay`; ② show the same enrolment QR so the next crew member scans it in turn.
  Reached from the sync status panel's own `Switch relay…` entry, withheld under a read-only
  preview and absent for an unpaired project, exactly like the panel's other actions.

## In-app relay hosting

Three topologies share the same relay binary: the permanent remote relay (always-on, headless,
behind a TLS reverse proxy — unchanged, still only the CLI + Docker of `packages/ocpt_sync_relay`),
the on-set relay (a laptop on a shoot, LAN only, one day), and the producer/director hub (one
durable machine that is always the rendez-vous, converging the project through its own replica, no
remote server ever). The last two are **the same "host on this machine" feature**, differing only by
one persisted flag; reaching a hosted relay from across the internet (NAT traversal, dynamic DNS,
exposing a personal machine) is out of scope — that is what the permanent Docker relay is for.

**`OcptRelayHostManager`** (`lib/managers/sync/ocpt_relay_host_manager.dart`, an `AbsWithLifeCycle`
owned by `OcptGlobalManager`) owns the lifecycle of **one** in-process `OcptRelayServer` over one
`OcptRelayStore` at a time, desktop-only in use — `startHosting` throws on
`PlatformManager.isMobile`, a programmer error the UI must never trigger. It exposes a host-state
stream seeded like `OcptSyncSession.status` (`stopped` / `starting` /
`online(lanBaseUri, enrolmentSecret)` / `failed`). `startHosting`, in order:

1. Reads the project's existing relay-side id through `OcptSyncManager.loadPairedProjectId` (an
   already-paired project keeps it; a never-paired one — the hub topology, with no remote relay ever
   involved — gets a freshly minted one).
2. Mints once, then reuses, that project's own stable hosting enrolment secret through
   `OcptSecretsManager`, so the enrolment QR stays the same across restarts.
3. Opens an `OcptRelayStore` at `<projectFilePath>.relay.sqlite` — beside the project file, kept in
   place after `stopHosting` so the hub case restarts without losing what was already relayed — and
   serves an `OcptRelayServer` on a **fixed** default port (`ocptDefaultInAppHostingPort`,
   overridable from the panel's own port field) — fixed rather than ephemeral so a restart keeps the
   same advertised address and a peer already holding an invite is not stranded on a port the OS
   picked afresh.
4. **Self-seeds**: points the project at `http://localhost:<port>` — `repointProjectToRelay` for an
   already-paired project, `pairProjectToRelay` for a never-paired one — so the host becomes the
   relay's own first replica, pushing its edits in, publishing a snapshot, and starting the sync
   session, which is also what starts presence.
5. Computes the advertised `lanBaseUri` from the first non-loopback IPv4 the interface ranking
   (`rankLanAddresses`, which pushes VPN/virtual adapters last) offers — the panel's dropdown lets a
   person pick another, which a change of port keeps — falling back to loopback, with a logged
   warning, when none exists.

A failure at any step tears down whatever was already opened and reports `OcptRelayHostFailed`
rather than throwing — a bring-up failure is a state to render, exactly like `OcptSyncStatus`.
`reconcileWithUpstream(OcptRelayInvite)` runs `OcptRelayReconciler` and `OcptRelayUpstreamClient`
against the **live** store — never a second handle on the same `.relay.sqlite` file while the server
holds it — returning an `OcptReconcileOutcome` (`OcptReconcileSucceeded(pushed, pulled,
deletionsSkipped)` or `OcptReconcileFailed(message)`), never throwing across the UI boundary.
`deletionsSkipped` is true for an upstream too old to delete files, which the panel says under the
counts, as the command line does.

**Auto-restart.** A local, per-device, never-synchronised "host on launch" flag
(`OcptPropertiesManager.loadHostOnLaunch`/`setHostOnLaunch`, keyed by the project's relay-side id)
drives `maybeAutoStartHosting`, which the workspace bloc runs on project open. When it **freshly**
brings hosting up, its own self-seed has already started the sync session (and presence) against the
hosted relay, so the workspace bloc skips the ordinary paired-session start rather than starting a
second one over the same project. `maybeAutoStartHosting` is **idempotent**: called again for a
project it is already hosting — as navigating back to it does, the workspace bloc being rebuilt each
time — it does nothing, since restarting would rebind the socket and drop connected peers.

Hosting (the relay) is therefore owned by `OcptRelayHostManager` across every navigation and is
**not** torn down by the workspace bloc's `disposeLifeCycle`; it stops through the hosting panel's
switch, a different project being hosted, or app shutdown. The **sync session is different**: it is
tied to the project's own database, not to hosting, so `disposeLifeCycle` always stops it — the bloc
is disposed only when the project is closed (going back to the home screen), which closes that
database, and a session left running against a closed database only throws on its next push. Because
an already-hosted project reopened this way self-seeds no new session (hosting was already up), the
workspace bloc detects "not freshly hosted" and lets the ordinary paired start seed a session against
the local relay the project stays paired to — so sync resumes on re-entry while the relay never
dropped a peer.

**The hosting panel** (`OcptHostingPanel` over a sibling `OcptHostingBloc`,
`lib/ui/pages/sharing/widgets/ocpt_hosting_panel.dart`) is the Share screen's "Host on this
machine" segment — desktop-only and withheld under a read-only preview, like every other write
affordance. It always shows a Hosting switch and a "Re-host this project on launch" checkbox; once
online it also shows an advertised-address dropdown (`OcptRelayHostManager.availableLanAddresses`,
re-detecting a network switch on a fresh screen entry, since the socket already binds every
interface) and a port field re-binding the socket through `startHosting`'s own `port` parameter, a
`SegmentedButton` choosing between the join invite (a device with no local copy of the project) and
the enrolment (a device that already has it, re-pointing here) — the one QR each currently selects
(the reusable `OcptQrCode` widget, `lib/ui/widgets/ocpt_qr_code.dart`, which the repointing screen's
own QR state also draws through, both now drawn at a larger, easier-to-scan size) — the
connected-peers list (reading `OcptSyncManager.presenceRoster`/`presenceRosterStream` — no host-side
presence code of its own, just the same roster the workspace toolbar already shows — each peer a
`ocptPresenceColor` dot and a `platform · id fragment` label, never a name), and a "Reconcile
upstream…" action: paste or scan an upstream `ocpt://join` invite, run the reconciler, show
`pushed N, pulled M`.

## Sharing, joining, and what the user sees

Sync is invisible when it works; the visible surface is deliberately small.

- **Pairing (the Share screen, `lib/ui/pages/sharing/`)** — reached from a project card's `⋮`
  menu, one full-screen route. On desktop its body opens with a `SegmentedButton` splitting it into
  "Remote relay" and "Host on this machine" (see below); mobile stays single-mode. "Remote
  relay" is two states. ① *Configure* takes the relay address and the enrolment secret and calls
  `OcptSyncManager.pairProjectToRelay`, which mints the token, saves the pairing, pushes the
  project's changesets (creating it on the relay), publishes a snapshot so a joiner can bootstrap,
  and starts the session (a relay that refuses or cannot be reached comes back as an
  `OcptSyncFlowStatus` of `rejected` or `unreachable`, which the bloc turns into its `pairingFailed`
  flag). ② *Invite* then shows the QR the crew scans, the relay address, the masked
  token, a **copy-the-invite-link** button, and a *stop sharing* that goes through
  `OcptConfirmDialog` into `unpairProject`. A project hosted on this machine is paired with
  `localhost`, which no other device reaches: its ② *Invite* shows a card sending the crew to
  "Host on this machine" in place of the QR and the link, and the screen opens on that segment.
- **Joining (the Join screen, `lib/ui/pages/joining/`)** — reached from the Home toolbar,
  carrying no open-project guard since joining is how a project comes to exist locally. A camera scan
  on a tablet (`OcptBarcodeScanner`, instantiated only on mobile) or a pasted **invite link** on desktop
  both resolve to one `OcptRelayInvite`
  (`ocpt://join?r=…&p=…&t=…`); `joinFromRelay` fetches the snapshot into a fresh `.ocpt` (a native
  save location on desktop, the app documents directory on mobile), saves the pairing and opens the
  project. The place the new project is about to land at is marked as joined in the device's
  settings, under the invite's project id, before anything is written there, so that a join cut
  short leaves no unmarked file; the screenplay ids are added once unpacked, and no address outside
  its own asset's folder is ever followed in it (ADR 0046, `foundations.md`). Every failure removes
  the files the join wrote, and only those, a folder that was already there staying, and then the
  mark, which is kept when the project file could not be deleted; a mark that cannot be written
  gives `joinNotRecorded`. An empty relay (`OcptSyncFlowStatus.emptyRelay`), a refusal, an
  unreachable relay or a snapshot that cannot be trusted (`OcptSyncFlowStatus.snapshotFailed`: a
  digest mismatch, an unreadable package, not exactly one pairing row of the invite's project id, a
  failure while pairing) each end in an `OcptJoinFailure` the status overlay words.
  The overlay never closes on a failure: it names the cause and what to do, and offers `Close` and
  `Try again` (the same invite). Only `unreachable` is retried by the bloc itself, after 2, 5 and 10
  seconds (`OcptJoiningBloc.defaultRetryDelays`) and at once when the app returns to the foreground
  after having been in the background (`AppLifeCycleManager`, ACT's), with the downloading step
  staying shown as "Trying again…"; a refusal, an empty relay or an unreadable snapshot would answer
  the same, so they are not. A text that is not an invite at all keeps the short notice, and a scan
  its red frame.

  The snapshot is unpacked with `numberIfTaken`: a folder already holding the project's name is no
  refusal, the project lands in the first free numbered one (`Name (2)`). When the taken folder holds
  the very same project (the relay-side project id of its `.ocpt`'s `sync_pairings` row, read
  read-only, equals the snapshot's), the fresh copy is dropped and `joinFromRelay` answers
  `OcptSyncFlowStatus.alreadyHere` with the existing file: a device never holds two copies of one
  project. The overlay then offers `Open` (`OcptSyncManager.pairExistingProject` saves the invite's
  pairing into the existing file, then the project opens) and `Replace with a fresh copy`, whose
  `OcptConfirmDialog` the page opens before `OcptProjectsManager.deleteProjectCopy` removes the
  existing copy and the join runs again: its whole folder on a phone, where a join or an import
  made it for the project alone, but only its files and its photos' folders when it lies in the
  app's own documents directory itself, beside the other projects of the device; and only the
  `.ocpt` and its SQLite files on a desktop, where the person chose that folder and may keep their
  own files in it (the folder goes too once empty).
  `OcptRelayInvite.parse` and `OcptRelayEnrolment.parse` read a pasted or scanned string the same
  way, answering a status and a value rather than
  throwing.
- **The status indicator** (`lib/ui/pages/workspace/widgets/ocpt_sync_status_indicator.dart`) sits in
  the shared workspace status bar, so every mode gets it at once. It seeds from
  `OcptSyncManager.syncStatus` and rebuilds on `OcptSyncManager.syncStatusChanges` — **not** the
  running session's own status stream: the workspace builds the indicator before the paired
  project it opens has started a session, so a per-session stream would be null at build time and
  the badge would never learn the session arrived. `syncStatusChanges` is the one stream that
  outlives every session (`startSyncSession` pipes the session's status onto it,
  `stopSyncSession` closes it with a null), so the badge appears the moment syncing begins and
  hides when it ends. It is absent for an unpaired project; a tap opens a panel to sync now, show
  the invite QR, re-pair, or `Switch relay…` (opening the repointing screen above,
  `OcptRoute.repointing`). Under a read-only version preview its actions are withheld.
- **The presence indicator** (`lib/ui/pages/workspace/widgets/ocpt_presence_indicator.dart`) sits in
  the top toolbar instead — an overlapping avatar cluster naming every replica with the project open,
  and a `MenuAnchor` popover (the sync indicator's own mechanism) detailing each one's platform, a
  short id fragment and its current mode. Identity is automatic, since there are no accounts (ADR 0009
  §6): a colour derived from the `deviceId`, a `platform · fragment` label, self ringed in the accent
  and sorted first. It listens to `OcptSyncManager.presenceRosterChanges` (the lifecycle-spanning
  stream, like the sync indicator's `syncStatusChanges`, for the same build-order reason). It is
  absent for an unpaired project, exactly as the sync indicator is, and holds no write action, so a
  read-only preview withholds nothing.

ACT's `act_barcode` draws the QR and reads it. `OcptQrCode` draws black modules at the low error
correction level. Both scan screens go through `OcptBarcodeScanner`
(`lib/ui/widgets/ocpt_barcode_scanner.dart`), which hands each screen the raw text of what the camera
reads, whatever its format, and holds the scanner's messages in one place. The camera permission is
asked through `act_permissions_manager`'s `PermissionsManager` as soon as the scanner is shown: a
refusal shows a message and a button asking again, and once the system no longer asks, that button
opens the application's settings instead. `OcptBarcodeScanner` asks before it builds ACT's
`BarcodeScannerWidget`, which would open the settings by itself, with no tap, on a camera already
refused for good. Each screen keeps its own rule for repeated reads: joining
reports a code that differs from the last one, repointing one code per mounted scanner card.
