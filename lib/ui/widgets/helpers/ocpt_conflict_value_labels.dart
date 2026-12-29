// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:intl/intl.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_format.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_weekday_mask.dart';
import 'package:open_cine_prod_tools/types/ocpt_asset_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_breakdown_scene_status.dart';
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
import 'package:open_cine_prod_tools/types/ocpt_image_rights_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_location_availability_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_mic_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_topic.dart';
import 'package:open_cine_prod_tools/types/ocpt_permit_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_candidate_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_role_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_block_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_day_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_slot_anchor_edge.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_status.dart';
import 'package:open_cine_prod_tools/types/ocpt_sound_only_kind.dart';
import 'package:open_cine_prod_tools/types/ocpt_take_verdict.dart';
import 'package:open_cine_prod_tools/types/ocpt_task_status.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_breakdown_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_budget_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_conflict_field_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_on_set_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_production_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_resources_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_schedule_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_shot_list_labels.dart';

/// Build the words and the formatting the values of conflicts are shown with, in the language
/// [localeName] (such as `fr`) that [tr] speaks.
OcptFieldValueLabels ocptFieldValueLabelsOf(Tr tr, String localeName) {
  final weekdayFormat = DateFormat.E(localeName);
  final dateFormat = DateFormat.yMMMd(localeName);
  // Up to six decimals, so that a latitude or a quantity in thousandths is never rounded away.
  final numberFormat = NumberFormat.decimalPatternDigits(locale: localeName, decimalDigits: 6)
    ..minimumFractionDigits = 0;
  final firstMonday = DateTime(2024);

  return OcptFieldValueLabels(
    empty: ocptResourcesEmptyValue,
    yes: tr.resourcesTransportAutonomyYes,
    no: tr.resourcesTransportAutonomyNo,
    deletedSuffix: (tableName) => tr.conflictValueDeletedSuffix(_grammarOf(tr, tableName)),
    unknownReference: (tableName) => tr.conflictValueUnknownReference(_grammarOf(tr, tableName)),
    weekdayNames: [
      for (final weekday in ocptWeekdays)
        weekdayFormat.format(firstMonday.add(Duration(days: weekday - DateTime.monday))),
    ],
    everyDay: tr.conflictValueEveryDay,
    formatDate: dateFormat.format,
    // A fraction of a cent (an amount in thousandths of a cent) keeps its five decimals.
    formatMoney: (cents, currencyCode) =>
        (cents == cents.round()
                ? NumberFormat.simpleCurrency(name: currencyCode, locale: localeName)
                : NumberFormat.simpleCurrency(
                    name: currencyCode,
                    locale: localeName,
                    decimalDigits: 5,
                  ))
            .format(cents / 100),
    formatNumber: numberFormat.format,
    enumLabel: (tableName, column, raw) => _enumLabel(tr, '$tableName.$column', raw),
    crewPositionLabel: (positionId) {
      final label = ocptCrewPositionLabel(tr, positionId);

      return label.isEmpty ? null : label;
    },
  );
}

/// Get the word of the stored name [raw] of the enumeration held by [column] (`table.column`, the
/// column spelt in Dart), or null when no enumeration of that column has a value of that name.
String? _enumLabel(Tr tr, String column, String raw) => switch (column) {
  'takes.result' => _named(OcptTakeVerdict.values, raw, (v) => ocptTakeVerdictLabel(tr, v)),
  'take_media.verdict' => _named(OcptTakeVerdict.values, raw, (v) => ocptTakeVerdictLabel(tr, v)),
  'recording_devices.numbering' => _named(
    OcptFileNumbering.values,
    raw,
    (v) => ocptFileNumberingLabel(tr, v),
  ),
  'recording_inputs.kind' => _named(OcptMicKind.values, raw, (v) => ocptMicKindLabel(tr, v)),
  'tasks.status' => _named(OcptTaskStatus.values, raw, (v) => ocptTaskStatusLabel(tr, v)),
  'on_set_notes.topic' => _named(OcptOnSetTopic.values, raw, (v) => ocptOnSetTopicLabel(tr, v)),
  'assets.topic' => _named(OcptOnSetTopic.values, raw, (v) => ocptOnSetTopicLabel(tr, v)),
  'shots.status' => _named(OcptShotStatus.values, raw, (v) => ocptShotStatusLabel(tr, v)),
  'shots.soundOnlyKind' || 'takes.soundOnlyKind' => _named(
    OcptSoundOnlyKind.values,
    raw,
    (v) => ocptSoundOnlyKindLabel(tr, v),
  ),
  'people.imageRightsStatus' => _named(
    OcptImageRightsStatus.values,
    raw,
    (v) => ocptImageRightsStatusLabel(tr, v),
  ),
  'person_unavailabilities.slot' || 'location_availabilities.slot' => _named(
    OcptDayPartSlot.values,
    raw,
    (v) => ocptDayPartSlotLabel(tr, v),
  ),
  'roles.kind' => _named(OcptRoleKind.values, raw, (v) => ocptRoleKindLabel(tr, v)),
  'locations.permitStatus' => _named(
    OcptPermitStatus.values,
    raw,
    (v) => ocptPermitStatusLabel(tr, v),
  ),
  'location_availabilities.kind' => _named(
    OcptLocationAvailabilityKind.values,
    raw,
    (v) => ocptLocationAvailabilityKindLabel(tr, v),
  ),
  'elements.category' => _named(
    OcptElementCategory.values,
    raw,
    (v) => ocptElementCategoryLabel(tr, v),
  ),
  'elements.sourceKind' => _named(
    OcptElementSourceKind.values,
    raw,
    (v) => ocptElementSourceKindLabel(tr, v),
  ),
  'elements.status' => _named(OcptElementStatus.values, raw, (v) => ocptElementStatusLabel(tr, v)),
  'role_candidates.status' => _named(
    OcptRoleCandidateStatus.values,
    raw,
    (v) => ocptRoleCandidateStatusLabel(tr, v),
  ),
  'assets.kind' => _named(OcptAssetKind.values, raw, (v) => _assetKindLabel(tr, v)),
  'scene_breakdowns.status' => _named(
    OcptBreakdownSceneStatus.values,
    raw,
    (v) => ocptBreakdownSceneStatusLabel(tr, v),
  ),
  'shooting_days.status' => _named(
    OcptShootingDayStatus.values,
    raw,
    (v) => ocptShootingDayStatusLabel(tr, v),
  ),
  'shooting_slots.anchorEdge' => _named(
    OcptShootingSlotAnchorEdge.values,
    raw,
    (v) => switch (v) {
      OcptShootingSlotAnchorEdge.start => tr.conflictValueAnchorEdgeStart,
      OcptShootingSlotAnchorEdge.end => tr.conflictValueAnchorEdgeEnd,
    },
  ),
  'shooting_day_blocks.kind' => _named(
    OcptShootingBlockKind.values,
    raw,
    (v) => ocptShootingBlockKindLabel(tr, v),
  ),
  'budget_commitments.status' => _named(
    OcptBudgetCommitmentStatus.values,
    raw,
    (v) => ocptBudgetCommitmentStatusLabel(tr, v),
  ),
  'budget_resources.groupKind' => _named(
    OcptBudgetResourceGroupKind.values,
    raw,
    (v) => ocptBudgetResourceGroupKindLabel(tr, v),
  ),
  'budget_resources.status' => _named(
    OcptBudgetResourceStatus.values,
    raw,
    (v) => switch (v) {
      OcptBudgetResourceStatus.pending => tr.conflictValueResourcePending,
      OcptBudgetResourceStatus.agreed => tr.conflictValueResourceAgreed,
      OcptBudgetResourceStatus.confirmed => tr.conflictValueResourceConfirmed,
    },
  ),
  'budget_revenues.status' => _named(
    OcptBudgetRevenueStatus.values,
    raw,
    (v) => ocptBudgetRevenueStatusLabel(tr, v),
  ),
  'budget_allowances.kind' => _named(
    OcptBudgetAllowanceKind.values,
    raw,
    (v) => ocptBudgetAllowanceKindLabel(tr, v),
  ),
  _ => null,
};

/// Get the word of the value of [values] named [raw], or null when none is.
String? _named<T extends Enum>(List<T> values, String raw, String Function(T value) label) {
  final value = values.asNameMap()[raw];

  return value == null ? null : label(value);
}

/// Get the word of the asset kind [kind].
String _assetKindLabel(Tr tr, OcptAssetKind kind) => switch (kind) {
  OcptAssetKind.personPhoto => tr.conflictValueAssetKindPersonPhoto,
  OcptAssetKind.locationPhoto => tr.conflictValueAssetKindLocationPhoto,
  OcptAssetKind.elementPhoto => tr.conflictValueAssetKindElementPhoto,
  OcptAssetKind.document => tr.conflictValueAssetKindDocument,
  OcptAssetKind.receipt => tr.conflictValueAssetKindReceipt,
  OcptAssetKind.storyboardPanelImage => tr.conflictValueAssetKindStoryboardPanelImage,
  OcptAssetKind.floorPlanUnderlay => tr.conflictValueAssetKindFloorPlanUnderlay,
  OcptAssetKind.onSetPhoto => tr.conflictValueAssetKindOnSetPhoto,
};

/// Get the grammatical gender the kind of object a row of [tableName] is takes in a sentence.
String _grammarOf(Tr tr, String tableName) =>
    ocptConflictKindGender(tableName, ocptConflictKindNoun(tr, tableName));
