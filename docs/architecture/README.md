<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: Apache-2.0
-->

# Architecture

`AGENTS.md` carries the invariants that hold everywhere; this directory carries the detail, split
so that a session loads the part it is about to touch and no more. **Read the file covering the
code you are changing before you change it** — most of what is written here is a decision that has
already been made and argued, and re-deciding it in code is how two parts of the app come to
disagree.

`docs/adr/` is the other half of the record: an ADR argues *why* a structural choice was made, a
file here says what the code does because of it.

| File | What it covers | The code it governs |
| --- | --- | --- |
| [foundations.md](foundations.md) | Managers, routing, the BLoC pattern, the workspace shell, its episodes and its cross-mode navigation, config, licenses, page setup, theme, branding, the spell-check manager and the project dictionary, desktop packaging, the drift schema, project versions, the sync-ready data model, binary assets, erasing a person, the portable project package, the compatibility gate every project file is opened through, the `Versions` dock tab and the read-only preview | `lib/managers/`, `lib/models/`, `lib/ui/pages/workspace/` (the shell, its widgets and its blocs), `lib/constants/`, `lib/models/rules/`, the platform directories |
| [screenplay.md](screenplay.md) | `fountain_kit` and what it guarantees, the readers turning a foreign screenplay into Fountain, source provenance, the statistics, the styled editor's document model, scene numbers, the title page, the spell-checking, the editor docks and the syntax guide | `packages/fountain_kit/`, `packages/script_import_kit/`, `packages/spell_kit/`, `lib/ui/pages/editor/` |
| [exports.md](exports.md) | The export panel every mode reaches its documents from, `OcptExportManager` and its twenty-five services, the door a foreign screenplay comes in through, the scenario coverage PDF | `lib/managers/export/`, `lib/ui/pages/workspace/widgets/` (the export dialog) |
| [resources.md](resources.md) | The address book, the cast, the locations and their sets, the elements catalogue, and the mode's two documents | `lib/ui/pages/workspace/modes/resources/` |
| [breakdown.md](breakdown.md) | The *dépouillement*: tags, the scene pass, the script and recap views, and the mode's two documents | `lib/ui/pages/workspace/modes/breakdown/` |
| [shot-list.md](shot-list.md) | The découpage: the table, the board (storyboard panels) and the floor plans (a Resources set's plan across three scopes), and the mode's two documents | `lib/ui/pages/workspace/modes/shot_list/`, `lib/models/rules/ocpt_floor_plan_*.dart`, `lib/models/rules/ocpt_storyboard_*.dart` |
| [schedule.md](schedule.md) | The shooting days, slots and blocks, the time model, convocations, the four views, the alerts, and the seven documents a production runs on | `lib/ui/pages/workspace/modes/schedule/`, `lib/models/rules/ocpt_shooting_*.dart`, `lib/models/rules/ocpt_schedule_*.dart` |
| [on-set.md](on-set.md) | Following the shoot: the shot being shot, its takes and the recording devices, the cards and their offload, the sound-only takes, the notes, tags and photos of the continuity, the seven roles over the three layouts, the push of a gesture to the other devices, and the script supervisor's report | `lib/ui/pages/workspace/modes/on_set/`, `lib/models/rules/ocpt_on_set_*.dart`, `lib/models/rules/ocpt_script_report*.dart`, `lib/managers/projects/services/ocpt_on_set_*.dart` |
| [budget.md](budget.md) | The money rule, the CNC nomenclature, the quote, the cash journal and its commitments, the financing plan, the catering and travel, the revenue sharing — three documents and four exports | `lib/ui/pages/workspace/modes/budget/`, `lib/models/rules/ocpt_budget_*.dart` |
| [production.md](production.md) | The milestones, the tasks and who takes them on, what is computed from them, the timeline and the board, the drag held as a preview, the two exports and what the mode leaves out | `lib/ui/pages/workspace/modes/production/`, `lib/models/rules/ocpt_production_*.dart`, `lib/managers/projects/services/ocpt_production_service.dart` |
| [sync.md](sync.md) | Collaboration: the domain-blind relay, the changeset engine and its field-level merge, the screenplay's revisions, conflicts, presence, the files of owned assets and in-app relay hosting | `packages/ocpt_sync_protocol/`, `packages/ocpt_sync_relay/`, `lib/managers/sync/`, `lib/ui/pages/sharing/`, `lib/ui/pages/joining/`, the sync status indicator |

A change that crosses two of them — a new synchronised table, a new export, a new production
mode — touches `foundations.md` too: that file is where the rules the others inherit are written.
