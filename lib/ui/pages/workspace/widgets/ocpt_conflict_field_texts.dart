// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_day_minute.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_format.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_shot_code.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_work_rows.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_field_conflict.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/conflicts/conflicts_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_mode_switcher.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_conflict_field_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_conflict_value_labels.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_resources_labels.dart';

/// The separator of a place, as in `Shot list › Scene 12 › Shot 12/1 › Description`.
const ocptConflictPlaceSeparator = ' › ';

/// Get the words that name the step [step] of a place: the object by what names it, or by its kind
/// when it has no name, told as deleted or unknown when it is.
String ocptConflictPlaceStepLabel(Tr tr, OcptPlaceStep step) {
  final kind = ocptConflictObjectKindLabel(tr, step.tableName) ?? step.tableName;
  final named = switch (step.tableName) {
    'scenes' => step.text.isEmpty ? kind : tr.conflictPlaceScene(step.text),
    'shots' =>
      step.text.isEmpty
          ? kind
          : ocptSoundOnlyCodeLabelOf(step.text, soundOnlyWord: tr.shotListSoundOnlyCodeWord) ??
                tr.shotListInspectorHeaderTitle(step.text),
    'shooting_days' => step.number < 0 ? kind : tr.conflictPlaceDay(step.number + 1),
    'storyboard_panels' => step.number < 0 ? kind : tr.conflictPlacePanel(step.number + 1),
    'takes' => step.number < 0 ? kind : tr.conflictPlaceTake(step.number + 1),
    'shooting_day_blocks' =>
      step.text.isNotEmpty
          ? step.text
          : (step.number < 0 ? kind : tr.conflictPlaceBlock(ocptFormatDayMinute(step.number))),
    'person_positions' => step.text.isEmpty ? kind : ocptCrewPositionLabel(tr, step.text),
    _ => step.text.isEmpty ? kind : step.text,
  };
  final grammar = ocptConflictKindGender(step.tableName, ocptConflictKindNoun(tr, step.tableName));
  if (step.isMissing) {
    return '$kind ${tr.conflictValueUnknownReference(grammar)}';
  }

  return step.isDeleted ? '$named ${tr.conflictValueDeletedSuffix(grammar)}' : named;
}

/// What the cards about fields and rows say, read once for one state of the conflicts: the words
/// of the places, the fields and the values, built from a [Tr] and from what the state holds, so
/// that no card works them out again.
class OcptConflictFieldTexts {
  /// The words of the application.
  final Tr tr;

  /// The conflicts the texts are read from.
  final OcptConflictsState state;

  /// The words and the formatting values are shown with.
  final OcptFieldValueLabels _valueLabels;

  /// Class constructor
  OcptConflictFieldTexts({required this.tr, required this.state, required String localeName})
    : _valueLabels = ocptFieldValueLabelsOf(tr, localeName);

  /// Get where the object [rowId] of [tableName] stands, with the column [dartColumnName] when it
  /// is given: `Shot list › Scene 12 › Shot 12/1 › Description`.
  String placeLabel(String tableName, String rowId, [String dartColumnName = '']) {
    final place = state.fieldContext.placeOf(tableName, rowId);
    final mode = place?.mode;
    final parts = [
      if (mode != null) ocptWorkspaceModeLabel(tr, mode),
      if (place == null)
        ocptConflictObjectKindLabel(tr, tableName) ?? tableName
      else
        for (final step in place.steps) ocptConflictPlaceStepLabel(tr, step),
      if (dartColumnName.isNotEmpty) fieldLabel(tableName, dartColumnName),
    ];

    return parts.join(ocptConflictPlaceSeparator);
  }

  /// Get the name of the object [rowId] of [tableName] alone.
  String objectLabel(String tableName, String rowId) {
    final place = state.fieldContext.placeOf(tableName, rowId);

    return place == null
        ? (ocptConflictObjectKindLabel(tr, tableName) ?? tableName)
        : ocptConflictPlaceStepLabel(tr, place.object);
  }

  /// Get the word the column [dartColumnName] of [tableName] goes by.
  String fieldLabel(String tableName, String dartColumnName) =>
      ocptConflictFieldLabel(tr, tableName, dartColumnName) ?? dartColumnName;

  /// Get the raw cell [value] of the column [dartColumnName] of [tableName] as it is read.
  String value(String tableName, String dartColumnName, Object? value) => ocptFormatFieldValue(
    tableName: tableName,
    dartColumnName: dartColumnName,
    value: value,
    labels: _valueLabels,
    referenceName: _referenceName,
    currencyCode: state.fieldContext.currencyCode,
  );

  /// Get the lines `Field: value` of the values [conflict] says were edited, in the order of the
  /// fields' names.
  List<String> editedLines(OcptFieldConflict conflict) => [
    for (final entry in conflict.editedValues.entries)
      tr.conflictFieldValueLine(
        fieldLabel(conflict.tableName, entry.key),
        value(conflict.tableName, entry.key, entry.value),
      ),
  ];

  /// Get the sentence saying what the editor was doing inside the object [conflict] is about, in
  /// words (`Léa was adding or changing 2 shots and 1 set in it`), or null when the conflict tells
  /// of no such work. [who] is how the editor is shown, [isOwn] whether it is this device.
  String? workSummary(OcptFieldConflict conflict, {required String who, required bool isOwn}) {
    final counts = ocptWorkCountsByTable(conflict.workRows).entries.toList();
    if (counts.isEmpty) {
      return null;
    }

    final items = [for (final entry in counts) tr.conflictWorkItems(entry.key, entry.value)];
    final list = items.length == 1
        ? items.single
        : '${items.sublist(0, items.length - 1).join(', ')} ${tr.conflictWorkAnd} ${items.last}';

    return isOwn ? tr.conflictWorkSummaryYou(list) : tr.conflictWorkSummary(who, list);
  }

  /// Get where the first rows of the work [conflict] tells of are, one place each.
  List<String> workPlaces(OcptFieldConflict conflict) => [
    for (final row in conflict.workRows.take(ocptWorkPlacesShown))
      if (row.contains('/')) placeLabel(row.split('/').first, row.substring(row.indexOf('/') + 1)),
  ];

  /// Get what a reference to the object [rowId] of [tableName] names, as far as the state knows.
  OcptFieldReferenceName _referenceName(String tableName, String rowId) {
    final place = state.fieldContext.placeOf(tableName, rowId);
    if (place == null || place.object.isMissing) {
      return null;
    }

    return (
      name: ocptConflictPlaceStepLabel(tr, place.object.copyWithoutDeletion()),
      isDeleted: place.object.isDeleted,
    );
  }
}
