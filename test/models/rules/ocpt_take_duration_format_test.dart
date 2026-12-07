// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_take_duration_format.dart';

/// Run the tests of the clock a take's time is read on.
void main() {
  test("a take under a minute reads as minutes and padded seconds", () {
    expect(ocptFormatTakeDuration(Duration.zero), "0:00");
    expect(ocptFormatTakeDuration(const Duration(seconds: 5)), "0:05");
    expect(ocptFormatTakeDuration(const Duration(seconds: 42)), "0:42");
  });

  test("minutes are not padded, and the hour only shows once it is reached", () {
    expect(ocptFormatTakeDuration(const Duration(minutes: 3, seconds: 7)), "3:07");
    expect(ocptFormatTakeDuration(const Duration(minutes: 59, seconds: 59)), "59:59");
    expect(ocptFormatTakeDuration(const Duration(hours: 1, minutes: 2, seconds: 3)), "1:02:03");
  });

  test("a fraction of a second is dropped and a negative time reads as zero", () {
    expect(ocptFormatTakeDuration(const Duration(milliseconds: 41999)), "0:41");
    expect(ocptFormatTakeDuration(const Duration(seconds: -4)), "0:00");
  });
}
