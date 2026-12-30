// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/ocpt_conflict_go_to_request.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_consistency_alert.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_device_label.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_format.dart';
import 'package:open_cine_prod_tools/models/sync/ocpt_object_place.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/consistency/consistency_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_conflict_field_texts.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_mode_entry.dart';
import 'package:open_cine_prod_tools/ui/widgets/helpers/ocpt_conflict_value_labels.dart';

/// What the cards of consistency alerts say, read from one state of the alerts: the words of the
/// headlines, of the places the rows stand in, of who created them and of the values that tell
/// them apart. A card only ever shows what this hands it.
class OcptConsistencyTexts {
  /// The words of the application.
  final Tr tr;

  /// The alerts the texts are read from.
  final OcptConsistencyState state;

  /// The locale amounts are formatted for.
  final String localeName;

  /// The words and the formatting the values are shown with, those of the conflicts' values.
  final OcptFieldValueLabels _labels;

  /// Class constructor
  OcptConsistencyTexts({required this.tr, required this.state, required this.localeName})
    : _labels = ocptFieldValueLabelsOf(tr, localeName);

  /// Get the headline of the duplicate [alert]: how many objects seem to be the same one.
  String titleOf(OcptConsistencyAlert alert) {
    final count = alert.rows.length;

    return switch (alert.rule) {
      OcptConsistencyRule.duplicatePerson => tr.consistencyDuplicatePersonTitle(count),
      OcptConsistencyRule.duplicateLocation => tr.consistencyDuplicateLocationTitle(count),
      OcptConsistencyRule.duplicateSet => tr.consistencyDuplicateSetTitle(count),
      OcptConsistencyRule.duplicateElement => tr.consistencyDuplicateElementTitle(count),
      OcptConsistencyRule.duplicateRole => tr.consistencyDuplicateRoleTitle(count),
      _ => sentenceOf(alert),
    };
  }

  /// Get the sentence of the contradiction [alert], in plain words naming the values.
  String sentenceOf(OcptConsistencyAlert alert) {
    final row = alert.rows.isEmpty ? null : alert.rows.first;
    final where = row == null ? '' : placeOf(row);
    final fields = row == null ? null : state.report?.details[ocptPlaceKey(row.$1, row.$2)]?.fields;

    return switch (alert.rule) {
      OcptConsistencyRule.entryDebitAndCredit => tr.consistencyContradictionEntry(
        _value(row, 'debitCents', fields?['debit']),
        _value(row, 'creditCents', fields?['credit']),
      ),
      OcptConsistencyRule.windowEndsBeforeStart => tr.consistencyContradictionWindow(
        where,
        _value(row, row?.$1 == 'budget_allowances' ? 'date' : 'startDate', fields?['start']),
        _value(row, row?.$1 == 'tasks' ? 'deadline' : 'endDate', fields?['end']),
      ),
      OcptConsistencyRule.commitmentLineInOtherPoste => tr.consistencyContradictionCommitment(
        where,
      ),
      _ => titleOf(alert),
    };
  }

  /// Get where the row [row] stands: `Resources › People › Anne Dupont`.
  String placeOf(OcptRowKey row) {
    final place = state.report?.places[ocptPlaceKey(row.$1, row.$2)];
    if (place == null) {
      return row.$1;
    }

    final mode = place.mode;

    return [
      if (mode != null) ocptWorkspaceModeLabel(tr, mode),
      for (final step in place.steps) ocptConflictPlaceStepLabel(tr, step),
    ].join(ocptConflictPlaceSeparator);
  }

  /// Get who created the row [row], or null when nobody knows.
  String? addedByOf(OcptRowKey row) {
    final creator = state.report?.details[ocptPlaceKey(row.$1, row.$2)]?.creatorDeviceId ?? '';
    if (creator.isEmpty) {
      return null;
    }

    return creator == state.ownDeviceId
        ? tr.consistencyRowAddedByYou
        : tr.consistencyRowAddedBy(
            ocptDeviceLabel(
              deviceId: creator,
              names: state.deviceNames,
              unnamedLabel: tr.deviceUnnamedLabel,
            ),
          );
  }

  /// Get the values that tell the row [row] of the duplicate [rule] from the others, or null when
  /// it shows none: an e-mail address and a phone number, a town.
  String? detailsOf(OcptConsistencyRule rule, OcptRowKey row) {
    final fields = state.report?.details[ocptPlaceKey(row.$1, row.$2)]?.fields ?? const {};
    final names = switch (rule) {
      OcptConsistencyRule.duplicatePerson => const ['email', 'phone'],
      OcptConsistencyRule.duplicateLocation => const ['city'],
      _ => const <String>[],
    };
    final values = [
      for (final name in names)
        if ((fields[name] ?? '').trim().isNotEmpty) fields[name]!.trim(),
    ];

    return values.isEmpty ? null : values.join(' · ');
  }

  /// Get the request to bring the row [row] of the alert [alert] into view, or null when the row
  /// is edited in no mode.
  OcptConflictGoToRequest? goToOf(OcptConsistencyAlert alert, OcptRowKey row) {
    final place = state.report?.places[ocptPlaceKey(row.$1, row.$2)];
    final mode = place?.mode;
    if (place == null || mode == null) {
      return null;
    }

    return OcptConflictGoToRequest(
      tableName: row.$1,
      rowId: row.$2,
      conflictId: alert.key,
      mode: mode,
      steps: place.steps,
    );
  }

  /// Get the raw [value] of the column [dartColumnName] of the table of [row], as the conflicts
  /// show a value of that column: an amount in the project's currency, a date in the locale's way.
  String _value(OcptRowKey? row, String dartColumnName, String? value) => ocptFormatFieldValue(
    tableName: row?.$1 ?? '',
    dartColumnName: dartColumnName,
    value: value == null ? null : (int.tryParse(value) ?? value),
    labels: _labels,
    referenceName: (tableName, rowId) => null,
    currencyCode: state.report?.currencyCode ?? 'EUR',
  );
}
