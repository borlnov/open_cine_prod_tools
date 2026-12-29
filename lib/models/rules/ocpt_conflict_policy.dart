// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';

/// What two replicas writing the same column of the same row, without knowing of one another, mean
/// for the people concerned.
enum OcptConflictFieldPolicy {
  /// A text a person writes at length: the value that loses is kept, and somebody has to decide
  /// which one stays.
  longText,

  /// A value the last writer may overwrite: a name, a date, a duration, a link, an amount. The
  /// value that loses is told in the journal of what was overwritten automatically, and can be
  /// taken back.
  short,

  /// What the application computes or files away for itself, or a column nobody edits by hand: an
  /// order key, a timestamp, an offset, a geometry, an identity. It never raises anything.
  ignored,
}

/// The columns of one synchronised table, by policy, spelt as their SQL names.
typedef _OcptTablePolicy = ({Set<String> longText, Set<String> short, Set<String> ignored});

/// The policy of every column of every synchronised table, by the SQL name of the table.
///
/// A field whose input spans several lines is a [OcptConflictFieldPolicy.longText]; any other
/// field a person sees is [OcptConflictFieldPolicy.short]; what the application computes or files
/// away itself is [OcptConflictFieldPolicy.ignored]. A few single-line texts are long all the same,
/// because overwriting them in silence could hurt (`people.allergies`, `people.dietary_notes`) or
/// because nothing says they stay short (the notes of the link tables). The tombstone column
/// (`is_deleted`) is ignored here: a delete meeting an edit is the matter of an edit-versus-delete
/// conflict, not of a field.
///
/// Every column of a synchronised table has to be named exactly once: `ocpt_conflict_policy_test`
/// fails on a column nobody classified and on a classified one that does not exist.
const _ocptConflictPolicy = <String, _OcptTablePolicy>{
  'screenplays': (
    longText: <String>{},
    short: {'title', 'number'},
    ignored: {'id', 'fountain_text', 'updated_at', 'sort_key', 'is_deleted'},
  ),
  'screenplay_revisions': (
    longText: <String>{},
    short: <String>{},
    ignored: {
      'id',
      'screenplay_id',
      'parent_id',
      'merged_parent_ids',
      'delta',
      'text_digest',
      'author_version',
      'author_device_id',
      'created_at',
      'is_deleted',
    },
  ),
  'sync_conflicts': (
    longText: <String>{},
    short: <String>{},
    ignored: {
      'id',
      'kind',
      'target_table_name',
      'row_id',
      'column_name',
      'screenplay_id',
      'revision_id',
      'step_id',
      'start_line',
      'base_text',
      'winner_text',
      'loser_text',
      'context_before',
      'context_after',
      'winner_device_id',
      'winner_version',
      'loser_device_id',
      'loser_version',
      'is_from_restore',
      'detected_at',
      'is_deleted',
    },
  ),
  'sync_conflict_decisions': (
    longText: <String>{},
    short: <String>{},
    ignored: {
      'id',
      'conflict_id',
      'choice',
      'outcome_text',
      'outcome_digest',
      'discarded_text',
      'device_id',
      'decided_at',
      'revision_id',
      'replaced_ids',
      'write_device_id',
      'write_version',
      'is_deleted',
    },
  ),
  'person_erasures': (
    longText: <String>{},
    short: <String>{},
    ignored: {'person_id', 'erased_at', 'is_deleted'},
  ),
  'scene_folds': (
    longText: <String>{},
    short: <String>{},
    ignored: {'scene_id', 'survivor_id', 'is_deleted'},
  ),
  'dismissed_alerts': (
    longText: <String>{},
    short: <String>{},
    ignored: {'alert_key', 'person_tags', 'dismissed_at', 'is_deleted'},
  ),
  'active_shots': (
    longText: <String>{},
    short: <String>{},
    ignored: {'id', 'shot_id', 'set_at', 'set_by_device_id', 'is_deleted'},
  ),
  'sync_devices': (
    longText: <String>{},
    short: <String>{},
    ignored: {'device_id', 'display_name', 'is_deleted'},
  ),
  'takes': (
    longText: <String>{},
    short: {
      'result',
      'is_circled',
      'is_mos',
      'duration_ms',
      'sound_only_kind',
      'shot_id',
      'related_take_id',
      'location_id',
      'set_id',
      'label',
    },
    ignored: {
      'id',
      'kind',
      'take_number',
      'shooting_day_id',
      'recorded_at',
      'sort_key',
      'is_deleted',
    },
  ),
  'recording_devices': (
    longText: <String>{},
    short: {'label', 'numbering'},
    ignored: {'id', 'kind', 'sort_key', 'is_deleted'},
  ),
  'recording_inputs': (
    longText: <String>{},
    short: {'label', 'kind', 'role_id'},
    ignored: {'id', 'device_id', 'sort_key', 'is_deleted'},
  ),
  'media_cards': (
    longText: <String>{},
    short: {'label'},
    ignored: {'id', 'kind', 'sort_key', 'is_deleted'},
  ),
  'on_set_settings': (
    longText: <String>{},
    short: {'tracks_media_offload'},
    ignored: {'id', 'is_deleted'},
  ),
  'media_loads': (
    longText: {'notes'},
    short: {'card_id', 'offloaded_at', 'offloaded_by', 'backup_count'},
    ignored: {'id', 'device_id', 'label', 'shooting_day_id', 'mounted_at', 'is_deleted'},
  ),
  'take_media': (
    longText: <String>{},
    short: {'load_id', 'file_number', 'lens', 'element_id', 'is_verified', 'verdict'},
    ignored: {'id', 'take_id', 'device_id', 'is_deleted'},
  ),
  'take_scenes': (
    longText: <String>{},
    short: <String>{},
    ignored: {'id', 'take_id', 'scene_id', 'is_deleted'},
  ),
  'take_tags': (
    longText: <String>{},
    short: <String>{},
    ignored: {
      'id',
      'take_id',
      'phrase_key',
      'label',
      'family',
      'role_id',
      'device_id',
      'input_id',
      'created_at',
      'sort_key',
      'is_deleted',
    },
  ),
  'on_set_notes': (
    longText: {'body'},
    short: {'topic', 'role_id'},
    ignored: {'id', 'scene_id', 'shot_id', 'created_at', 'sort_key', 'is_deleted'},
  ),
  'milestones': (longText: {'description'}, short: {'name', 'date'}, ignored: {'id', 'is_deleted'}),
  'tasks': (
    longText: {'description'},
    short: {'title', 'start_date', 'deadline', 'status', 'milestone_id'},
    ignored: {'id', 'is_deleted'},
  ),
  // Who takes a task on is one row per person: two people added by two devices are two rows, and
  // nothing of a row is edited but its tombstone.
  'task_assignees': (
    longText: <String>{},
    short: <String>{},
    ignored: {'id', 'task_id', 'person_id', 'is_deleted'},
  ),
  'scenes': (
    longText: <String>{},
    short: <String>{},
    ignored: {
      'id',
      'screenplay_id',
      'position',
      'heading',
      'scene_number',
      'char_start',
      'char_end',
      'is_deleted',
    },
  ),
  'shots': (
    longText: {'framing', 'camera_move', 'sound', 'notes', 'location_notes'},
    short: {
      'shot_size',
      'abbreviation',
      'lens',
      'recording_format',
      'estimated_duration_ms',
      'shooting_day',
      'planned_takes',
      'status',
      'difficulty_set',
      'difficulty_camera',
      'difficulty_acting',
      'difficulty_sound',
      'is_mos',
      'sound_only_kind',
    },
    ignored: {
      'id',
      'screenplay_id',
      'scene_id',
      'orphaned_heading',
      'position',
      'sort_key',
      'needs_check',
      'check_reason',
      'is_deleted',
    },
  ),
  'shot_characters': (
    longText: <String>{},
    short: <String>{},
    ignored: {'shot_id', 'role_id', 'position', 'sort_key', 'is_deleted'},
  ),
  'shot_coverages': (
    longText: <String>{},
    short: <String>{},
    ignored: {
      'id',
      'shot_id',
      'scene_id',
      'start_offset',
      'end_offset',
      'covered_text_digest',
      'is_deleted',
    },
  ),
  'people': (
    longText: {
      'notes',
      'minor_notes',
      'accommodation_notes',
      'travel_notes',
      'hmc_notes',
      'allergies',
      'dietary_notes',
    },
    short: {
      'first_name',
      'last_name',
      'email',
      'phone',
      'address_line1',
      'address_line2',
      'postal_code',
      'city',
      'region',
      'country',
      'birth_date',
      'max_daily_presence_minutes',
      'is_transport_autonomous',
      'measurement_height',
      'measurement_chest',
      'measurement_waist',
      'measurement_hips',
      'size_top',
      'size_bottom',
      'size_shoes',
      'image_rights_status',
      'image_rights_date',
      'image_rights_asset_id',
      'photo_asset_id',
      'commute_km_milli',
      'mileage_rate_id',
    },
    ignored: {'id', 'sort_key', 'color_index', 'is_deleted'},
  ),
  'person_positions': (
    longText: <String>{},
    short: {'position_id', 'custom_label'},
    ignored: {'id', 'person_id', 'sort_key', 'is_deleted'},
  ),
  'person_skills': (
    longText: <String>{},
    short: {'label'},
    ignored: {'id', 'person_id', 'sort_key', 'is_deleted'},
  ),
  'person_unavailabilities': (
    longText: {'reason'},
    short: {'start_date', 'end_date', 'slot', 'start_minute', 'end_minute'},
    ignored: {'id', 'person_id', 'is_deleted'},
  ),
  'roles': (
    longText: {'casting_notes'},
    short: {'name', 'person_id', 'kind'},
    ignored: {'id', 'sort_key', 'is_from_screenplay', 'orphaned_name', 'is_deleted'},
  ),
  'role_episodes': (
    longText: <String>{},
    short: <String>{},
    ignored: {'id', 'role_id', 'screenplay_id', 'is_deleted'},
  ),
  'locations': (
    longText: {
      'notes',
      'parking_notes',
      'power_notes',
      'facilities_notes',
      'constraints_notes',
      'contact_notes',
    },
    short: {
      'name',
      'address_line1',
      'address_line2',
      'postal_code',
      'city',
      'region',
      'country',
      'latitude',
      'longitude',
      'contact_person_id',
      'permit_status',
      'permit_label',
      'permit_date',
      'permit_asset_id',
    },
    ignored: {'id', 'color_index', 'sort_key', 'is_deleted'},
  ),
  'location_availabilities': (
    longText: {'note'},
    short: {'start_date', 'end_date', 'weekdays', 'slot', 'start_minute', 'end_minute', 'kind'},
    ignored: {'id', 'location_id', 'is_deleted'},
  ),
  'sets': (
    longText: {'notes'},
    short: {'location_id', 'code', 'name'},
    ignored: {'id', 'sort_key', 'is_deleted'},
  ),
  'scene_sets': (
    longText: <String>{},
    short: <String>{},
    ignored: {'id', 'scene_id', 'set_id', 'is_deleted'},
  ),
  'elements': (
    longText: {'notes', 'purpose_notes', 'owner_notes', 'storage_notes'},
    short: {
      'category',
      'sub_category',
      'name',
      'code',
      'quantity',
      'source_kind',
      'owner_person_id',
      'brought_by_person_id',
      'status',
      'is_secured',
      'is_ready_for_shoot',
      'is_returned',
      'return_date',
      'return_minute',
      'cost',
      'photo_asset_id',
    },
    ignored: {'id', 'sort_key', 'is_deleted'},
  ),
  'scene_elements': (
    longText: {'notes'},
    short: {'quantity'},
    ignored: {'id', 'scene_id', 'element_id', 'is_deleted'},
  ),
  'role_elements': (
    longText: {'notes'},
    short: <String>{},
    ignored: {'id', 'role_id', 'element_id', 'is_deleted'},
  ),
  'role_candidates': (
    longText: {'notes'},
    short: {'status', 'auditioned_on'},
    ignored: {'id', 'role_id', 'person_id', 'sort_key', 'is_deleted'},
  ),
  // The columns an on-set photo adds follow the two rules the table already follows. What the
  // person edits afterwards, the topic and the character it is listed under, is merged as
  // `short`. What it is about (`scene_id`, `shot_id`, `take_id`) is the subject of the row, which
  // never changes after it is created, like the owner columns before them, and the file's identity
  // (`content_digest`, `thumbnail_digest`, `byte_length`) is written once with the row and names
  // bytes nobody edits: both are `ignored`.
  'assets': (
    longText: <String>{},
    short: {'kind', 'path', 'label', 'valid_from', 'valid_until', 'topic', 'role_id'},
    ignored: {
      'id',
      'added_at',
      'sort_key',
      'person_id',
      'location_id',
      'element_id',
      'budget_entry_id',
      'scene_id',
      'shot_id',
      'take_id',
      'content_digest',
      'thumbnail_digest',
      'byte_length',
      'is_deleted',
    },
  ),
  'breakdown_tags': (
    longText: <String>{},
    short: {'tagged_text'},
    ignored: {
      'id',
      'scene_id',
      'target_kind',
      'element_id',
      'role_id',
      'set_id',
      'start_offset',
      'end_offset',
      'needs_check',
      'is_deleted',
    },
  ),
  'scene_breakdowns': (
    longText: {'notes'},
    short: {'status'},
    ignored: {'id', 'scene_id', 'is_deleted'},
  ),
  'shooting_days': (
    longText: {'notes', 'crew_note', 'weather_note'},
    short: {'date', 'status'},
    ignored: {'id', 'sort_key', 'is_deleted'},
  ),
  'shooting_slots': (
    longText: {'notes'},
    short: {
      'shooting_day_id',
      'label',
      'location_id',
      'set_id',
      'anchor_edge',
      'anchor_minute',
      'anchor_slot_id',
    },
    ignored: {'id', 'sort_key', 'is_deleted'},
  ),
  'shooting_slot_crew': (
    longText: {'notes'},
    short: {'person_id', 'position_id', 'custom_label'},
    ignored: {'id', 'slot_id', 'sort_key', 'is_deleted'},
  ),
  'shooting_slot_cast': (
    longText: {'notes'},
    short: <String>{},
    ignored: {'id', 'slot_id', 'role_id', 'sort_key', 'is_deleted'},
  ),
  'shooting_day_blocks': (
    longText: {'notes', 'crew_note'},
    short: {'shooting_day_id', 'slot_id', 'kind', 'label', 'duration_minutes', 'anchor_minute'},
    ignored: {'id', 'sort_key', 'shot_id', 'scene_id', 'is_deleted'},
  ),
  'shooting_slot_guests': (
    longText: {'notes'},
    short: {'person_id', 'free_name', 'reason'},
    ignored: {'id', 'slot_id', 'sort_key', 'is_deleted'},
  ),
  'shooting_block_candidates': (
    longText: {'notes'},
    short: <String>{},
    ignored: {'id', 'block_id', 'role_candidate_id', 'sort_key', 'is_deleted'},
  ),
  'shooting_day_events': (
    longText: {'notes'},
    short: {'minute', 'label'},
    ignored: {'id', 'shooting_day_id', 'sort_key', 'is_deleted'},
  ),
  'project_dictionary_words': (
    longText: <String>{},
    short: <String>{},
    ignored: {'id', 'word', 'is_deleted'},
  ),
  'project_names': (longText: <String>{}, short: {'name'}, ignored: {'id', 'is_deleted'}),
  'budget_postes': (
    longText: <String>{},
    short: {'code', 'label', 'simple_label', 'estimate_to_complete_cents'},
    ignored: {'id', 'sort_key', 'is_deleted'},
  ),
  'budget_lines': (
    longText: {'notes'},
    short: {
      'poste_id',
      'label',
      'quantity_milli',
      'unit',
      'unit_amount_cents',
      'is_tax_inclusive',
      'vat_rate_basis_points',
      'element_id',
      'in_kind_resource_id',
    },
    ignored: {'id', 'sort_key', 'provision_key', 'provision_digest', 'is_deleted'},
  ),
  'budget_entries': (
    longText: <String>{},
    short: {
      'date',
      'label',
      'poste_id',
      'debit_cents',
      'credit_cents',
      'is_tax_inclusive',
      'vat_rate_basis_points',
      'voucher_number',
      'resource_id',
      'revenue_id',
      'share_id',
      'commitment_id',
      'person_id',
    },
    ignored: {'id', 'sort_key', 'is_deleted'},
  ),
  'budget_commitments': (
    longText: <String>{},
    short: {
      'due_date',
      'label',
      'poste_id',
      'amount_cents',
      'is_tax_inclusive',
      'vat_rate_basis_points',
      'status',
      'line_id',
    },
    ignored: {'id', 'sort_key', 'is_deleted'},
  ),
  'budget_mileage_rates': (
    longText: <String>{},
    short: {'label', 'rate_per_km_milli_cents'},
    ignored: {'id', 'sort_key', 'is_deleted'},
  ),
  'budget_resources': (
    longText: {'notes'},
    short: {'group_kind', 'person_id', 'label', 'amount_cents', 'status', 'is_reimbursable'},
    ignored: {'id', 'sort_key', 'is_deleted'},
  ),
  'budget_revenues': (
    longText: {'notes'},
    short: {'date', 'label', 'amount_cents', 'status'},
    ignored: {'id', 'sort_key', 'is_deleted'},
  ),
  'budget_shares': (
    longText: {'notes'},
    short: {'person_id', 'label', 'share_permille', 'reinvest_permille'},
    ignored: {'id', 'sort_key', 'is_deleted'},
  ),
  'budget_allowances': (
    longText: {'notes'},
    short: {
      'person_id',
      'kind',
      'label',
      'date',
      'end_date',
      'quantity_milli',
      'unit_amount_milli_cents',
    },
    ignored: {'id', 'sort_key', 'is_deleted'},
  ),
  'storyboard_panels': (
    longText: {'comment'},
    short: {'image_asset_id'},
    ignored: {'id', 'shot_id', 'sort_key', 'is_deleted'},
  ),
  'storyboard_annotations': (
    longText: <String>{},
    short: {'text'},
    ignored: {'id', 'panel_id', 'kind', 'sort_key', 'x1', 'y1', 'x2', 'y2', 'is_deleted'},
  ),
  'floor_plan_sets': (
    longText: <String>{},
    short: <String>{},
    ignored: {
      'id',
      'underlay_asset_id',
      'underlay_x_m',
      'underlay_y_m',
      'underlay_width_m',
      'underlay_height_m',
      'underlay_rotation_deg',
      'is_deleted',
    },
  ),
  'floor_plan_symbols': (
    longText: <String>{},
    short: {'label'},
    ignored: {
      'id',
      'set_id',
      'scene_id',
      'shot_id',
      'layer',
      'overrides_symbol_id',
      'sort_key',
      'x_m',
      'y_m',
      'rotation_deg',
      'width_m',
      'height_m',
      'fov_deg',
      'fov_reach_m',
      'set_element_shape',
      'is_hidden',
      'is_deleted',
    },
  ),
  'floor_plan_arrows': (
    longText: <String>{},
    short: {'label'},
    ignored: {
      'id',
      'set_id',
      'shot_id',
      'kind',
      'from_symbol_id',
      'to_symbol_id',
      'ctrl_x_m',
      'ctrl_y_m',
      'is_deleted',
    },
  ),
};

/// The policy of every column, by table and by the **Dart spelling** of the column, which is how a
/// stamp names it. Built once from [_ocptConflictPolicy].
final Map<String, Map<String, OcptConflictFieldPolicy>> _ocptPolicyByDartName = {
  for (final MapEntry(key: tableName, value: policy) in _ocptConflictPolicy.entries)
    tableName: {
      for (final column in policy.longText)
        ocptDartFieldName(column): OcptConflictFieldPolicy.longText,
      for (final column in policy.short) ocptDartFieldName(column): OcptConflictFieldPolicy.short,
      for (final column in policy.ignored)
        ocptDartFieldName(column): OcptConflictFieldPolicy.ignored,
    },
};

/// Get the SQL names of every table the policy classifies.
Iterable<String> get ocptConflictPolicyTableNames => _ocptConflictPolicy.keys;

/// Get the columns of the table [tableName] (its SQL name) that [policy] holds, spelt as their SQL
/// names. Empty for a table the policy does not know.
Set<String> ocptConflictPolicyColumns(String tableName, OcptConflictFieldPolicy policy) {
  final tablePolicy = _ocptConflictPolicy[tableName];
  if (tablePolicy == null) {
    return const {};
  }

  return switch (policy) {
    OcptConflictFieldPolicy.longText => tablePolicy.longText,
    OcptConflictFieldPolicy.short => tablePolicy.short,
    OcptConflictFieldPolicy.ignored => tablePolicy.ignored,
  };
}

/// Get what two concurrent writes of the column [dartColumnName] (as a stamp spells it) of the
/// table [tableName] (its SQL name) mean. A table or a column the policy does not know is
/// [OcptConflictFieldPolicy.ignored]: it never raises anything.
OcptConflictFieldPolicy ocptConflictPolicyOf(String tableName, String dartColumnName) =>
    _ocptPolicyByDartName[tableName]?[dartColumnName] ?? OcptConflictFieldPolicy.ignored;

/// Tell whether the column [dartColumnName] of [tableName] is edited by hand and so can be read as
/// somebody's edit: any column that is not [OcptConflictFieldPolicy.ignored].
bool ocptIsEditableColumn(String tableName, String dartColumnName) =>
    ocptConflictPolicyOf(tableName, dartColumnName) != OcptConflictFieldPolicy.ignored;
