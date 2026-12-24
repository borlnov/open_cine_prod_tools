// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:open_cine_prod_tools/models/ocpt_element.dart';
import 'package:open_cine_prod_tools/types/ocpt_element_source_kind.dart';

/// Where an element stands against the time it has to go back.
enum OcptElementReturnState {
  /// Nothing has to go back: no date, already returned, or neither rented nor borrowed.
  none,

  /// It goes back on a later day.
  later,

  /// It goes back today, and its hour, when one is said, has not come yet.
  today,

  /// Its hour, or with none its day, has passed.
  overdue,
}

/// Get where [element] stands against its return at [now], read on the same wall clock as the date
/// and the minute the element holds.
///
/// The date is kept when an element stops being rented or borrowed, but says nothing then.
OcptElementReturnState ocptElementReturnStateOf(OcptElement element, DateTime now) {
  final date = element.returnDate;
  final isLent =
      element.sourceKind == OcptElementSourceKind.rented ||
      element.sourceKind == OcptElementSourceKind.borrowed;
  if (date == null || element.isReturned || !isLent) {
    return OcptElementReturnState.none;
  }

  final day = DateTime(date.year, date.month, date.day);
  final today = DateTime(now.year, now.month, now.day);
  if (day.isAfter(today)) {
    return OcptElementReturnState.later;
  }
  if (day.isBefore(today)) {
    return OcptElementReturnState.overdue;
  }

  final minute = element.returnMinute;

  return minute != null && now.hour * 60 + now.minute >= minute
      ? OcptElementReturnState.overdue
      : OcptElementReturnState.today;
}

/// Get the elements of [elements] that go back today or are overdue at [now], by date, then by
/// hour, those with none last, then by name.
List<OcptElement> ocptElementsToReturn(Iterable<OcptElement> elements, DateTime now) {
  int dayOf(DateTime date) => date.year * 10000 + date.month * 100 + date.day;
  // Past the last minute of a day, so that an element with no hour comes after those with one.
  int minuteOf(OcptElement element) => element.returnMinute ?? Duration.minutesPerDay;

  return [
    for (final element in elements)
      if (ocptElementReturnStateOf(element, now)
          case OcptElementReturnState.today || OcptElementReturnState.overdue)
        element,
  ]..sort((a, b) {
    final byDay = dayOf(a.returnDate!).compareTo(dayOf(b.returnDate!));
    if (byDay != 0) {
      return byDay;
    }
    final byMinute = minuteOf(a).compareTo(minuteOf(b));
    if (byMinute != 0) {
      return byMinute;
    }
    final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());

    return byName != 0 ? byName : a.id.compareTo(b.id);
  });
}
