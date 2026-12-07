// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/ocpt_shooting_day.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_on_set_day.dart';
import 'package:open_cine_prod_tools/types/ocpt_shooting_day_status.dart';

/// Build a day on [date], called [id].
OcptShootingDay _day(String id, DateTime date) => OcptShootingDay(
  id: id,
  date: date,
  dayNumber: 1,
  status: OcptShootingDayStatus.planned,
  crewNote: "",
  weatherNote: "",
  notes: "",
);

/// Run the tests of the on-set day rules.
void main() {
  final now = DateTime(2026, 6, 10, 14, 30);

  group("ocptOnSetDefaultDay", () {
    test("is null for a project with no day", () {
      expect(ocptOnSetDefaultDay(const [], now), isNull);
    });

    test("prefers the day dated today, whatever the hour stored", () {
      final days = [
        _day("past", DateTime(2026, 6, 9)),
        _day("later", DateTime(2026, 6, 11)),
        _day("today", DateTime(2026, 6, 10, 8)),
      ];

      expect(ocptOnSetDefaultDay(days, now)!.id, "today");
    });

    test("falls back to the next day to come, whatever the order given", () {
      final days = [
        _day("far", DateTime(2026, 7)),
        _day("past", DateTime(2026, 6, 9)),
        _day("next", DateTime(2026, 6, 12)),
      ];

      expect(ocptOnSetDefaultDay(days, now)!.id, "next");
    });

    test("falls back to the last day shot when nothing is to come", () {
      final days = [_day("older", DateTime(2026, 5)), _day("last", DateTime(2026, 6, 9))];

      expect(ocptOnSetDefaultDay(days, now)!.id, "last");
    });
  });
}
