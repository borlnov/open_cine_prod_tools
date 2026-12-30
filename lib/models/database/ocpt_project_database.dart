// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_asset_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_breakdown_scene_status_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_breakdown_target_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_budget_allowance_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_budget_commitment_status_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_budget_resource_group_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_budget_resource_status_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_budget_revenue_status_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_day_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_day_part_slot_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_element_category_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_element_source_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_element_status_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_file_numbering_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_floor_plan_arrow_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_floor_plan_layer_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_floor_plan_set_element_shape_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_image_rights_status_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_location_availability_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_mic_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_on_set_topic_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_page_format_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_parked_changeset_reason_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_permit_status_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_recording_device_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_role_candidate_status_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_role_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_screenplay_language_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_shooting_block_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_shooting_day_status_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_shooting_slot_anchor_edge_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_shot_check_reason_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_shot_status_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_snapshot_reason_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_sound_only_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_storyboard_annotation_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_sync_conflict_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_take_kind_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_take_tag_family_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_take_verdict_converter.dart';
import 'package:open_cine_prod_tools/models/database/converters/ocpt_task_status_converter.dart';
import 'package:open_cine_prod_tools/models/database/migrations/ocpt_migration_v3.dart';
import 'package:open_cine_prod_tools/models/database/migrations/ocpt_migration_v4.dart';
import 'package:open_cine_prod_tools/models/database/migrations/ocpt_migration_v5.dart';
import 'package:open_cine_prod_tools/models/database/migrations/ocpt_migration_v6.dart';
import 'package:open_cine_prod_tools/models/database/migrations/ocpt_migration_v7.dart';
import 'package:open_cine_prod_tools/models/database/migrations/ocpt_migration_v8.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_active_shots_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_asset_blob_transfers_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_assets_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_breakdown_tags_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_budget_accounts_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_budget_allowances_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_budget_commitments_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_budget_entries_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_budget_lines_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_budget_mileage_rates_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_budget_resources_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_budget_revenues_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_budget_shares_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_dismissed_alerts_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_elements_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_floor_plan_arrows_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_floor_plan_sets_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_floor_plan_symbols_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_fold_typists_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_local_erasures_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_location_availabilities_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_locations_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_media_cards_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_media_loads_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_milestones_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_on_set_notes_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_on_set_settings_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_people_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_person_erasures_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_person_positions_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_person_skills_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_person_unavailabilities_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_project_dictionary_words_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_project_info_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_project_names_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_project_versions_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_recording_devices_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_recording_inputs_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_role_candidates_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_role_elements_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_role_episodes_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_roles_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_row_field_versions_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_scene_breakdowns_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_scene_elements_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_scene_folds_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_scene_sets_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_scenes_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_screenplay_revisions_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_screenplay_snapshots_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_screenplay_sync_heads_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_screenplay_text_checkpoints_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_screenplays_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_sets_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_shooting_block_candidates_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_shooting_day_blocks_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_shooting_day_events_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_shooting_days_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_shooting_slot_cast_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_shooting_slot_crew_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_shooting_slot_guests_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_shooting_slots_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_shot_characters_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_shot_coverages_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_shots_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_storyboard_annotations_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_storyboard_panels_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_sync_conflict_decisions_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_sync_conflicts_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_sync_device_knowledge_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_sync_devices_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_sync_pairings_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_sync_parked_changesets_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_sync_quiet_ticks_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_sync_relay_cursors_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_take_media_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_take_scenes_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_take_tags_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_takes_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_task_assignees_table.dart';
import 'package:open_cine_prod_tools/models/database/tables/ocpt_tasks_table.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_weekday_mask.dart';
// These are only used through the type converters declared in the table files above
// (OcptPageFormatConverter, OcptSnapshotReasonConverter, OcptShotStatusConverter,
// OcptShotCheckReasonConverter, OcptImageRightsStatusConverter, OcptRoleKindConverter,
// OcptPermitStatusConverter, OcptElementCategoryConverter, OcptElementSourceKindConverter,
// OcptElementStatusConverter, OcptAssetKindConverter, OcptDayPartSlotConverter,
// OcptBreakdownTargetKindConverter, OcptBreakdownSceneStatusConverter,
// OcptShootingDayStatusConverter, OcptShootingBlockKindConverter,
// OcptShootingSlotAnchorEdgeConverter, OcptScreenplayLanguageConverter,
// OcptRoleCandidateStatusConverter, OcptShootingDayKindConverter,
// OcptBudgetCommitmentStatusConverter, OcptBudgetResourceGroupKindConverter,
// OcptBudgetResourceStatusConverter, OcptBudgetRevenueStatusConverter,
// OcptBudgetAllowanceKindConverter, OcptStoryboardAnnotationKindConverter,
// OcptFloorPlanLayerConverter, OcptFloorPlanArrowKindConverter,
// OcptFloorPlanSetElementShapeConverter), but
// the generated ocpt_project_database.g.dart
// part file below references them directly: since a part file shares its main library's imports
// rather than having its own, they must be imported here too for that generated code to resolve.
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_scene_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_target_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_allowance_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_commitment_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_resource_group_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_resource_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_budget_revenue_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_day_part_slot.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_category.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_file_numbering.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_arrow_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_layer.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_set_element_shape.dart';
import 'package:open_cine_prod_tools/types/ocpt_image_rights_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_location_availability_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_mic_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/types/ocpt_page_format.dart';
import 'package:open_cine_prod_tools/types/ocpt_parked_changeset_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_permit_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_recording_device_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_candidate_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_screenplay_language.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_day_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_slot_anchor_edge.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_check_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_snapshot_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_storyboard_annotation_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_sync_conflict_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_tag_family.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:sqlite3/sqlite3.dart' show Database;

part '../../generated/models/database/ocpt_project_database.g.dart';

/// The per-project SQLite database backing a single `.ocpt` project file.
///
/// Every Open Cine Prod Tools project is one such database. It holds: the project metadata
/// ([OcptProjectInfoTable], including the app version that last created or migrated the file); its
/// screenplay(s) ([OcptScreenplaysTable]) and safety copies of their text
/// ([OcptScreenplaySnapshotsTable]); the reconciled scene index ([OcptScenesTable]) and the shot
/// list built on top of it ([OcptShotsTable], [OcptShotCharactersTable], [OcptShotCoveragesTable]);
/// the resources mode's catalogue — the address book ([OcptPeopleTable] and its
/// [OcptPersonPositionsTable]/[OcptPersonSkillsTable]/ [OcptPersonUnavailabilitiesTable] siblings),
/// the cast ([OcptRolesTable], [OcptRoleEpisodesTable], [OcptRoleCandidatesTable],
/// [OcptRoleElementsTable]), locations and their sets ([OcptLocationsTable],
/// [OcptLocationAvailabilitiesTable], [OcptSetsTable], [OcptSceneSetsTable]), the physical elements
/// catalogue ([OcptElementsTable], [OcptSceneElementsTable]), the binary asset references
/// ([OcptAssetsTable]) and the local, never-synchronised record of erased people
/// ([OcptLocalErasuresTable]); the breakdown pass's own tables — the tags anchoring a passage of a
/// scene to a catalogue row ([OcptBreakdownTagsTable]) and each scene's breakdown status
/// ([OcptSceneBreakdownsTable]); the schedule mode's own tables — the shooting days
/// ([OcptShootingDaysTable]), the convocation windows inside them ([OcptShootingSlotsTable]), who
/// is convoked during one — crew ([OcptShootingSlotCrewTable]), cast ([OcptShootingSlotCastTable])
/// and guests ([OcptShootingSlotGuestsTable]) — each day's timetable ([OcptShootingDayBlocksTable])
/// and its candidacies ([OcptShootingBlockCandidatesTable]), and what a day does not control, at an
/// absolute hour ([OcptShootingDayEventsTable]); the budget mode — the seeded-then-editable CNC
/// nomenclature and its quote lines ([OcptBudgetAccountsTable], [OcptBudgetLinesTable]), the cash
/// journal ([OcptBudgetEntriesTable], [OcptBudgetCommitmentsTable]), the financing plan
/// ([OcptBudgetMileageRatesTable], [OcptBudgetResourcesTable]), the revenue sharing
/// ([OcptBudgetRevenuesTable], [OcptBudgetSharesTable]) and the per-diem allowances
/// ([OcptBudgetAllowancesTable]); the writer's own project dictionary
/// ([OcptProjectDictionaryWordsTable]); the name a person gave the project
/// ([OcptProjectNamesTable]); the production's plan, its milestones, tasks and who takes them on
/// ([OcptMilestonesTable], [OcptTasksTable], [OcptTaskAssigneesTable]); the user's named project
/// versions ([OcptProjectVersionsTable]); the per-column version stamps
/// a merge resolves conflicts with ([OcptRowFieldVersionsTable]); the changeset engine's own
/// delivery state against each relay it talks to, local to this replica and never synchronised
/// ([OcptSyncRelayCursorsTable],
/// `docs/architecture/sync.md`); which relay this replica's project is paired with, also local and
/// never synchronised ([OcptSyncPairingsTable], `docs/architecture/sync.md`); the changesets
/// received and not yet applied, equally local ([OcptSyncParkedChangesetsTable]); the history of
/// each screenplay's text as immutable revisions ([OcptScreenplayRevisionsTable]), where each
/// replica's own text stood when it last exchanged it ([OcptScreenplaySyncHeadsTable], local) with
/// the whole texts that spare it a walk through the history ([OcptScreenplayTextCheckpointsTable],
/// local), and what the merges set aside ([OcptSyncConflictsTable]) and the name each device goes
/// by ([OcptSyncDevicesTable]), with which writes of each device this replica has applied
/// ([OcptSyncDeviceKnowledgeTable], local) and which of its own versions were no person's edit
/// ([OcptSyncQuietTicksTable], local), and the fact that a person was erased
/// ([OcptPersonErasuresTable]); and the shot list's storyboard and floor plans — a shot's
/// ordered panels ([OcptStoryboardPanelsTable]) and each panel's light annotation marks
/// ([OcptStoryboardAnnotationsTable]), and a sequence's floor plan sets ([OcptFloorPlanSetsTable]),
/// the symbols placed on them ([OcptFloorPlanSymbolsTable]) and the movement and camera-move arrows
/// drawn between them ([OcptFloorPlanArrowsTable]).
///
/// Everything up to [OcptRowFieldVersionsTable] was created by `onCreate` at schema version 1,
/// which the 0.1.0 release froze per `docs/adr/0029-schema-versions-frozen-at-stable-releases.md`:
/// no earlier release had shipped, so that version carries no pre-stable migration history of its
/// own. [OcptSyncRelayCursorsTable] and [OcptSyncPairingsTable] are schema version 2's own addition
/// — the first real `onUpgrade` step, additive only per `docs/adr/0007-schema-migration-policy.md`
/// — created for an existing v1 file without touching anything else, and by `onCreate` alongside
/// every other table for a brand-new one. Schema version 3 reshapes [OcptShotCharactersTable] to
/// key it by `{shotId, roleId}` instead of `{shotId, characterName}` — the first **non-additive**
/// migration (`docs/adr/0030-a-shots-characters-are-the-productions-roles.md`), carried out by
/// `ocptMigrateToSchemaV3`. Schema version 4 creates the five storyboard and floor plan tables
/// above — additive only, carried out by `ocptMigrateToSchemaV4`. Schema version 5, frozen by
/// 0.3.1, renames the `labelText` stamps of `storyboard_annotations` to `text` in
/// `row_field_versions` (`ocptMigrateToSchemaV5`). Schema version 6 creates
/// [OcptSyncParkedChangesetsTable], [OcptScreenplayRevisionsTable],
/// [OcptScreenplaySyncHeadsTable], [OcptSyncConflictsTable], [OcptSyncDeviceKnowledgeTable] and
/// [OcptSyncQuietTicksTable] (`ocptMigrateToSchemaV6`). Schema version 7 adds columns to
/// [OcptShotsTable] and creates [OcptAssetBlobTransfersTable], local (`ocptMigrateToSchemaV7`).
/// Schema version 8 creates the production's plan, [OcptMilestonesTable], [OcptTasksTable] and
/// [OcptTaskAssigneesTable], and rewrites the calendar days (`ocptMigrateToSchemaV8`).
///
/// `OcptProjectsManager` owns the single instance open at a time.
@DriftDatabase(
  tables: [
    OcptProjectInfoTable,
    OcptScreenplaysTable,
    OcptScreenplaySnapshotsTable,
    OcptScenesTable,
    OcptShotsTable,
    OcptShotCharactersTable,
    OcptShotCoveragesTable,
    OcptRowFieldVersionsTable,
    OcptProjectVersionsTable,
    OcptPeopleTable,
    OcptPersonPositionsTable,
    OcptPersonSkillsTable,
    OcptPersonUnavailabilitiesTable,
    OcptRolesTable,
    OcptLocationsTable,
    OcptLocationAvailabilitiesTable,
    OcptSetsTable,
    OcptSceneSetsTable,
    OcptElementsTable,
    OcptSceneElementsTable,
    OcptRoleElementsTable,
    OcptRoleEpisodesTable,
    OcptRoleCandidatesTable,
    OcptAssetsTable,
    OcptActiveShotsTable,
    OcptTakesTable,
    OcptRecordingDevicesTable,
    OcptRecordingInputsTable,
    OcptMediaCardsTable,
    OcptOnSetSettingsTable,
    OcptMediaLoadsTable,
    OcptTakeMediaTable,
    OcptTakeScenesTable,
    OcptTakeTagsTable,
    OcptOnSetNotesTable,
    OcptLocalErasuresTable,
    OcptBreakdownTagsTable,
    OcptSceneBreakdownsTable,
    OcptShootingDaysTable,
    OcptShootingSlotsTable,
    OcptShootingSlotCrewTable,
    OcptShootingSlotCastTable,
    OcptShootingDayBlocksTable,
    OcptShootingSlotGuestsTable,
    OcptShootingBlockCandidatesTable,
    OcptShootingDayEventsTable,
    OcptProjectDictionaryWordsTable,
    OcptProjectNamesTable,
    OcptBudgetAccountsTable,
    OcptBudgetLinesTable,
    OcptBudgetEntriesTable,
    OcptBudgetCommitmentsTable,
    OcptBudgetMileageRatesTable,
    OcptBudgetResourcesTable,
    OcptBudgetRevenuesTable,
    OcptBudgetSharesTable,
    OcptBudgetAllowancesTable,
    OcptStoryboardPanelsTable,
    OcptStoryboardAnnotationsTable,
    OcptFloorPlanSetsTable,
    OcptFloorPlanSymbolsTable,
    OcptFloorPlanArrowsTable,
    OcptSyncRelayCursorsTable,
    OcptSyncPairingsTable,
    OcptSyncParkedChangesetsTable,
    OcptScreenplayRevisionsTable,
    OcptScreenplaySyncHeadsTable,
    OcptScreenplayTextCheckpointsTable,
    OcptSyncConflictsTable,
    OcptSyncConflictDecisionsTable,
    OcptSyncDevicesTable,
    OcptSyncDeviceKnowledgeTable,
    OcptSyncQuietTicksTable,
    OcptPersonErasuresTable,
    OcptSceneFoldsTable,
    OcptDismissedAlertsTable,
    OcptFoldTypistsTable,
    OcptAssetBlobTransfersTable,
    OcptMilestonesTable,
    OcptTasksTable,
    OcptTaskAssigneesTable,
  ],
)
class OcptProjectDatabase extends _$OcptProjectDatabase {
  /// The schema version this build of the app writes, readable without a database to hand.
  ///
  /// [schemaVersion] is drift's own instance getter, and the compatibility gate has to know this
  /// number **before** any database exists — its whole point is to read a file's own
  /// `PRAGMA user_version` and compare it to this one while nothing has been opened yet.
  ///
  /// [currentSchemaVersion] and [lastStableSchemaVersion] together drive whether the next schema
  /// change overwrites the top migration file or creates a new one
  /// (`docs/adr/0029-schema-versions-frozen-at-stable-releases.md`): when
  /// `currentSchemaVersion == lastStableSchemaVersion`, the top file is frozen — a stable release
  /// already shipped it — so a change **creates** a new
  /// `lib/models/database/migrations/ocpt_migration_v<n>.dart` and bumps [currentSchemaVersion];
  /// when `currentSchemaVersion == lastStableSchemaVersion + 1`, a development cycle is already
  /// open, so a change **overwrites** that top file in place instead. [currentSchemaVersion] is
  /// always one of those two values. Freezing a stable release is the one line
  /// `lastStableSchemaVersion = currentSchemaVersion`, done at release prep (see
  /// `docs/RELEASING.md`).
  static const currentSchemaVersion = 8;

  /// The highest schema version a stable release has frozen.
  ///
  /// See [currentSchemaVersion]'s own doc comment for the overwrite-vs-create rule these two
  /// constants drive together.
  static const lastStableSchemaVersion = 8;

  /// The category this class logs under.
  static const _loggerCategory = "project_database";

  /// Whether this connection holds the read-only state of a project version being previewed,
  /// rather than the working copy.
  ///
  /// Only `OcptProjectsManager.previewVersion` ever opens one: it hydrates an in-memory database
  /// from a version's payload and hands it to the modes as `OcptOpenProjectModel.database`, while
  /// the project file stays open, untouched, as `OcptOpenProjectModel.fileDatabase`. Everything
  /// the user may not do to a version they are only reading is refused by [refusesUserWrite].
  final bool isPreview;

  /// {@macro drift.GeneratedDatabase.schemaVersion}
  @override
  int get schemaVersion => currentSchemaVersion;

  /// Get the database options used by this database.
  ///
  /// `DriftDatabaseOptions.storeDateTimeAsText` is turned on so `dateTime()` columns (e.g.
  /// `screenplay_snapshots.createdAt`) keep full, sub-second precision instead of drift's default
  /// whole-second unix timestamp: several snapshots can otherwise be taken within the same
  /// second (e.g. a burst of saves), which would make them tie when ordered by `createdAt` and
  /// break `OcptScreenplayService`'s "most recent" pruning.
  @override
  DriftDatabaseOptions get options => const DriftDatabaseOptions(storeDateTimeAsText: true);

  /// Tell how an existing `.ocpt` file is brought up to the current [schemaVersion].
  ///
  /// Per `docs/adr/0029-schema-versions-frozen-at-stable-releases.md`, no stable release had
  /// shipped before schema version 1, so that version itself carries no pre-stable migration
  /// history — no real `.ocpt` file is ever found below it. Each stable release then froze the next
  /// number in turn: 0.1.0 froze [lastStableSchemaVersion] at 1, 0.2.0 froze it at 2, 0.2.1 froze
  /// it at 3, 0.3.0 froze it at 4, 0.3.1 froze it at 5, 0.6.0 froze it at 6, 0.7.0 froze it at
  /// 7, and 0.8.0 froze it at 8.
  /// Every `onUpgrade` step below follows the additive-only guidance
  /// `docs/adr/0007-schema-migration-policy.md` gives, except v3's,
  /// called out where it runs, and v5's, which rewrites stamps and no table.
  ///
  /// From 1 to 2, `onUpgrade` creates [OcptSyncRelayCursorsTable] — the changeset engine's own
  /// local, never-synchronised delivery-cursor table (`docs/architecture/sync.md`) — and
  /// [OcptSyncPairingsTable] — this replica's own local, never-synchronised record of which relay a
  /// project is paired with (`docs/architecture/sync.md`) — and adds
  /// [OcptBudgetLinesTable.inKindResourceId], naming the in-kind `budget_resources` contribution a
  /// quote line is the counterpart of (`docs/architecture/budget.md`) — and touches nothing else,
  /// so a v1 file's existing rows are untouched by the upgrade.
  ///
  /// From 2 to 3, `onUpgrade` delegates to [ocptMigrateToSchemaV3]
  /// (`lib/models/database/migrations/ocpt_migration_v3.dart`): it reshapes `shot_characters` from
  /// its frozen v2 `{shotId, characterName}` key to `{shotId, roleId}`, referencing
  /// `OcptRolesTable` — the first non-additive migration this project ships
  /// (`docs/adr/0030-a-shots-characters-are-the-productions-roles.md`). See that file's own doc
  /// comment for the full argument, including why it is safe under independent per-replica
  /// migration.
  ///
  /// From 3 to 4, `onUpgrade` delegates to `ocptMigrateToSchemaV4`
  /// (`lib/models/database/migrations/ocpt_migration_v4.dart`): it creates the five tables the
  /// storyboard and floor plans mode is built on — additive only, nothing else touched.
  ///
  /// From 4 to 5, `onUpgrade` delegates to `ocptMigrateToSchemaV5`
  /// (`lib/models/database/migrations/ocpt_migration_v5.dart`): it renames the `labelText` stamps
  /// of `storyboard_annotations` to `text` in `row_field_versions` and touches no other row.
  ///
  /// From 5 to 6, `onUpgrade` delegates to `ocptMigrateToSchemaV6`
  /// (`lib/models/database/migrations/ocpt_migration_v6.dart`): it creates the local
  /// `sync_parked_changesets`, `screenplay_sync_heads` and `screenplay_text_checkpoints` tables and
  /// the synchronised `screenplay_revisions` and `sync_conflicts` ones, and drops the
  /// `row_field_versions` stamps of the two things that stop being synchronised, the screenplay
  /// text and the snapshots.
  ///
  /// From 6 to 7, `onUpgrade` delegates to `ocptMigrateToSchemaV7`
  /// (`lib/models/database/migrations/ocpt_migration_v7.dart`): it adds the columns `shots`,
  /// `elements` and `assets` gain and creates the tables of the on-set mode, `project_names` and
  /// the local `asset_blob_transfers` — additive, nothing else touched.
  ///
  /// From 7 to 8, `onUpgrade` delegates to `ocptMigrateToSchemaV8`
  /// (`lib/models/database/migrations/ocpt_migration_v8.dart`): it creates `milestones`, `tasks`
  /// and `task_assignees`, additive, and rewrites every calendar day, unstamped, to the form that
  /// names it in every time zone (`docs/adr/0048-a-day-is-stored-as-the-day-it-names.md`).
  ///
  /// `beforeOpen` turns SQLite's `foreign_keys` pragma on: `NativeDatabase` leaves it at SQLite's
  /// own default, which is off, so the `references()` declared on the tables above would otherwise
  /// never actually be enforced.
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(ocptSyncRelayCursorsTable);
        await m.createTable(ocptSyncPairingsTable);
        await m.addColumn(ocptBudgetLinesTable, ocptBudgetLinesTable.inKindResourceId);
      }
      if (from < 3) {
        await ocptMigrateToSchemaV3(migrator: m, database: this);
      }
      if (from < 4) {
        await ocptMigrateToSchemaV4(migrator: m, database: this);
      }
      if (from < 5) {
        await ocptMigrateToSchemaV5(migrator: m, database: this);
      }
      if (from < 6) {
        await ocptMigrateToSchemaV6(migrator: m, database: this);
      }
      if (from < 7) {
        await ocptMigrateToSchemaV7(migrator: m, database: this);
      }
      if (from < 8) {
        await ocptMigrateToSchemaV8(migrator: m, database: this);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// Open (creating it if needed) the project database stored at [file].
  OcptProjectDatabase(File file)
    : isPreview = false,
      super(NativeDatabase(file, setup: _setUpConnection));

  /// Open the project database stored at [file] while another [OcptProjectDatabase] is still
  /// open on a different file: the destination of `OcptProjectsManager.moveCurrentProject`, which
  /// holds both for the instant between verifying the copy and closing the original.
  ///
  /// That overlap is what drift's "database class created multiple times" warning looks for, and
  /// it is a false alarm here for the same reason as the version preview's
  /// ([OcptProjectDatabase.memory]): the warning is about two databases sharing a [QueryExecutor],
  /// and these two each own their own [NativeDatabase] on their own file.
  OcptProjectDatabase.alongsideAnother(File file)
    : isPreview = false,
      super(_alongsideExecutor(file));

  /// Open a project database backed by an in-memory SQLite instance: the connection a version
  /// preview is hydrated into ([isPreview] true), and the one the tests run against.
  ///
  /// Its content is lost as soon as the database is closed, which is precisely what a preview
  /// wants: it never touches the project file.
  OcptProjectDatabase.memory({bool isPreview = false})
    : isPreview = isPreview,
      super(_memoryExecutor(isPreview: isPreview));

  /// Tell whether the user-driven write named [operation] must be refused because it was handed a
  /// preview connection, logging it when it is.
  ///
  /// {@template open_cine_prod_tools.OcptProjectDatabase.previewGuard}
  /// **What this gates, precisely: the user may not edit what is on screen.** It is not a global
  /// write lock on the project, and the difference matters as soon as the collaboration engine
  /// exists: a merge applying an incoming changeset is not a user edit, it targets
  /// `OcptOpenProjectModel.fileDatabase` rather than the previewed connection, and it must go
  /// through whether or not a preview is up — a gate that swallowed it would silently drop
  /// somebody else's work. Hence the question asked here is "was this call handed the preview
  /// database?", never "is this project currently read-only?".
  /// {@endtemplate}
  ///
  /// A refusal is a logged no-op rather than a thrown error: the UI is supposed to have hidden the
  /// affordance already (a mode gates itself on `OcptOpenProjectModel.isReadOnly`), so reaching
  /// here is a bug to be seen in the logs, not a failure the user can act on.
  bool refusesUserWrite(String operation) {
    if (!isPreview) {
      return false;
    }

    _createLogger().w(
      "The write '$operation' was handed the read-only database of a project version "
      "being previewed: it's ignored, the version on screen isn't editable",
    );
    return true;
  }

  /// Build the logger this class writes to.
  ///
  /// Built on every use rather than held: a database has no life cycle to release a logger with,
  /// and the global logger it is built over can be replaced.
  static LogsHelper _createLogger() => LogsHelper(category: _loggerCategory);

  /// Get the file executor [OcptProjectDatabase.alongsideAnother] runs on, silencing drift's
  /// multiple-instances warning first (see that constructor's own doc comment).
  static QueryExecutor _alongsideExecutor(File file) {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

    return NativeDatabase(file, setup: _setUpConnection);
  }

  /// Get the in-memory executor [OcptProjectDatabase.memory] runs on.
  ///
  /// Opening a preview is the one moment the app holds two [OcptProjectDatabase] at once — the
  /// project file and the version being read — which is exactly what drift's
  /// "database class created multiple times" warning looks for. That warning is about two
  /// databases sharing a [QueryExecutor], and these two never can: this one is a private in-memory
  /// instance, and the file stays behind `OcptOpenProjectModel.fileDatabase`. So the preview
  /// silences it, rather than teaching everyone reading a debug log to ignore it.
  static QueryExecutor _memoryExecutor({required bool isPreview}) {
    if (isPreview) {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    }

    return NativeDatabase.memory(setup: _setUpConnection);
  }

  /// Set [database], a connection just opened, up: refuse double-quoted string literals on it,
  /// and overwrite what it deletes, whatever SQLite build it runs on.
  ///
  /// SQL reads a double-quoted token as an identifier, and SQLite only falls back to a string
  /// literal when it is built to. The build the app ships (`sqlite3_flutter_libs`) is not
  /// (`SQLITE_DQS=0`), while the system `libsqlite3` the tests run on is: a query writing `":"`
  /// passed every test and failed to prepare in the app. Turning the fallback off on every
  /// connection gives the tests the dialect the app runs.
  ///
  /// The build the app ships also leaves the bytes of what it deletes in the free space of the
  /// file, where the details of a deleted person stayed readable: `secure_delete` overwrites them.
  static void _setUpConnection(Database database) {
    database.config.doubleQuotedStringLiterals = false;
    database.execute('PRAGMA secure_delete = ON');
  }
}
