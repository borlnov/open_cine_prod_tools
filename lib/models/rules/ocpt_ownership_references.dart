// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// The foreign keys of the synchronised tables a row **cannot live without**, by the SQL name of
/// its table and of its column: a scene belongs to its screenplay, a slot to its day, a link row to
/// both ends. Bringing such a row back from a deletion is refused while the row it belongs to is
/// still deleted.
///
/// Every other foreign key is a lookup ([ocptLookupReferences]): the row stays what it is when its
/// target goes (a shot's scene, a slot's location, a crew assignment's person). Every foreign
/// key of the schema is in exactly one of the two: `ocpt_ownership_references_test` fails on one
/// nobody classified.
const ocptOwnershipReferences = <String, Set<String>>{
  'scenes': {'screenplay_id'},
  'shots': {'screenplay_id'},
  'shot_characters': {'role_id', 'shot_id'},
  'shot_coverages': {'scene_id', 'shot_id'},
  'person_positions': {'person_id'},
  'person_skills': {'person_id'},
  'person_unavailabilities': {'person_id'},
  'location_availabilities': {'location_id'},
  'sets': {'location_id'},
  'scene_sets': {'scene_id', 'set_id'},
  'scene_elements': {'scene_id', 'element_id'},
  'role_elements': {'role_id', 'element_id'},
  'role_episodes': {'role_id', 'screenplay_id'},
  'role_candidates': {'person_id', 'role_id'},
  'breakdown_tags': {'scene_id'},
  'scene_breakdowns': {'scene_id'},
  'shooting_slots': {'shooting_day_id'},
  'shooting_slot_crew': {'slot_id'},
  'shooting_slot_cast': {'slot_id', 'role_id'},
  'shooting_day_blocks': {'shooting_day_id'},
  'shooting_slot_guests': {'slot_id'},
  'shooting_block_candidates': {'block_id', 'role_candidate_id'},
  'shooting_day_events': {'shooting_day_id'},
  'budget_lines': {'poste_id'},
  'budget_commitments': {'poste_id'},
  'budget_entries': {'poste_id'},
  'storyboard_panels': {'shot_id'},
  'storyboard_annotations': {'panel_id'},
  'floor_plan_sets': {'id'},
  'floor_plan_symbols': {'set_id'},
  'floor_plan_arrows': {'set_id', 'from_symbol_id', 'to_symbol_id'},
  'screenplay_revisions': {'screenplay_id'},
  'active_shots': {'id'},
  'takes': {'shot_id'},
  'recording_inputs': {'device_id'},
  'media_loads': {'device_id'},
  'take_media': {'take_id'},
  'take_scenes': {'take_id', 'scene_id'},
  'take_tags': {'take_id'},
  'task_assignees': {'task_id', 'person_id'},
};

/// The foreign keys a row can live without, as `table.column` in SQL names: what a restore does not
/// wait for, and what a decision that writes such a value checks is not deleted.
const ocptLookupReferences = <String>{
  'shots.scene_id',
  'budget_lines.in_kind_resource_id',
  'budget_lines.element_id',
  'budget_commitments.line_id',
  'budget_entries.commitment_id',
  'budget_entries.share_id',
  'budget_entries.revenue_id',
  'budget_entries.resource_id',
  'assets.budget_entry_id',
  'assets.element_id',
  'assets.location_id',
  'assets.scene_id',
  'assets.shot_id',
  'assets.take_id',
  'people.mileage_rate_id',
  'people.photo_asset_id',
  'people.image_rights_asset_id',
  'roles.person_id',
  'breakdown_tags.set_id',
  'breakdown_tags.role_id',
  'breakdown_tags.element_id',
  'shooting_slots.anchor_slot_id',
  'shooting_slots.set_id',
  'shooting_slots.location_id',
  'shooting_slot_crew.person_id',
  'shooting_day_blocks.scene_id',
  'shooting_day_blocks.shot_id',
  'shooting_day_blocks.slot_id',
  'shooting_slot_guests.person_id',
  'budget_allowances.person_id',
  'active_shots.shot_id',
  'tasks.milestone_id',
  'takes.shooting_day_id',
  'takes.related_take_id',
  'takes.location_id',
  'takes.set_id',
  'media_loads.shooting_day_id',
  'media_loads.card_id',
  'recording_inputs.role_id',
  'take_tags.role_id',
  'take_tags.device_id',
  'take_tags.input_id',
  'on_set_notes.scene_id',
  'on_set_notes.shot_id',
  'on_set_notes.role_id',
  'take_media.device_id',
  'take_media.load_id',
  'take_media.element_id',
  'storyboard_panels.image_asset_id',
  'floor_plan_sets.underlay_asset_id',
  'floor_plan_symbols.overrides_symbol_id',
  'floor_plan_symbols.shot_id',
  'floor_plan_symbols.scene_id',
  'floor_plan_arrows.shot_id',
};

/// The columns that name a row of another table without a declared foreign key, as `table.column`
/// in SQL names, with the table they name: a decision that puts a value in one of them checks the
/// row is not deleted, as it does for a foreign key.
const ocptSoftReferences = <String, String>{
  'locations.contact_person_id': 'people',
  'elements.owner_person_id': 'people',
  'elements.brought_by_person_id': 'people',
};

/// Tell whether the foreign key `column` of `tableName` (SQL names) is one the row cannot live
/// without.
bool ocptIsOwnershipReference(String tableName, String column) =>
    ocptOwnershipReferences[tableName]?.contains(column) ?? false;
