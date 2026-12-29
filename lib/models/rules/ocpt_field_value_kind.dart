// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/rules/ocpt_conflict_policy.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_sql_column_name.dart';

/// What a raw SQL cell value of an editable column stands for, so that it can be read by a person.
enum OcptFieldValueKind {
  /// A free text, shown as it is.
  text,

  /// A whole number shown as it is (a count, a rank, a difficulty).
  integer,

  /// A real number shown as it is (a coordinate).
  decimal,

  /// A calendar date, stored as an ISO 8601 text.
  date,

  /// A point of a day, as minutes since the day's midnight.
  minuteOfDay,

  /// A length of time, in minutes.
  minutes,

  /// A length of time, in milliseconds.
  durationMs,

  /// An amount of money, in cents of the project's currency.
  cents,

  /// An amount of money, in thousandths of a cent of the project's currency.
  milliCents,

  /// A quantity, in thousandths.
  quantityMilli,

  /// A rate, in basis points (hundredths of a percent).
  basisPoints,

  /// A share, in thousandths.
  permille,

  /// A distance, in thousandths of a kilometre.
  kmMilli,

  /// A yes or a no, stored as 0 or 1 (or nothing when not asked).
  boolean,

  /// The days of a week a rule holds on, as a bit mask.
  weekdays,

  /// The stored name of an enumeration the application words itself.
  enumeration,

  /// The id of a position of the crew, whose name the application words itself.
  crewPosition,

  /// The id of a row of another table, shown as that row's name.
  reference,
}

/// The kind of every short column, as `table.column` in SQL names, by [OcptFieldValueKind].
const _ocptFieldValueKinds = <OcptFieldValueKind, Set<String>>{
  OcptFieldValueKind.text: {
    'screenplays.title',
    'project_names.name',
    'milestones.name',
    'tasks.title',
    'shots.shot_size',
    'shots.abbreviation',
    'shots.lens',
    'shots.recording_format',
    'shots.shooting_day',
    'people.first_name',
    'people.last_name',
    'people.email',
    'people.phone',
    'people.address_line1',
    'people.address_line2',
    'people.postal_code',
    'people.city',
    'people.region',
    'people.country',
    'people.measurement_height',
    'people.measurement_chest',
    'people.measurement_waist',
    'people.measurement_hips',
    'people.size_top',
    'people.size_bottom',
    'people.size_shoes',
    'person_skills.label',
    'person_positions.custom_label',
    'roles.name',
    'locations.name',
    'locations.address_line1',
    'locations.address_line2',
    'locations.postal_code',
    'locations.city',
    'locations.region',
    'locations.country',
    'locations.permit_label',
    'sets.code',
    'sets.name',
    'elements.sub_category',
    'elements.name',
    'elements.code',
    'elements.quantity',
    'scene_elements.quantity',
    'assets.path',
    'assets.label',
    'recording_devices.label',
    'recording_inputs.label',
    'media_cards.label',
    'media_loads.offloaded_at',
    'media_loads.offloaded_by',
    'take_media.file_number',
    'take_media.lens',
    'takes.label',
    'breakdown_tags.tagged_text',
    'shooting_slots.label',
    'shooting_slot_crew.custom_label',
    'shooting_slot_guests.free_name',
    'shooting_slot_guests.reason',
    'shooting_day_blocks.label',
    'shooting_day_events.label',
    'budget_postes.code',
    'budget_postes.label',
    'budget_postes.simple_label',
    'budget_lines.label',
    'budget_lines.unit',
    'budget_entries.label',
    'budget_entries.voucher_number',
    'budget_commitments.label',
    'budget_mileage_rates.label',
    'budget_resources.label',
    'budget_revenues.label',
    'budget_shares.label',
    'budget_allowances.label',
    'storyboard_annotations.text',
    'floor_plan_symbols.label',
    'floor_plan_arrows.label',
  },
  OcptFieldValueKind.integer: {
    'media_loads.backup_count',
    'screenplays.number',
    'shots.planned_takes',
    'shots.difficulty_set',
    'shots.difficulty_camera',
    'shots.difficulty_acting',
    'shots.difficulty_sound',
  },
  OcptFieldValueKind.decimal: {'locations.latitude', 'locations.longitude'},
  OcptFieldValueKind.date: {
    'milestones.date',
    'tasks.start_date',
    'tasks.deadline',
    'people.birth_date',
    'people.image_rights_date',
    'locations.permit_date',
    'location_availabilities.start_date',
    'location_availabilities.end_date',
    'person_unavailabilities.start_date',
    'person_unavailabilities.end_date',
    'role_candidates.auditioned_on',
    'assets.valid_from',
    'assets.valid_until',
    'shooting_days.date',
    'budget_entries.date',
    'budget_revenues.date',
    'budget_allowances.date',
    'budget_allowances.end_date',
    'budget_commitments.due_date',
    'elements.return_date',
  },
  OcptFieldValueKind.minuteOfDay: {
    'person_unavailabilities.start_minute',
    'person_unavailabilities.end_minute',
    'location_availabilities.start_minute',
    'location_availabilities.end_minute',
    'shooting_slots.anchor_minute',
    'shooting_day_blocks.anchor_minute',
    'shooting_day_events.minute',
    'elements.return_minute',
  },
  OcptFieldValueKind.minutes: {
    'people.max_daily_presence_minutes',
    'shooting_day_blocks.duration_minutes',
  },
  OcptFieldValueKind.durationMs: {'shots.estimated_duration_ms', 'takes.duration_ms'},
  OcptFieldValueKind.cents: {
    'elements.cost',
    'budget_postes.estimate_to_complete_cents',
    'budget_lines.unit_amount_cents',
    'budget_entries.debit_cents',
    'budget_entries.credit_cents',
    'budget_commitments.amount_cents',
    'budget_resources.amount_cents',
    'budget_revenues.amount_cents',
  },
  OcptFieldValueKind.milliCents: {
    'budget_mileage_rates.rate_per_km_milli_cents',
    'budget_allowances.unit_amount_milli_cents',
  },
  OcptFieldValueKind.quantityMilli: {
    'budget_lines.quantity_milli',
    'budget_allowances.quantity_milli',
  },
  OcptFieldValueKind.basisPoints: {
    'budget_lines.vat_rate_basis_points',
    'budget_entries.vat_rate_basis_points',
    'budget_commitments.vat_rate_basis_points',
  },
  OcptFieldValueKind.permille: {'budget_shares.share_permille', 'budget_shares.reinvest_permille'},
  OcptFieldValueKind.kmMilli: {'people.commute_km_milli'},
  OcptFieldValueKind.boolean: {
    'shots.is_mos',
    'takes.is_circled',
    'takes.is_mos',
    'take_media.is_verified',
    'on_set_settings.tracks_media_offload',
    'people.is_transport_autonomous',
    'elements.is_secured',
    'elements.is_ready_for_shoot',
    'elements.is_returned',
    'budget_lines.is_tax_inclusive',
    'budget_entries.is_tax_inclusive',
    'budget_commitments.is_tax_inclusive',
    'budget_resources.is_reimbursable',
  },
  OcptFieldValueKind.weekdays: {'location_availabilities.weekdays'},
  OcptFieldValueKind.enumeration: {
    'tasks.status',
    'shots.status',
    'shots.sound_only_kind',
    'takes.result',
    'takes.sound_only_kind',
    'recording_devices.numbering',
    'recording_inputs.kind',
    'take_media.verdict',
    'on_set_notes.topic',
    'assets.topic',
    'people.image_rights_status',
    'person_unavailabilities.slot',
    'roles.kind',
    'locations.permit_status',
    'location_availabilities.slot',
    'location_availabilities.kind',
    'elements.category',
    'elements.source_kind',
    'elements.status',
    'role_candidates.status',
    'assets.kind',
    'scene_breakdowns.status',
    'shooting_days.status',
    'shooting_slots.anchor_edge',
    'shooting_day_blocks.kind',
    'budget_commitments.status',
    'budget_resources.group_kind',
    'budget_resources.status',
    'budget_revenues.status',
    'budget_allowances.kind',
  },
  OcptFieldValueKind.crewPosition: {
    'person_positions.position_id',
    'shooting_slot_crew.position_id',
  },
};

/// The table every column holding a reference names, as `table.column` in SQL names.
const _ocptFieldReferenceTargets = <String, String>{
  'people.mileage_rate_id': 'budget_mileage_rates',
  'people.photo_asset_id': 'assets',
  'people.image_rights_asset_id': 'assets',
  'roles.person_id': 'people',
  'locations.contact_person_id': 'people',
  'locations.permit_asset_id': 'assets',
  'sets.location_id': 'locations',
  'elements.owner_person_id': 'people',
  'tasks.milestone_id': 'milestones',
  'elements.brought_by_person_id': 'people',
  'elements.photo_asset_id': 'assets',
  'shooting_slots.shooting_day_id': 'shooting_days',
  'shooting_slots.location_id': 'locations',
  'shooting_slots.set_id': 'sets',
  'shooting_slots.anchor_slot_id': 'shooting_slots',
  'shooting_slot_crew.person_id': 'people',
  'shooting_slot_guests.person_id': 'people',
  'shooting_day_blocks.shooting_day_id': 'shooting_days',
  'shooting_day_blocks.slot_id': 'shooting_slots',
  'budget_lines.poste_id': 'budget_postes',
  'budget_lines.element_id': 'elements',
  'budget_lines.in_kind_resource_id': 'budget_resources',
  'budget_entries.poste_id': 'budget_postes',
  'budget_entries.resource_id': 'budget_resources',
  'budget_entries.revenue_id': 'budget_revenues',
  'budget_entries.share_id': 'budget_shares',
  'budget_entries.commitment_id': 'budget_commitments',
  'budget_entries.person_id': 'people',
  'budget_commitments.poste_id': 'budget_postes',
  'budget_commitments.line_id': 'budget_lines',
  'budget_resources.person_id': 'people',
  'budget_shares.person_id': 'people',
  'budget_allowances.person_id': 'people',
  'storyboard_panels.image_asset_id': 'assets',
  'take_media.load_id': 'media_loads',
  'take_media.element_id': 'elements',
  'media_loads.card_id': 'media_cards',
  'takes.shot_id': 'shots',
  'takes.related_take_id': 'takes',
  'takes.location_id': 'locations',
  'takes.set_id': 'sets',
  'recording_inputs.role_id': 'roles',
  'on_set_notes.role_id': 'roles',
  'assets.role_id': 'roles',
};

/// How a value is read: its kind, and for a reference the table of the row it names.
typedef OcptFieldValueSpec = ({OcptFieldValueKind kind, String? referencedTable});

/// The spec of every short column, by table and by the **Dart spelling** of the column, built once.
final Map<String, Map<String, OcptFieldValueSpec>> _ocptSpecsByDartName = _buildSpecs();

/// Build the spec of every column the kinds and the reference targets name.
Map<String, Map<String, OcptFieldValueSpec>> _buildSpecs() {
  final specs = <String, Map<String, OcptFieldValueSpec>>{};
  void put(String tableColumn, OcptFieldValueSpec spec) {
    final parts = tableColumn.split('.');
    (specs[parts[0]] ??= {})[ocptDartFieldName(parts[1])] = spec;
  }

  for (final entry in _ocptFieldValueKinds.entries) {
    for (final tableColumn in entry.value) {
      put(tableColumn, (kind: entry.key, referencedTable: null));
    }
  }
  for (final entry in _ocptFieldReferenceTargets.entries) {
    put(entry.key, (kind: OcptFieldValueKind.reference, referencedTable: entry.value));
  }

  return specs;
}

/// Get how the value of the column [dartColumnName] (as a stamp spells it) of the table
/// [tableName] (its SQL name) is read. A column no spec names, a long text among them, is a
/// [OcptFieldValueKind.text].
OcptFieldValueSpec ocptFieldValueSpecOf(String tableName, String dartColumnName) =>
    _ocptSpecsByDartName[tableName]?[dartColumnName] ??
    (kind: OcptFieldValueKind.text, referencedTable: null);

/// Get the SQL names of the short columns of [tableName] no spec names: what the guard test looks
/// for, since a short column that is no free text must be named.
Set<String> ocptShortColumnsWithoutValueSpec(String tableName) => {
  for (final column in ocptConflictPolicyColumns(tableName, OcptConflictFieldPolicy.short))
    if (!(_ocptSpecsByDartName[tableName]?.containsKey(ocptDartFieldName(column)) ?? false)) column,
};
