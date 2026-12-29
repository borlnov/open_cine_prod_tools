// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

/// How an object is named, when its columns alone do not say.
enum OcptPlaceNaming {
  /// The first non-empty of the columns of the spec.
  columns,

  /// The number a scene goes by: its own number, or its position in the screenplay.
  sceneNumber,

  /// The code of a shot: its scene's number and its rank among the shots of the scene.
  shotCode,

  /// The rank of a shooting day among the days, by date.
  dayRank,

  /// The rank of an object among its siblings, in their own order.
  siblingRank,

  /// A first name and a last name.
  personName,

  /// A code and a label.
  codeAndLabel,
}

/// How the place of the objects of one table is read: how an object is named and which object it
/// belongs to.
typedef OcptPlaceSpec = ({
  OcptPlaceNaming naming,
  List<String> textColumns,
  List<(String column, String table)> parents,
  (String column, String table)? nameFrom,
  List<(String table, String column)> reverseParents,
});

/// Build the spec of a table whose objects are named by [textColumns], belonging to the first of
/// [parents] that names a row, and named after the row [nameFrom] names when they have no text.
/// An object that none of [parents] names belongs to the first row of [reverseParents] (a table
/// and the column of it that names the object) that points at it: a document that a panel or a
/// floor plan set points at, and that names neither of them.
OcptPlaceSpec _spec({
  OcptPlaceNaming naming = OcptPlaceNaming.columns,
  List<String> textColumns = const [],
  List<(String, String)> parents = const [],
  (String, String)? nameFrom,
  List<(String, String)> reverseParents = const [],
}) => (
  naming: naming,
  textColumns: textColumns,
  parents: parents,
  nameFrom: nameFrom,
  reverseParents: reverseParents,
);

/// The place spec of every synchronised table, by SQL name.
final Map<String, OcptPlaceSpec> _ocptPlaceSpecs = {
  'screenplays': _spec(textColumns: ['title']),
  'scenes': _spec(naming: OcptPlaceNaming.sceneNumber, parents: [('screenplay_id', 'screenplays')]),
  'shots': _spec(naming: OcptPlaceNaming.shotCode, parents: [('scene_id', 'scenes')]),
  'shot_characters': _spec(parents: [('shot_id', 'shots')], nameFrom: ('role_id', 'roles')),
  'shot_coverages': _spec(parents: [('shot_id', 'shots')]),
  'storyboard_panels': _spec(naming: OcptPlaceNaming.siblingRank, parents: [('shot_id', 'shots')]),
  'storyboard_annotations': _spec(
    textColumns: ['text'],
    parents: [('panel_id', 'storyboard_panels')],
  ),
  'floor_plan_sets': _spec(parents: [('id', 'sets')]),
  'floor_plan_symbols': _spec(textColumns: ['label'], parents: [('set_id', 'floor_plan_sets')]),
  'floor_plan_arrows': _spec(textColumns: ['label'], parents: [('set_id', 'floor_plan_sets')]),
  'people': _spec(naming: OcptPlaceNaming.personName),
  'person_positions': _spec(
    textColumns: ['custom_label', 'position_id'],
    parents: [('person_id', 'people')],
  ),
  'person_skills': _spec(textColumns: ['label'], parents: [('person_id', 'people')]),
  'person_unavailabilities': _spec(parents: [('person_id', 'people')]),
  'roles': _spec(textColumns: ['name']),
  'role_episodes': _spec(
    parents: [('role_id', 'roles')],
    nameFrom: ('screenplay_id', 'screenplays'),
  ),
  'role_elements': _spec(parents: [('role_id', 'roles')], nameFrom: ('element_id', 'elements')),
  'role_candidates': _spec(parents: [('role_id', 'roles')], nameFrom: ('person_id', 'people')),
  'locations': _spec(textColumns: ['name']),
  'location_availabilities': _spec(parents: [('location_id', 'locations')]),
  'sets': _spec(textColumns: ['name', 'code'], parents: [('location_id', 'locations')]),
  'scene_sets': _spec(parents: [('scene_id', 'scenes')], nameFrom: ('set_id', 'sets')),
  'elements': _spec(textColumns: ['name', 'code']),
  'scene_elements': _spec(parents: [('scene_id', 'scenes')], nameFrom: ('element_id', 'elements')),
  'assets': _spec(
    textColumns: ['label', 'path'],
    parents: [
      ('person_id', 'people'),
      ('location_id', 'locations'),
      ('element_id', 'elements'),
      ('budget_entry_id', 'budget_entries'),
      ('shot_id', 'shots'),
      ('scene_id', 'scenes'),
      ('take_id', 'takes'),
    ],
    reverseParents: [
      ('storyboard_panels', 'image_asset_id'),
      ('floor_plan_sets', 'underlay_asset_id'),
    ],
  ),
  'breakdown_tags': _spec(textColumns: ['tagged_text'], parents: [('scene_id', 'scenes')]),
  'scene_breakdowns': _spec(parents: [('scene_id', 'scenes')]),
  'shooting_days': _spec(naming: OcptPlaceNaming.dayRank),
  'shooting_slots': _spec(textColumns: ['label'], parents: [('shooting_day_id', 'shooting_days')]),
  'shooting_slot_crew': _spec(
    textColumns: ['custom_label'],
    parents: [('slot_id', 'shooting_slots')],
    nameFrom: ('person_id', 'people'),
  ),
  'shooting_slot_cast': _spec(
    parents: [('slot_id', 'shooting_slots')],
    nameFrom: ('role_id', 'roles'),
  ),
  'shooting_slot_guests': _spec(
    textColumns: ['free_name'],
    parents: [('slot_id', 'shooting_slots')],
    nameFrom: ('person_id', 'people'),
  ),
  'shooting_day_blocks': _spec(
    textColumns: ['label'],
    parents: [('shooting_day_id', 'shooting_days')],
  ),
  'shooting_block_candidates': _spec(
    parents: [('block_id', 'shooting_day_blocks')],
    nameFrom: ('role_candidate_id', 'role_candidates'),
  ),
  'shooting_day_events': _spec(
    textColumns: ['label'],
    parents: [('shooting_day_id', 'shooting_days')],
  ),
  'budget_postes': _spec(naming: OcptPlaceNaming.codeAndLabel),
  'budget_lines': _spec(textColumns: ['label'], parents: [('poste_id', 'budget_postes')]),
  'budget_entries': _spec(textColumns: ['label'], parents: [('poste_id', 'budget_postes')]),
  'budget_commitments': _spec(textColumns: ['label'], parents: [('poste_id', 'budget_postes')]),
  'budget_mileage_rates': _spec(textColumns: ['label']),
  'budget_resources': _spec(textColumns: ['label']),
  'budget_revenues': _spec(textColumns: ['label']),
  'budget_shares': _spec(textColumns: ['label']),
  'budget_allowances': _spec(textColumns: ['label'], nameFrom: ('person_id', 'people')),
  'screenplay_revisions': _spec(parents: [('screenplay_id', 'screenplays')]),
  'sync_conflicts': _spec(),
  'sync_conflict_decisions': _spec(),
  'sync_devices': _spec(textColumns: ['display_name']),
  'person_erasures': _spec(),
  'scene_folds': _spec(),
  'dismissed_alerts': _spec(),
  'active_shots': _spec(),
  'takes': _spec(naming: OcptPlaceNaming.siblingRank, parents: [('shot_id', 'shots')]),
  'recording_devices': _spec(textColumns: ['label']),
  'recording_inputs': _spec(textColumns: ['label'], parents: [('device_id', 'recording_devices')]),
  'media_cards': _spec(textColumns: ['label']),
  'on_set_settings': _spec(),
  'media_loads': _spec(textColumns: ['label'], parents: [('device_id', 'recording_devices')]),
  'take_media': _spec(
    parents: [('take_id', 'takes')],
    nameFrom: ('device_id', 'recording_devices'),
  ),
  'take_tags': _spec(textColumns: ['label'], parents: [('take_id', 'takes')]),
  'on_set_notes': _spec(
    textColumns: ['body'],
    parents: [('shot_id', 'shots'), ('scene_id', 'scenes')],
  ),
  'take_scenes': _spec(parents: [('take_id', 'takes')], nameFrom: ('scene_id', 'scenes')),
  'project_dictionary_words': _spec(textColumns: ['word']),
  'project_names': _spec(textColumns: ['name']),
  'milestones': _spec(textColumns: ['name']),
  'tasks': _spec(textColumns: ['title'], parents: [('milestone_id', 'milestones')]),
  'task_assignees': _spec(parents: [('task_id', 'tasks')], nameFrom: ('person_id', 'people')),
};

/// Get how the objects of the table [tableName] (its SQL name) are placed, or null for a table the
/// spec does not know.
OcptPlaceSpec? ocptPlaceSpecOf(String tableName) => _ocptPlaceSpecs[tableName];

/// Get the SQL names of the tables whose objects the spec places.
Iterable<String> get ocptPlaceSpecTableNames => _ocptPlaceSpecs.keys;
