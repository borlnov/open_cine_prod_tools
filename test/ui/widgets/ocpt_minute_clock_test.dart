// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_minute_clock.dart';

/// Run the tests of [OcptMinuteClock].
void main() {
  testWidgets('builds again at the minute boundary, and again at the next one', (tester) async {
    var now = DateTime(2026, 3, 12, 17, 59, 40);
    await tester.pumpWidget(
      OcptMinuteClock(
        clock: () => now,
        builder: (context, time) =>
            Text('${time.hour}:${time.minute}', textDirection: TextDirection.ltr),
      ),
    );
    expect(find.text('17:59'), findsOneWidget);

    now = DateTime(2026, 3, 12, 18);
    await tester.pump(const Duration(seconds: 19));
    expect(find.text('17:59'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('18:0'), findsOneWidget);

    now = DateTime(2026, 3, 12, 18, 1);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('18:1'), findsOneWidget);
  });

  testWidgets('keeps no timer once it left the tree', (tester) async {
    await tester.pumpWidget(OcptMinuteClock(builder: (context, now) => const SizedBox()));
    await tester.pumpWidget(const SizedBox());

    expect(tester.binding.transientCallbackCount, 0);
    // The binding itself fails the test if a timer is still pending at its end.
  });
}
