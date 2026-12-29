<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# Development guide for AI agents

This file gives any agent session or subagent working in this repository what it must know
whatever it is doing: what the project is, where the development plan stands, the architectural
rules that hold everywhere, and every norm the code, commits and workflow must follow. Read it
entirely before writing anything. The architecture is described area by area in
`docs/architecture/`, and reading the file covering the code you are about to change is part of
the job, not optional background.

`CLAUDE.md` is a symlink to this file, so Claude Code and any agent that looks for `AGENTS.md`
read the same guide. Edit `AGENTS.md`; never replace the symlink with a copy.

## Project overview

Open Cine Prod Tools is an **open-source suite of film-production tools** (Apache-2.0,
github.com/borlnov/open_cine_prod_tools). The MVP is a **Fountain screenplay editor**; the
découpage technique (shot lists), the scenario coverage per shot, the resources catalogue (the
people, the cast, the locations and the physical elements), the script breakdown (*dépouillement*),
the casting candidates, the shooting schedule with its call sheets, the on-set mode (the takes, the
recording devices, the continuity and the script supervisor's report), the budget, the storyboard
and the production mode (the milestones and the tasks) ship alongside it; what comes next is in the
roadmap issues (see "Development plan & status").

- Target platforms: **Linux + Windows first**, then macOS, Android, iOS. macOS is built and
  released by the CI (see `docs/architecture/foundations.md`) but has never been run on a Mac —
  there is none available to this project, so nothing about it can be verified here beyond what
  the CI checks structurally. Say so rather than implying it works.
- Storage: **local only** for now — one SQLite file per project (`.ocpt`, via drift), with the
  Fountain text as the source of truth plus a stable-UUID scene index. **One project holds one or
  several episodes** (a series is one file, ADR 0019): a screenplay row *is* an episode, the modes
  read the one the workspace selects, and the schedule reads them all. Sharing and collaboration
  ship through an offline-first replica synced by a self-hostable, domain-blind relay server — see
  `docs/adr/0009`, `docs/adr/0010` and `docs/architecture/sync.md`. Google Drive was evaluated and
  rejected as a transport.
- Every document must stay exportable to human-readable formats (PDF, `.fountain`, and open
  docx/xlsx equivalents later).
- UI languages: English (`en_GB`, main) and French.

### Validated UI design (do not deviate without asking the maintainer)

- Theme follows the system, **through the ACT themes manager** (`ActThemesManager`). Density,
  shapes and the UI type scale live once in `lib/constants/ocpt_theme.dart`'s component themes
  (card, buttons, icon buttons, inputs, menus, divider, scrollbar, tooltip) and its dense
  `TextTheme`, not in each widget — a new screen inherits the studio look for free and must not
  redeclare its own radius, padding or font size where a component theme already says it.
- Visual style: "creative studio" (DaVinci Resolve / Frame.io spirit) — near-black neutral
  surfaces, one vivid blue-violet accent (`0xFF6C5CE7`), calm in light mode.
- Workspace: a persistent shell (top toolbar, resizable side docks, status bar) around whichever
  production mode is active, chosen through a bottom mode switcher (Resolve's page bar is the
  reference) — see `docs/architecture/foundations.md`.
- Home: grid of project cards (poster-ready, each tinted from a small per-project palette), New /
  Open actions on top.
- Screenplay mode: centered text zone, collapsible scene-list side panel (left), discreet toolbar.
  Default mode: styled block editor (super_editor) with the real screenplay layout. Alternate
  mode: raw Fountain text with a side-by-side paper-simulated preview (white page even in dark
  theme). Courier Prime everywhere (source, preview, PDF).
- **On a phone (`ocptIsPhoneWidth`), the panels stay the desktop's own; only what holds them
  changes.** No view is written for the phone alone. A left panel used to navigate closes when an
  entry is picked, and a mode whose centre is empty until something is chosen opens on it
  (`isLeftPanelFirst`). A new popover with content of its own, or a list to pick from, is a bottom
  sheet there; a short menu, a dropdown, a confirmation and a one-field prompt stay as they are. A
  control that does nothing there is withheld, and the user guide says what is missing. The system
  back closes one level at a time before leaving the project. **Every new view is looked at 390 px
  wide before it is delivered**, and nothing in it may overflow.
- **An irreversible action is always confirmed by a dialog**, never by an inline yes/no: deleting a
  record, removing a breakdown tag, replacing the screenplay with an imported file all go through
  `OcptConfirmDialog` (`lib/ui/widgets/`), which the *page or mode* opens — a widget only ever asks
  (a nullable `on…Requested` callback), it never carries the question itself. The caller owns every
  word of it and `isDestructive`. A new action that cannot be undone reuses this dialog; a second
  confirmation widget must not appear. The standing exception has two holders: the `Versions`
  dock panel, whose `Delete`/`Restore`/`Rename` are answered **inside the card they belong to**,
  and the project dictionary dialog's per-word removal, answered **inside the row it belongs
  to** — in both, a list of rows has no other way to say *which* one is being talked about.
- **Before creating any new view/screen, ask the maintainer design questions first** (layout,
  style, references). The maintainer shapes the UI directly.

## Development plan & status

Everything that has shipped is recorded by the code itself, by `docs/architecture/` and by
`docs/adr/`; what is still ahead lives in GitHub issues, not in this file. The MVP (Fountain
editor, shot list, resources, breakdown, schedule, their exports, project versions, the sync-ready
data model, the portable project package, the desktop packaging) is done;
the budget mode has shipped whole (the quote against the CNC nomenclature, the cash journal it is
measured against, the financing plan and catering pass that say what pays for it, the revenue
sharing that splits what the film earns, and its four documents, `docs/architecture/budget.md`);
so has the shot list's board and floor plans (ordered storyboard panels with their annotations, a
floor plan per Resources set across its three scopes, and their two documents,
`docs/architecture/shot-list.md`); and the on-set mode (the shot being shot, its takes, the
recording devices and cards, the continuity notes and photos, the script supervisor's report,
`docs/architecture/on-set.md`); and the production mode (the milestones, the tasks and who takes
them on, on a timeline and a board, and their two documents, `docs/architecture/production.md`).

**The roadmap is the open issues labelled `roadmap`** (`gh issue list --label roadmap`). The
maintainer sets their order: `priority: next` marks the one to work on next, `priority: soon` the
ones after it, and a roadmap issue with neither is not scheduled yet — ask rather than pick one. A
pull request closes the issue it delivers, so the list never needs editing by hand. An issue says
*what*; how to build it belongs in a plan (see "Ways of working").

Earlier steps, once numbered `0` through `29k`, are in `git log`; the numbers are referenced by
no file any more.

## Ways of working

- The maintainer communicates in French; **all code, comments, commits, branches and GitHub
  content are in English**. A plan is the one exception (see below).
- Work happens on an issue-named branch (`<issue-number>-<slug>`, or `release-x.y.z` for a release),
  merged into `main` through a pull request.
- A session that needs a checkout of its own puts it under `worktrees/`
  (`git worktree add worktrees/<name> -b <branch>`), never in the `.claude/worktrees/` directory
  Claude Code's own worktree feature defaults to: create it with git first, then enter it by path.
  A fresh worktree is not usable until the bring-up in `worktrees/README.md` has run.
- A plan is **written in French and never committed**: `docs/plans/` is git-ignored. It describes
  work not yet done, and once that work ships and its outcome is folded into `docs/architecture/`,
  the plan is deleted — the code, that directory and the ADRs are the record from then on, in
  English. An ignored plan does not follow a checkout: a fresh `worktrees/<name>` does not contain
  it, so a delegated agent has to be given its absolute path.
- Model tiers: the orchestrating (main) session — the one that discusses, plans, tests, debugs
  and reviews — runs on **Opus 4.8** (not Opus 5, which is weaker here; delete this parenthesis
  once a newer Opus supersedes 4.8). It is the **default planner**; implementation is delegated to
  **Sonnet 5** agents; **Fable** is reserved for planning a piece of work that spans several modes
  or crosses an architecture/ADR boundary. This matches cost to effort: Opus reasons and reviews,
  Sonnet executes, Fable plans the heavy work.
- Sizeable work: plan first — Opus by default, or **delegated to a Fable planning subagent**
  (launched on Fable, its plan returning for review) when the criterion above is met; Opus
  **proposes that escalation to the maintainer rather than taking it silently**. The plan is told
  to the maintainer in a few sentences (what will change, what they will be able to test), then
  implementation is delegated to Sonnet as above, orchestrated and reviewed by the main session.
  User checkpoints between milestones.
- **The maintainer reads neither the code nor the plans: they test the result.** What they decide
  is settled by the questions put to them in the conversation (layout, behaviour, edge cases),
  whose answers are their approval; no design note or plan is handed to them to read. Every
  review of the code is an independent agent's (RG26), and each checkpoint hands them what
  changed that they can see and a list of things to try.
- The Superpowers plugin is enabled for this project. Its skills are followed where this file
  says nothing, and this file wins where they differ: its design-approval and plan-review steps
  are the questions of the bullet above, its specs and plans go to `docs/plans/` in French and are
  never committed (not `docs/superpowers/`), its worktrees go under `worktrees/`, and its
  implementers and reviewers run on the model tiers above.
- **A change the user can see carries its help and its guide.** A feature added, changed or removed
  in a production mode, or its look changed, updates in the same pull request: the help pages of
  that mode (`ocpt_<mode>_help_pages.dart` and their drawings, in both languages), whose every
  sentence and drawing must stay true of the screen, and that mode's page of the user guide in both
  languages (`docs-site/docs/modes/` and
  `docs-site/i18n/fr/docusaurus-plugin-content-docs/current/modes/`), its screenshots included.
- One commit per logical change. Never reference the plan, steps, or these instructions in
  code or commit messages (issue numbers are allowed in commits/PRs).
- Dependencies never reference their dependents.

## Toolchain

The Flutter SDK (3.47.9, the version pinned by `actlibs/tool/.flutter_version`) lives in the
devcontainer; the developer's host has **no usable one**. An agent session normally starts
**inside that container already** — cwd `/workspaces/open_cine_prod_tools`, `flutter` on the
`PATH`, and no `docker` binary at all — so run `flutter analyze`, `flutter test`,
`flutter build linux --debug`, `dart run …` and `reuse lint` directly, from the repo root. There is
no container to start, and starting one is not possible from there. Check with `flutter --version`
if in doubt: only a session running on the host itself needs the wrapper, which is what the
verification gates below assume otherwise.

```bash
cd .devcontainer && docker compose run --rm dev bash -lc 'cd /workspaces/open_cine_prod_tools && <command>'
```

Git commands run from the repo root, in the container like everything else. The container carries
no SSH key, so `origin`'s `git@github.com:` URL cannot authenticate: push over HTTPS with the `gh`
credentials the named volume persists, and use `gh` itself for everything else on GitHub (pull
requests, issues, the API).

```bash
git -c credential.helper='!gh auth git-credential' \
  push https://github.com/borlnov/open_cine_prod_tools.git <branch>
```

`git fetch` cannot run against `origin` there either, so a branch pushed that way has no
remote-tracking ref until the developer fetches it from their host.

The devcontainer persists the pub cache and Claude config in named volumes; X11 is forwarded so
`flutter run -d linux` can open a window.

Screenshots of the running app come from `tool/screenshot-app.sh`, which starts it on a private
Xvfb display and exposes `shot` / `click` / `type` / `key` / `scroll` between invocations. Capture
through that script rather than launching the app by hand: the container advertises the developer's
WSLg compositor, GTK prefers Wayland when it sees one, and the window opens on their desktop
instead of off screen - and the home screen lists recent projects by full path, which the script's
isolated `HOME` keeps out of the images. Run it with no arguments for the command list.

## Architecture

The app is built 100% on the **ACT Flutter packages** (git submodule `actlibs/`, consumed as plain
`path: actlibs/<pkg>` dependencies), stores one SQLite file per project through drift, and puts
every production mode inside one workspace shell.

**The detail lives in `docs/architecture/`, one file per area, and it is not optional reading:**
before changing code, read the file covering it — most of what is written there is a decision
already made and argued, and re-deciding it in code is how two parts of the app come to disagree.
`docs/adr/` is the other half of that record: an ADR argues *why* a structural choice was made, a
file in `docs/architecture/` says what the code does because of it.

| Read this | Before touching |
| --- | --- |
| [`foundations.md`](docs/architecture/foundations.md) | the managers, the routing, the BLoC pattern and the mode and view blocs (`lib/ui/pages/workspace/blocs/`), the workspace shell, the theme, the packaging, the drift schema, the project versions, the sync-ready data model, the binary assets, the spell-check manager, the project dictionary, the read-only preview, the portable project package, opening a project file from another build |
| [`screenplay.md`](docs/architecture/screenplay.md) | `packages/fountain_kit/`, `packages/spell_kit/`, `lib/ui/pages/editor/` |
| [`exports.md`](docs/architecture/exports.md) | `lib/managers/export/`, the export panel |
| [`resources.md`](docs/architecture/resources.md) | `lib/ui/pages/workspace/modes/resources/` |
| [`breakdown.md`](docs/architecture/breakdown.md) | `lib/ui/pages/workspace/modes/breakdown/` |
| [`shot-list.md`](docs/architecture/shot-list.md) | `lib/ui/pages/workspace/modes/shot_list/`, `lib/models/rules/ocpt_floor_plan_*.dart`, `lib/models/rules/ocpt_storyboard_*.dart` |
| [`schedule.md`](docs/architecture/schedule.md) | `lib/ui/pages/workspace/modes/schedule/` |
| [`on-set.md`](docs/architecture/on-set.md) | `lib/ui/pages/workspace/modes/on_set/`, `lib/models/rules/ocpt_on_set_*.dart`, `lib/models/rules/ocpt_script_report*.dart`, `lib/models/rules/ocpt_take_*.dart`, `lib/models/rules/ocpt_media_*.dart`, `lib/managers/projects/services/ocpt_on_set_*.dart`, `lib/managers/projects/services/ocpt_take_*.dart` |
| [`budget.md`](docs/architecture/budget.md) | `lib/ui/pages/workspace/modes/budget/`, `lib/models/rules/ocpt_budget_*.dart` |
| [`production.md`](docs/architecture/production.md) | `lib/ui/pages/workspace/modes/production/`, `lib/models/rules/ocpt_production_*.dart`, `lib/managers/projects/services/ocpt_production_service.dart`, `lib/managers/export/mixin_ocpt_production_exports.dart` |
| [`sync.md`](docs/architecture/sync.md) | `packages/ocpt_sync_protocol/`, `packages/ocpt_sync_relay/`, `lib/managers/sync/`, `lib/ui/pages/sharing/`, `lib/ui/pages/joining/`, the sync status indicator |

What follows is the short list of rules that hold **everywhere**, and that a file in
`docs/architecture/` only ever refines:

- **Never use `Navigator` directly.** All navigation, including closing a dialog and returning its
  result, goes through `globalGetIt().get<OcptRouterManager>()`.
- Managers are `AbsWithLifeCycle` classes owned by `OcptGlobalManager extends AbsUiGlobalManager`,
  registered with builder factories (`dependsOn` ordering) and resolved via `globalGetIt()`.
- BLoC: the ACT pattern (`BlocForMixin`, `BlocStateForMixin`, sealed events registered with
  `registerMixinEvents()` / `on<>`), pages split UI/bloc/state/event files. A page owns one bloc; a
  **production mode owns a mode bloc and one bloc per view** (ADR 0034; all eight modes are
  split: the shot list, the schedule, the on-set mode, the resources, the breakdown, the budget, the
  screenplay editor and the production mode). A *view* is a
  surface with its own selection or its own writes: a central view, a dock tab, a group of the
  inspector, the export panel, a function that cuts across views; a rendering of the same data with
  neither has no bloc. The mode bloc holds the mode's data, its shared selection, its chrome and
  the two project mixins (`MixinOcptModeBloc`); a view bloc (`AbsOcptViewBloc`) takes it as a
  constructor dependency, reads its state, reacts to its `reloadEpoch`/`selectionEpoch`, writes
  through a service then `await modeBloc.reload(…)`, and registers a flusher for what it holds in a
  debounce. A view bloc never references a sibling and the mode bloc never references a view bloc.
  The workspace shell is a stateless slot widget and knows nothing about a mode's content. The
  recipe and the rules are in `docs/architecture/foundations.md`.
- **No service ever deletes a synchronised row** (ADR 0010): every synchronised table carries
  `isDeleted`, a "delete" is an update to it, and every read filters tombstones back out. The
  local tables — `project_versions`, `local_erasures`, `sync_relay_cursors`, `sync_pairings`,
  `sync_parked_changesets`, `sync_device_knowledge`, `sync_quiet_ticks`, `fold_typists`,
  `screenplay_sync_heads`, `screenplay_text_checkpoints` and `asset_blob_transfers` — are the only
  exceptions, and `screenplay_snapshots`, local to the device, which prunes by marking a row.
- Ordering is `sortKey`, a fractional index (`lib/models/rules/ocpt_fractional_key.dart`), so a move
  writes exactly one row. On a table that has a `sortKey`, the legacy `position` column is never
  renumbered and nothing reads it. `scenes.position` is the exception: it is the scene's index in the
  screenplay, rewritten at every index and sorted on by several services.
- A schema number is allocated **at merge time, not at branch time** (ADR 0007), and a new
  synchronised table holding what the user edits has to reach `OcptProjectVersionCodec`'s payload,
  its `contentDigest` and its `OcptProjectVersionsRestoreOps.applyPayload` together (its
  `hydratePreview` sits in the same file). A table recording history or sync state — a local one, or
  a synchronised one such as `screenplay_revisions`, `sync_conflicts`,
  `sync_conflict_decisions`, `sync_devices`, `person_erasures`, `scene_folds` and
  `dismissed_alerts` — stays out of the payload, since a restore would otherwise tombstone rows
  other replicas need (ADR 0036, 0038); so do `active_shots`, the shot being shot on each day,
  whose restore would move the screen of the whole crew, and `project_names`, the name a person
  gave the project, which says which project this is and not what it holds, so that restoring an
  old version never renames it for the whole team;
  say why beside it. A column that is derived from the replica's own state (`scenes.charStart`,
  `scenes.charEnd`) or is the replica's working copy of what it exchanges
  otherwise (`screenplays.fountainText`, whose revisions travel instead) is local to it and is
  named in `ocptSynchronisedLocalColumns`: never stamped, never pushed.
- **An irreversible action is always confirmed by `OcptConfirmDialog`**, opened by the page or the
  mode: a widget only ever asks, through a nullable `on…Requested` callback.
- Under a **read-only preview**, an affordance that writes is **withheld, not disabled** — widgets
  express it as a null callback, composite panels take an `isReadOnly` flag.
- **No manager or service ever sees a `Tr`**: a mode resolves every word and hands it in as a
  labels object or as plain strings. Every user-visible string in the UI goes through
  `Tr.of(context)`. Two files under `lib/managers/` break it on purpose: `ocpt_routes_helper.dart`
  reads the app title for the licenses page, and `ocpt_global_manager.dart` hands the locales
  manager `Tr.delegate.supportedLocales`.
- Every export is reached from the toolbar's own `Export` control and writes through a native save
  dialog — no export ever writes to a default location silently.
- Layering: `packages/fountain_kit` stays free of Flutter imports, a `lib/models/` file may not
  import the manager layer, and a pure rule both layers read belongs in `lib/models/rules/`.
- **Before reaching for a pub.dev package, look in `actlibs/` first.** The app is built on the ACT
  packages, and several needs are already met there — secure storage is
  `act_local_storage_manager`'s `AbstractSecretsManager`, not `flutter_secure_storage` used
  directly. A new pub.dev dependency is the fallback, taken only once no ACT package covers the need.
  When one nearly does but falls short, that is a gap to raise for the submodule (a separate change
  against `actlibs/`, never an edit in place here), not a reason to add the pub.dev package beside it.
  The one exception is a build failure: when an ACT package's transitive dependencies do not compile
  on a platform this app ships (a stale plugin failing the Android or Windows build, say), a
  maintained pub.dev package is used and the ACT gap is raised separately — an unbuildable dependency
  is not a preference to honour. Check the CI build matrix, not just `pub get`, before trusting one.
- A photo or a signed document is **never embedded** in the `.ocpt` (ADR 0013): every file added
  to a project is **copied beside it** and owned by the app, under `assets/<assetId>/` (ADR 0039,
  0045, 0046). Only a row written before that still holds a path to a file of the user's, which is
  never written, moved or deleted. A missing file is a normal state, not an error.
- Generated code (everything under `lib/generated/`, drift's `.g.dart` included) is git-ignored and
  regenerated by CI; never edit it, and never edit the `actlibs/` submodule in place: moving its
  pinned revision is the only change this repository makes to it.

## Coding standards

Follow the public ACT coding standards (read them when in doubt), starting from
[how they combine](https://github.com/All-Circuits-Technologies/ACT-Contributing/blob/master/software/coding-standards.md):

- [Global standards](https://github.com/All-Circuits-Technologies/ACT-Contributing/blob/master/software/coding-standards-global.md)
  (`RG` rules), for every change.
- [Flutter standards](https://github.com/All-Circuits-Technologies/ACT-Contributing/blob/master/software/coding-standards-flutter.md)
  (`RD` and `RFL` rules), for Dart and Flutter code.

A project rule overrides these. The overrides this project has made:

- **RG1, RG2, RG3:** they bind the Dart and the shell scripts. In Dart, `import`, `export` and
  `part` lines, a URL alone in a comment, a doc `{@template}` line and the Fountain text of the demo
  screenplay in `test/seed_demo_project_data.dart` may run past 100 characters, since none of them
  can be broken; `test/line_length_test.dart` reads Dart only and fails on any other. Dart is
  indented with 2 spaces, which `dart format` imposes and the Flutter standard's own examples
  follow, and shell scripts with 4. Every other format follows its own: the CI, Docker and config
  files (a few lines run long), YAML, JSON and TypeScript at 2 spaces, the ARB files (one key per
  line, `intl_en_GB.arb` past 1000 lines), Markdown (`.markdownlint.yaml`), the licence texts and
  the `flutter create` platform scaffolding.
- **RG8:** a `release-x.y.z` branch carries no issue number.
- **RG26:** the project has one maintainer, so a change is reviewed through an independent agent
  review and the maintainer's own testing rather than a second human reviewer.
- **RD1:** a package keeps its own prefix (`Fountain` for `fountain_kit`, `Spell` and `Hunspell` for
  `spell_kit`, `Script`, `Celtx` and `Fdx` for `script_import_kit`, `Ocpt` for `ocpt_sync_*`), and a
  test double or a guard's helper class shared between test files has none.
- **RD2:** a test imports another test file with a relative path (its neighbour, or a helper at the
  root of `test/` through `../`), since `test/` has no `package:` URI.
- **RD3:** the app itself has no barrel file and no `src/` folder, since nothing imports it. The
  packages under `packages/` do follow the rule.
- **RD4, RD7:** the private working classes of an algorithm in `lib/models/` (the scenario coverage
  and script sides layouts, the breakdown suggestions, the budget match, the three-way merge) are
  neither `Equatable` nor given a `toString`: they are built, read and dropped inside one function,
  and never compared or printed.
- **RD8, RD11:** the project services answer an `OcptDatabaseStatus` result, and
  `OcptProjectsManager` does for its project reads and writes, while its project, preview and move
  operations and `restoreProjectVersion` answer a status of their own (`OcptProjectStatus`,
  `OcptProjectPreviewStatus`, `OcptProjectMoveStatus`, `OcptProjectRestoreStatus`). A failure still
  throws where a transaction must roll back (`OcptRowStampService` and the `stamps` participants,
  the static `Ops` and `Rows`, the private abort exceptions), and a method keeps its own status
  where it has one (`permanentServiceExceptions`: `restoreVersion`, the package read and write, the
  merge). What stays outside that boundary raises, and is settled by a `try` of the caller where
  there is one (`OcptSyncSession`, the workspace and project settings blocs, the export blocs),
  and by nothing otherwise: the sync services (`OcptChangesetService`'s reads and cursor writes,
  `OcptPairingService`, `OcptSyncManager`'s relay pairing and `loadPairedProjectId`,
  `OcptSnapshotService`'s file I/O), whose callers include the sharing bloc's invite read and the
  hosting bloc; the directory methods of `OcptProjectsManager` (`dart:io`, `path_provider`), which
  the home and joining blocs call bare; `launchUrl` in the about section; the PDF services'
  `generate`, which the export blocs catch; and the relay store (`sqlite3`) and upstream client.
  `script_import_kit`, `ocpt_sync_protocol` and `ocpt_sync_relay` signal a
  malformed document with a typed exception, which the app converts to a `Result` at its boundary:
  these packages depend on no ACT package, so that each is usable without the submodule.
- **RD14:** `OcptPresenceService.roster` stays a getter over a hand-written controller, since it is
  derived on every read (a heartbeat changes it without any emission) and a keeper's value would go
  stale.
- **RD18:** a doc block repeated fewer than five times may stay where it is in `lib/`, since a
  short sentence reads better in place than behind a template name; a test file carries its own
  doubles by design, so a block repeats there as often as the doubles do.
- **RD22:** a `<feature>_test_doubles.dart` beside the test files, and the files holding a guard's
  helpers (`test/service_result_rules.dart`, `test/service_result_answer_rules.dart`,
  `test/ocpt_result_expectations.dart`), may hold several public types. A sealed family shares a
  file, which Dart requires, as do a manager and its builder, and an extension may sit beside the
  enum it extends.
- **RD25:** a Flutter `State`, a test double and a guard's helper class may initialize their fields
  at declaration, and so may a mixin, which has no constructor. A `late final` field computed from
  the other fields of its object, on first read, stays `late final`.
- **RFL2:** a test's mounting helper (`Widget _wrap(...)`) may stay a function, since it is never
  rebuilt. So may `OcptStyledContextMenu.wrap`, a method of a handler that is no widget, and a
  method returning `List<Widget>` (the home header's and the new-entry dialog's actions), which
  `test/widget_function_test.dart` lets through; a file building a PDF returns the `pdf` package's
  `Widget`, a layout object and not a Flutter one.
- **RFL3:** a page's or a view's `OcptXxxView` may be public when its widget tests pump it directly
  with a stubbed bloc. It lives in its own file (`<x>_view.dart`).
- **RFL5:** `ScreenUtilInit` stays at the app root, but only the theme uses its extensions, and only
  on a phone (`OcptMainAppUi`). Widgets do not use them and may state logical pixel sizes: the
  density of this desktop-first UI lives in the component themes of `lib/constants/ocpt_theme.dart`.
- **RFL6:** the label field of a person's position row is seeded once from `Tr.of(context)`: it holds
  text the user edits, which a re-seed on a language change would overwrite.
- **RFL18:** `OcptRowStampService`, an accumulator built for one transaction and owned by nobody, and
  `OcptFolderRemoteStorage`, a file adapter that logs nothing, stay off the services' common base,
  which requires a logger.
- **RFL23:** a production mode is `Ocpt<X>Mode` in `<x>_mode.dart`, and a widget is named after its
  role (`Card`, `Panel`, `Dialog`, `Sheet`) rather than ending in `Widget`. A service named after
  what it is, not `Service`, stays so: `OcptProjectVersionCodec`, `OcptRelayRemoteStorage`,
  `OcptSyncSession`.
- **RFL24:** the repository URL of the about section, the sync push, heartbeat and peer timeout
  intervals, the relay reconnect delay and the maps URL template of the call sheet are constants
  of the code: the intervals and the delay are defaults a caller passes over, and none of them
  differs between deployments.
- **RFL26:** a model owned by no manager builds its `LogsHelper` where it logs instead of keeping one,
  since the global logger it hangs from can be replaced. `OcptConfigManager` logs through
  `appLogger()`: it is built first and the logger manager is built from it, so no manager logger
  exists yet. So does `OcptLegacyAppDataManager`, which must run before the properties manager
  reads the preferences and so before the logger manager exists.
- **RFL35:** `AbstractSecretsManager` is what stores the secrets, in secure storage; the rule and
  the "look in `actlibs/` first" rule above contradict each other on this point, so the latter wins.
- **RFL36:** a `build` may look an id up in a list, or filter or sum a list, when the list is already
  in hand and short (the payments of a line, the columns of a table), or find the one selected row
  of a longer list by its id, and may join text it translated itself, since a state holds no `Tr`.
- **RFL38:** a list may stay eager when it would otherwise misbehave: the breakdown script, whose tag
  popover lives in its scene's subtree and has no way back once scrolled away; a list shrinking to
  its content inside an `AlertDialog`, whose intrinsic width a lazy viewport cannot answer; the two
  budget columns walked row for row; the breakdown scene inspector, whose notes field keeps a
  controller and a focus node that a lazy list would dispose once scrolled away; and the floor plan
  set gallery, a `Wrap` of fixed-width cards that a sliver grid would stretch to fill each row.
- **RFL39:** the fatal error page declares `Tr.delegate` itself and reads `Tr.of`: the generated
  delegate needs no manager, so the page still translates when every manager failed to start.
- **RFL41:** a bloc may keep a non-final field, or a final collection whose content changes,
  where the value is read or written outside an event handler, so that no `emit` runs: a stream
  listener, `close`, an overridden `add`, a widget leaving the tree. Or where it marks work in
  flight, which a state emitted later would report too late. Or where it mirrors a value already
  written elsewhere (the stored preference) or is a throttle clock set by a write that may emit
  nothing. The fields are listed, with the reason
  for each, in `test/ui/pages/workspace/bloc_final_fields_test.dart`, which fails on any other.
- **RSHELL1:** a Bash script may start with `#!/usr/bin/env bash`.

The rule asking for doc comments that start with an imperative verb is read this way here. A
method, getter, setter, operator or function opens with the verb (`Build`, `Get the`, `Tell
whether`), never with an article or a third-person verb (`Builds`): `test/documentation_test.dart`
fails on it, except in `test/`, which is exempt. A constructor opens with `Class constructor`, the
idiom `actlibs/` uses throughout, or with `Create` or `Build` for a named one. A class, mixin, enum,
extension or typedef opens with the noun phrase saying what it is, except what is named after an
action: an event or a request (`Request`, `Select`, `Toggle`), a service, an `Ops` class or a
parser (`Render`, `Convert`, `Read`), a manager builder (`Build`) and a painter (`Paint`), which
open with the verb. A field, constant or enum value opens with a noun phrase, and a callback field
with `Called` or a verb (`Resolves`, `Asks`, `Matches`). The guard reads only the members listed
first: the opening of a constructor, a class or a field is a convention that nothing checks.

House style: `Ocpt` prefix on app classes, doc comments on every declaration, match the
existing files' idioms exactly. Tests use inline private test doubles (no shared helpers
directory), or a `<feature>_test_doubles.dart` right beside the test files that a long test was split
into, and set `BlinkController.indeterminateAnimationsEnabled = false` when pumping super_editor
widgets. Do not edit `actlibs/` (submodule) or `lib/generated/`.

## Licensing / REUSE

Every file needs SPDX info. Header (comment for code, HTML comment for markdown, `.license`
sidecar for uncommentable files, `REUSE.toml` annotations for blanket cases):

```text
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
```

`reuse lint` must stay 100% compliant. Licenses live in `LICENSES/` (Apache-2.0, CC0-1.0,
CC-BY-4.0, LicenseRef-ALLCircuits-ACT-1.1, LicenseRef-SCOWL, MPL-2.0, OFL-1.1 for Courier Prime).

## Commits

Conventional Commits, English, subject ≤50 characters, meaningful body when useful. Every commit
ends with a `Co-Authored-By` trailer naming the **exact model and version of the agent that
authored it** — the orchestrating session names its Opus, a delegated worker names its Sonnet or
Fable, and each writes its own current version, never one copied from this file. So, whichever
applies:

```text
Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>
Co-Authored-By: Claude Sonnet 5 <noreply@anthropic.com>
Co-Authored-By: Claude Fable 5.1 <noreply@anthropic.com>
```

## Localization

ARB files: `lib/l10n/intl_en_GB.arb` (main) + `lib/l10n/intl_fr.arb`; generated `Tr` class via
`dart run intl_utils:generate`. Every user-visible string goes through `Tr.of(context)`, added
to both ARB files.

**In French, a screenplay's scene is « une séquence »** — never « une scène », which in this trade
names something else. The one fixed idiom that keeps the word is « mise en scène » (the shot
inspector's directing notes). English is untouched: the code, the ARB keys, the models and the
tables all say `scene`, and so does the English UI. This is a naming rule about the French UI
alone, and a new key must not reintroduce the other word.

## Verification gates

All inside the devcontainer; all must pass before finishing any step (analyze + test at
minimum before each commit):

1. `flutter pub get`
2. `dart run intl_utils:generate`
3. `dart run build_runner build`
4. `dart format --output=none --set-exit-if-changed $(git ls-files '*.dart')` → 0 changed
5. `flutter analyze` → 0 issues
6. `flutter test` → all green
7. `flutter build linux --debug`
8. `reuse lint` → compliant
9. `git grep -l 'allcircuits.com' -- ':!actlibs' ':!AGENTS.md'` → empty
   (the extra exclusion is the file that *describes* this gate, which would otherwise always
   match its own search string)
10. `dart run tool/check_markdown.dart` → no violation, whenever a `.md` file was touched. This
   gate is about the documentation rather than the code, so it is the one to run before pushing
   a docs-only change, which the other nine would say nothing about. The `markdown_lint`
   workflow runs the real `markdownlint-cli2`, which needs a Node runtime the devcontainer does
   not carry; the script re-implements the rules that need no markdown parsing (line length,
   trailing spaces, hard tabs, final newline), so an over-long paragraph is caught here instead
   of by a red build. It is a pre-flight, not a replacement: passing it does not prove the
   workflow will pass, but a failure it reports is always real.

## Known pitfalls

- **super_editor is pinned to `0.3.0-dev.52` exactly** — dev.50 and below do not compile with
  Flutter 3.44 and later (`DocumentImeInputClient` misses the now-abstract
  `TextInputConnection.updateStyle(TextInputStyle)`). dev.52 re-exports `BlinkController`, so
  tests get it from `package:super_editor/super_editor.dart` with no direct `super_text_layout`
  dependency.
- **Material comes from `package:material_ui`**, never `package:flutter/material.dart`: Flutter
  3.47 publishes it out of the framework, and the two libraries declare distinct types, so a
  `ThemeData` built from the framework's copy cannot be handed to `ActThemesManager`, and a widget
  from it silently misses the app's theme. The analyzer says nothing about such an import;
  `test/material_ui_import_test.dart` fails on one. super_editor still imports the framework's
  Material: a `Theme.of` inside it does not see the app's theme (it only reads the brightness that
  way, on mobile and in `SuperDesktopTextField`, which the app does not use), and its Android
  toolbar throws without the framework's `MaterialLocalizations`. So every app root, and every
  test's, installs `ocptDesignLocalizationsDelegates`
  (`lib/constants/ocpt_localizations_delegates.dart`), which carries both copies; it is the one
  file that imports `flutter_localizations`.
- **A `MenuItemButton` may not go inside a `Wrap`**, and the failure is a thrown
  `RenderFlex children have non-zero flex but incoming width constraints are unbounded`, not a
  layout that merely looks wrong. A menu item lays its child out inside an `Expanded`, itself inside
  a `Row` sized to the maximum, which is fine down a menu's single column and throws the moment a
  `Wrap` hands it the unbounded width a wrap always gives its children. A grid inside a
  `MenuAnchor`'s `menuChildren` therefore uses plain `InkWell`s and closes the menu itself
  (`MenuController.maybeOf(context)?.close()`, before reporting the pick, since reporting it
  rebuilds the tree the anchor lives in) — which is what `OcptResourcesColorSwatches` does.
- super_editor stylesheets: only TextStyle/padding merge across rules — use one mutually
  exclusive `StyleRule` per Fountain line type (no `BlockSelector.all` baseline), or
  maxWidth/textAlign silently drop.
- `flutter test` runs on the plain Dart VM: it needs the system `libsqlite3` (already in the
  devcontainer image — do not remove it from the Dockerfile). That build reads a double-quoted
  `"x"` as a string when no column has that name, while the one the app ships
  (`sqlite3_flutter_libs`, `SQLITE_DQS=0`) refuses it; `OcptProjectDatabase` turns the fallback off
  on every connection so the tests see the app's dialect. A string literal in SQL is single-quoted.
- No full-app-boot widget tests: `PackageInfo.fromPlatform()` hangs on unmocked platform
  channels. Test pages/widgets directly instead.
- reuse 6.2.0 misdetects some git-ignored directories; blanket `REUSE.toml` annotations cover
  `lib/generated/**`.
- `staging.yaml` config is never loaded (the ACT `Environment` enum has no staging value);
  documented inline, kept intentionally.
- ACT manager streams (`ActThemesManager`, `LocalesManager`) emit on change and never replay their
  current value to a new listener, and `MixinActThemesBloc` does not seed itself: a bloc mixing it
  in must build its initial state from the manager's getters (`OcptSettingsBloc`/`OcptMainAppBloc`
  do), otherwise the stored preference is neither shown nor applied, and picking the value already
  stored emits nothing at all.
