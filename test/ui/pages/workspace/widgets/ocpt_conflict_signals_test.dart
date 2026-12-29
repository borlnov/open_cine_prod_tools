// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_phone_mode_order.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_mode_switcher.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_right_dock_tab_label.dart';

import 'ocpt_conflicts_test_doubles.dart';

/// Run the tests of the small signals that tell a mode has open conflicts.
void main() {
  testWidgets('the mode switcher puts a dot on each mode with an open conflict only', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      wrapWithConflicts(
        OcptWorkspaceModeSwitcher(
          activeMode: OcptWorkspaceMode.screenplay,
          onModeSelected: (_) {},
          phoneModeOrder: ocptClassicPhoneModeOrder,
          onPhoneModeOrderRequested: () {},
          openConflictCounts: const {OcptWorkspaceMode.screenplay: 2, OcptWorkspaceMode.budget: 0},
        ),
        width: 1200,
      ),
    );

    final dots = find.byWidgetPredicate(
      (widget) =>
          widget is Container &&
          widget.decoration is BoxDecoration &&
          (widget.decoration! as BoxDecoration).shape == BoxShape.circle &&
          widget.constraints?.maxWidth == 8,
    );
    expect(dots, findsOneWidget);
  });

  testWidgets('the mode switcher names the count of open conflicts in the tooltip', (tester) async {
    tester.view.physicalSize = const Size(1200, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      wrapWithConflicts(
        OcptWorkspaceModeSwitcher(
          activeMode: OcptWorkspaceMode.screenplay,
          onModeSelected: (_) {},
          phoneModeOrder: ocptClassicPhoneModeOrder,
          onPhoneModeOrderRequested: () {},
          openConflictCounts: const {OcptWorkspaceMode.shotList: 3},
        ),
        width: 1200,
      ),
    );

    final tr = Tr.of(tester.element(find.byType(OcptWorkspaceModeSwitcher)));
    final tooltips = tester.widgetList<Tooltip>(find.byType(Tooltip)).map((tip) => tip.message);
    expect(tooltips, contains(endsWith(tr.conflictsModeDotTooltip(3))));
  });

  testWidgets('a dock tab label shows its count, and none at zero', (tester) async {
    await tester.pumpWidget(
      wrapWithConflicts(
        Column(
          children: [
            OcptRightDockTabLabel(label: 'A', isActive: true, onTap: () {}, badgeCount: 3),
            OcptRightDockTabLabel(label: 'B', isActive: false, onTap: () {}),
          ],
        ),
      ),
    );

    expect(find.text('3'), findsOneWidget);
    expect(find.text('0'), findsNothing);
  });
}
