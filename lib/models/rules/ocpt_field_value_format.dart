// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

import 'package:open_cine_prod_tools/models/rules/ocpt_day_minute.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_field_value_kind.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_percent_permille.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_stored_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_weekday_mask.dart';

/// What a reference names, as far as this replica knows: the words of the row, and whether it is
/// deleted. Null stands for a row this replica does not hold.
typedef OcptFieldReferenceName = ({String name, bool isDeleted})?;

/// The words and the formatting a value is shown with, handed in by the mode that resolved them so
/// that nothing here sees a `Tr`.
class OcptFieldValueLabels {
  /// What an empty value is shown as.
  final String empty;

  /// What a true boolean is shown as.
  final String yes;

  /// What a false boolean is shown as.
  final String no;

  /// What follows the name of a reference to a deleted row of a table, e.g. `(deleted)`, agreeing
  /// with the kind of object the table holds.
  final String Function(String tableName) deletedSuffix;

  /// What a reference to a row of a table this replica does not hold is shown as, agreeing with
  /// the kind of object the table holds (an empty name for a column that names no table).
  final String Function(String tableName) unknownReference;

  /// The names of the seven days of the week, Monday first.
  final List<String> weekdayNames;

  /// What a mask holding every day of the week is shown as.
  final String everyDay;

  /// Format a calendar date.
  final String Function(DateTime date) formatDate;

  /// Format an amount of money given in cents of the currency whose code comes second.
  final String Function(num cents, String currencyCode) formatMoney;

  /// Format a plain number (a quantity, a distance, a rate), with no unit.
  final String Function(num value) formatNumber;

  /// Resolve the word of the stored name (third argument) of the enumeration held by a column (the
  /// table, then the Dart spelling of the column), or null when this build does not know that name.
  final String? Function(String tableName, String dartColumnName, String raw) enumLabel;

  /// Resolve the word of a crew position from its id, or null when it is not a known one.
  final String? Function(String positionId) crewPositionLabel;

  /// Class constructor
  const OcptFieldValueLabels({
    required this.empty,
    required this.yes,
    required this.no,
    required this.deletedSuffix,
    required this.unknownReference,
    required this.weekdayNames,
    required this.everyDay,
    required this.formatDate,
    required this.formatMoney,
    required this.formatNumber,
    required this.enumLabel,
    required this.crewPositionLabel,
  });
}

/// Get the raw SQL cell [value] of the column [dartColumnName] of the table [tableName] as a
/// person reads it.
///
/// [referenceName] resolves the row a reference names, [currencyCode] is the project's currency.
/// A value of the wrong shape (a text where a number is expected, an enumeration name this build
/// does not know) is shown as its own text rather than refused: a newer build may write what this
/// one cannot word, and the card must still say something.
String ocptFormatFieldValue({
  required String tableName,
  required String dartColumnName,
  required Object? value,
  required OcptFieldValueLabels labels,
  required OcptFieldReferenceName Function(String tableName, String rowId) referenceName,
  required String currencyCode,
}) {
  if (value == null || (value is String && value.isEmpty)) {
    return labels.empty;
  }

  final spec = ocptFieldValueSpecOf(tableName, dartColumnName);
  final number = value is num ? value : (value is String ? num.tryParse(value) : null);
  final shown = switch (spec.kind) {
    OcptFieldValueKind.text => _plain(value),
    OcptFieldValueKind.integer => number == null ? null : '${number.round()}',
    OcptFieldValueKind.decimal => number == null ? null : labels.formatNumber(number),
    OcptFieldValueKind.date => _date(value, labels),
    OcptFieldValueKind.minuteOfDay => number == null ? null : ocptFormatDayMinute(number.toInt()),
    OcptFieldValueKind.minutes => number == null ? null : ocptFormatMinuteDuration(number.toInt()),
    OcptFieldValueKind.durationMs => number == null ? null : _duration(number.toInt()),
    OcptFieldValueKind.cents => number == null ? null : labels.formatMoney(number, currencyCode),
    OcptFieldValueKind.milliCents =>
      number == null ? null : labels.formatMoney(number / 1000, currencyCode),
    OcptFieldValueKind.quantityMilli => number == null ? null : labels.formatNumber(number / 1000),
    OcptFieldValueKind.basisPoints =>
      number == null ? null : '${labels.formatNumber(number / 100)} %',
    OcptFieldValueKind.permille =>
      number == null ? null : '${ocptPermillePercentTextOf(number.toInt())} %',
    OcptFieldValueKind.kmMilli =>
      number == null ? null : '${labels.formatNumber(number / 1000)} km',
    OcptFieldValueKind.boolean =>
      value == true || value == 1 ? labels.yes : (value == false || value == 0 ? labels.no : null),
    OcptFieldValueKind.weekdays => number == null ? null : _weekdays(number.toInt(), labels),
    OcptFieldValueKind.enumeration =>
      value is String ? labels.enumLabel(tableName, dartColumnName, value) : null,
    OcptFieldValueKind.crewPosition =>
      value is String ? (labels.crewPositionLabel(value) ?? value) : null,
    OcptFieldValueKind.reference =>
      value is String ? _reference(value, spec.referencedTable, referenceName, labels) : null,
  };

  return shown ?? _plain(value);
}

/// Get the calendar day [value] stands for, the text a day column stores (in this build's form or
/// an earlier one's) or the seconds since the epoch, or null when it is neither. Every column of
/// this kind holds a day, so a text is read as the day it names and never through its zone.
String? _date(Object value, OcptFieldValueLabels labels) {
  final date = value is String
      ? (ocptDayOfStoredText(value) ?? DateTime.tryParse(value)?.toLocal())
      : (value is num ? DateTime.fromMillisecondsSinceEpoch(value.toInt() * 1000) : null);

  return date == null ? null : labels.formatDate(date);
}

/// Get [value] as the text it is, a blob as its size.
String _plain(Object value) => value is Uint8List ? '${value.length} B' : '$value';

/// Get [milliseconds] as `mm:ss`.
String _duration(int milliseconds) {
  final seconds = (milliseconds / Duration.millisecondsPerSecond).round();
  final minutes = seconds ~/ Duration.secondsPerMinute;

  return '${minutes.toString().padLeft(2, '0')}:'
      '${(seconds % Duration.secondsPerMinute).toString().padLeft(2, '0')}';
}

/// Get the days of [mask] as their names, or [OcptFieldValueLabels.everyDay] for the whole week.
String _weekdays(int mask, OcptFieldValueLabels labels) {
  if (ocptWeekdayMaskCoversEveryDay(mask)) {
    return labels.everyDay;
  }

  return [
    for (final weekday in ocptWeekdays)
      if (ocptWeekdayMaskContains(mask, weekday) && weekday - 1 < labels.weekdayNames.length)
        labels.weekdayNames[weekday - 1],
  ].join(', ');
}

/// Get the name of the row [id] of [table], told as deleted when it is, or as unknown when this
/// replica does not hold it.
String _reference(
  String id,
  String? table,
  OcptFieldReferenceName Function(String tableName, String rowId) referenceName,
  OcptFieldValueLabels labels,
) {
  final target = table == null ? null : referenceName(table, id);
  if (target == null) {
    return labels.unknownReference(table ?? '');
  }

  return target.isDeleted ? '${target.name} ${labels.deletedSuffix(table!)}' : target.name;
}
