// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/budget/widgets/ocpt_budget_view_scroller.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_object_reveal_host.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_anchor.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_reveal_scroll_target.dart';

import '../../../widgets/ocpt_reveal_test_doubles.dart';

/// Run the tests of a row revealed in a budget view which scrolls as a whole around its list.
void main() {
  for (final row in [20, 59]) {
    testWidgets("the row $row is shown whole in a short view on a phone", (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // As short as a view under the sheet at half height.
      const viewKey = Key("view");
      final child = SizedBox(
        key: viewKey,
        child: OcptBudgetViewScroller(
          clearance: 72,
          keepsFoot: true,
          child: Column(
            children: [
              const SizedBox(height: 40),
              Expanded(
                child: OcptRevealScrollTarget(
                  indexOf: (tableName, rowId) => int.parse(rowId),
                  builder: (context, controller) => ListView.builder(
                    controller: controller,
                    itemCount: 60,
                    itemBuilder: (context, index) => OcptRevealAnchor(
                      tableName: "rows",
                      rowId: "$index",
                      child: SizedBox(height: 40, child: Text("Row $index")),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 60),
            ],
          ),
        ),
      );

      await tester.pumpWidget(
        wrapInRevealHost(revealRequestFor("rows", "$row"), child, width: 390, height: 260),
      );
      await tester.pumpAndSettle();

      final view = tester.getRect(find.byKey(viewKey));
      final shown = tester.getRect(find.text("Row $row"));
      expect(shown.top, greaterThanOrEqualTo(view.top - 0.5));
      expect(shown.bottom, lessThanOrEqualTo(view.bottom + 0.5));
      await tester.pump(OcptObjectRevealHost.ticketLifetime);
    });
  }
}
