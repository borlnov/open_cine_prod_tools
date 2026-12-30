// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/models/rules/ocpt_phone_mode_order.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_mode_entry.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_mode_order_sheet.dart';

import '../../../widgets/ocpt_popup_dialog_test_doubles.dart';

/// Run the tests of [OcptWorkspaceModeOrderSheet].
void main() {
  const screenplay = OcptWorkspaceMode.screenplay;
  const schedule = OcptWorkspaceMode.schedule;
  const onSet = OcptWorkspaceMode.onSet;
  const production = OcptWorkspaceMode.production;
  const breakdown = OcptWorkspaceMode.breakdown;
  const shotList = OcptWorkspaceMode.shotList;
  const resources = OcptWorkspaceMode.resources;
  const budget = OcptWorkspaceMode.budget;

  late PoppingRouterManager router;
  late List<List<OcptWorkspaceMode>?> changes;

  setUpAll(() => OcptGlobalManager.instance);

  setUp(() async {
    router = await registerPoppingRouter();
    changes = [];
  });

  Future<void> open(
    WidgetTester tester, {
    Size size = phoneSize,
    List<OcptWorkspaceMode> order = ocptClassicPhoneModeOrder,
  }) => openFromButton(
    tester,
    size: size,
    router: router,
    onPressed: (context) =>
        OcptWorkspaceModeOrderSheet.show(context, order: order, onChanged: changes.add),
  );

  Tr trOf(WidgetTester tester) => Tr.of(tester.element(find.byType(OcptWorkspaceModeOrderSheet)));

  /// Move the row at [from] to [to], the rows holding the two headings among the modes.
  Future<void> move(WidgetTester tester, int from, int to) async {
    tester.widget<ReorderableListView>(find.byType(ReorderableListView)).onReorderItem!(from, to);
    await tester.pumpAndSettle();
  }

  testWidgets('names the two parts, the fourth mode closing the bar', (tester) async {
    await open(tester);

    final tr = trOf(tester);
    final top = tester.getTopLeft(find.text(tr.workspaceModeOrderInBarHeading)).dy;
    final more = tester.getTopLeft(find.text(tr.workspaceModeOrderInMoreHeading)).dy;
    final fourth = tester.getTopLeft(find.text(tr.workspaceModeProduction)).dy;
    final fifth = tester.getTopLeft(find.text(tr.workspaceModeBreakdown)).dy;
    expect(top, lessThan(fourth));
    expect(fourth, lessThan(more));
    expect(more, lessThan(fifth));
    expect(find.text(tr.workspaceModeOrderExplanation), findsOneWidget);
  });

  testWidgets('dragging a mode to the top reports the new order', (tester) async {
    await open(tester);
    final tr = trOf(tester);

    final handle = find.descendant(
      of: find.widgetWithText(ListTile, tr.workspaceModeBudget),
      matching: find.byIcon(Icons.drag_handle),
    );
    final distance =
        tester.getCenter(handle).dy - tester.getCenter(find.text(tr.workspaceModeScreenplay)).dy;
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump();
    for (var step = 0; step < 10; step++) {
      await gesture.moveBy(Offset(0, -(distance + 40) / 10));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    expect(changes, [
      [budget, screenplay, schedule, onSet, production, breakdown, shotList, resources],
    ]);
  });

  testWidgets('crossing into the bar sends the fourth mode to More', (tester) async {
    await open(tester);

    await move(tester, 6, 5);

    expect(changes.single, [
      screenplay,
      schedule,
      onSet,
      breakdown,
      production,
      shotList,
      resources,
      budget,
    ]);
  });

  testWidgets('crossing into More brings the fifth mode into the bar', (tester) async {
    await open(tester);

    await move(tester, 4, 5);

    expect(changes.single, [
      screenplay,
      schedule,
      onSet,
      breakdown,
      production,
      shotList,
      resources,
      budget,
    ]);
  });

  testWidgets('a move that changes nothing reports nothing', (tester) async {
    await open(tester);

    await move(tester, 2, 2);

    expect(changes, isEmpty);
  });

  testWidgets('the classic order is offered only when it is not the one shown', (tester) async {
    await open(tester);
    final tr = trOf(tester);
    expect(find.text(tr.workspaceModeOrderClassicAction), findsNothing);

    await move(tester, 8, 1);
    await tester.tap(find.text(tr.workspaceModeOrderClassicAction));
    await tester.pumpAndSettle();

    expect(changes.last, isNull);
    expect(find.text(tr.workspaceModeOrderClassicAction), findsNothing);
    expect(
      tester.getTopLeft(find.text(tr.workspaceModeScreenplay)).dy,
      lessThan(tester.getTopLeft(find.text(tr.workspaceModeSchedule)).dy),
    );
  });

  testWidgets('moving a mode back to the classic order reports that none is chosen', (
    tester,
  ) async {
    await open(tester);

    await move(tester, 1, 2);
    await move(tester, 2, 1);

    expect(changes, [
      [schedule, screenplay, onSet, production, breakdown, shotList, resources, budget],
      null,
    ]);
  });

  testWidgets('Done only closes the sheet', (tester) async {
    await open(tester);
    final tr = trOf(tester);

    await tester.tap(find.text(tr.workspaceModeOrderDoneAction));
    await tester.pumpAndSettle();

    expect(find.byType(OcptWorkspaceModeOrderSheet), findsNothing);
    expect(changes, isEmpty);
  });

  for (final size in const [Size(320, 480), desktopSize]) {
    testWidgets('fits a window of ${size.width.toInt()} by ${size.height.toInt()}', (tester) async {
      await open(tester, size: size, order: ocptPhoneModeOrderOf([budget]));

      expect(tester.takeException(), isNull);
      expect(find.text(ocptWorkspaceModeLabel(trOf(tester), budget)), findsOneWidget);
    });
  }
}
