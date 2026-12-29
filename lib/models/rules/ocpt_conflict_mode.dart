// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';

/// The synchronised tables a conflict about one of their rows belongs to a production mode for, by
/// SQL name: the mode where the object is edited, so where its conflict is shown.
const _ocptConflictModeByTable = <String, OcptWorkspaceMode>{
  'screenplays': OcptWorkspaceMode.screenplay,
  'scenes': OcptWorkspaceMode.screenplay,
  'breakdown_tags': OcptWorkspaceMode.breakdown,
  'scene_breakdowns': OcptWorkspaceMode.breakdown,
  'scene_elements': OcptWorkspaceMode.breakdown,
  'shots': OcptWorkspaceMode.shotList,
  'shot_characters': OcptWorkspaceMode.shotList,
  'shot_coverages': OcptWorkspaceMode.shotList,
  'takes': OcptWorkspaceMode.onSet,
  'recording_devices': OcptWorkspaceMode.onSet,
  'recording_inputs': OcptWorkspaceMode.onSet,
  'media_cards': OcptWorkspaceMode.onSet,
  'on_set_settings': OcptWorkspaceMode.onSet,
  'media_loads': OcptWorkspaceMode.onSet,
  'take_media': OcptWorkspaceMode.onSet,
  'take_scenes': OcptWorkspaceMode.onSet,
  'take_tags': OcptWorkspaceMode.onSet,
  'on_set_notes': OcptWorkspaceMode.onSet,
  'storyboard_panels': OcptWorkspaceMode.shotList,
  'storyboard_annotations': OcptWorkspaceMode.shotList,
  'floor_plan_sets': OcptWorkspaceMode.shotList,
  'floor_plan_symbols': OcptWorkspaceMode.shotList,
  'floor_plan_arrows': OcptWorkspaceMode.shotList,
  'people': OcptWorkspaceMode.resources,
  'person_positions': OcptWorkspaceMode.resources,
  'person_skills': OcptWorkspaceMode.resources,
  'person_unavailabilities': OcptWorkspaceMode.resources,
  'locations': OcptWorkspaceMode.resources,
  'location_availabilities': OcptWorkspaceMode.resources,
  'sets': OcptWorkspaceMode.resources,
  'scene_sets': OcptWorkspaceMode.resources,
  'elements': OcptWorkspaceMode.resources,
  'roles': OcptWorkspaceMode.resources,
  'role_episodes': OcptWorkspaceMode.resources,
  'role_elements': OcptWorkspaceMode.resources,
  'role_candidates': OcptWorkspaceMode.resources,
  'assets': OcptWorkspaceMode.resources,
  'shooting_days': OcptWorkspaceMode.schedule,
  'shooting_day_blocks': OcptWorkspaceMode.schedule,
  'shooting_day_events': OcptWorkspaceMode.schedule,
  'shooting_block_candidates': OcptWorkspaceMode.schedule,
  'shooting_slots': OcptWorkspaceMode.schedule,
  'shooting_slot_cast': OcptWorkspaceMode.schedule,
  'shooting_slot_crew': OcptWorkspaceMode.schedule,
  'shooting_slot_guests': OcptWorkspaceMode.schedule,
  'budget_postes': OcptWorkspaceMode.budget,
  'budget_lines': OcptWorkspaceMode.budget,
  'budget_allowances': OcptWorkspaceMode.budget,
  'budget_commitments': OcptWorkspaceMode.budget,
  'budget_entries': OcptWorkspaceMode.budget,
  'budget_mileage_rates': OcptWorkspaceMode.budget,
  'budget_resources': OcptWorkspaceMode.budget,
  'budget_revenues': OcptWorkspaceMode.budget,
  'budget_shares': OcptWorkspaceMode.budget,
  'milestones': OcptWorkspaceMode.production,
  'tasks': OcptWorkspaceMode.production,
  'task_assignees': OcptWorkspaceMode.production,
};

/// The synchronised tables that hold no object a person edits in a mode: history, sync state and
/// the project's own settings. A conflict about one of them has no mode to be shown in.
const ocptConflictModelessTables = {
  'screenplay_revisions',
  'sync_conflicts',
  'sync_conflict_decisions',
  'sync_devices',
  'person_erasures',
  'scene_folds',
  'dismissed_alerts',
  'active_shots',
  'project_dictionary_words',
  'project_names',
};

/// Get the production mode the conflicts about a row of the table [tableName] (its SQL name) are
/// shown in, or null for a table nobody edits in a mode ([ocptConflictModelessTables]).
OcptWorkspaceMode? ocptConflictModeOfTable(String tableName) => _ocptConflictModeByTable[tableName];

/// Get the production mode the conflicts about the row [row] (raw, by SQL column) of the table
/// [tableName] are shown in: [ocptConflictModeOfTable], except for a document, which is edited
/// where what it belongs to is shown: a receipt in the budget, a panel's image and a floor plan's
/// underlay in the shot list.
OcptWorkspaceMode? ocptConflictModeOfRow(String tableName, Map<String, Object?>? row) {
  if (tableName != 'assets') {
    return ocptConflictModeOfTable(tableName);
  }

  return switch (row?['kind']) {
    'receipt' => OcptWorkspaceMode.budget,
    'storyboardPanelImage' || 'floorPlanUnderlay' => OcptWorkspaceMode.shotList,
    _ => ocptConflictModeOfTable(tableName),
  };
}
