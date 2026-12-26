// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/models/ocpt_workspace_reveal_request.dart';
import 'package:open_cine_prod_tools/types/ocpt_resources_tab.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/resources_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/resources/widgets/ocpt_resources_list_panel.dart';

import 'resources_mode_scenarios_test_doubles.dart';

/// Run the tests of the resources mode on a phone.
void main() {
  final harness = ResourcesScenarioHarness();
  const phone = Size(600, 960);

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Press the system back and settle.
  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  /// The list, as it is shown in its drawer.
  final list = find.byType(OcptResourcesListPanel);

  testWidgets("opens on its list, a record showing its sheet and back the list", (tester) async {
    await harness.seedPerson("Alice");
    await harness.mount(tester, size: phone);
    expect(list, findsOneWidget);

    await harness.tap(tester, harness.inList(find.text("Alice")));

    expect(list, findsNothing);
    expect(harness.editableFields(), findsWidgets);

    await back(tester);

    expect(list, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("stays on its list through a change of tab and a search", (tester) async {
    await harness.seedPerson("Alice");
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);

    await harness.openTab(tester, tr.resourcesTabRoles);
    expect(list, findsOneWidget);

    await harness.openTab(tester, tr.resourcesTabPeople);
    await harness.tap(tester, find.byTooltip(tr.resourcesToggleSearchTooltip));
    await harness.type(tester, harness.inList(harness.editableFields()).first, "ali");

    expect(list, findsOneWidget);
    expect(harness.inList(find.text("Alice")), findsOneWidget);
  });

  testWidgets("gives its list back once the versions are closed", (tester) async {
    await harness.seedPerson("Alice");
    await harness.mount(tester, size: phone);
    await harness.openVersions(tester);
    expect(list, findsNothing);

    await back(tester);

    expect(list, findsOneWidget);
  });

  testWidgets("gives its list back once the sheet of the versions is dragged shut", (tester) async {
    await harness.seedPerson("Alice");
    await harness.mount(tester, size: phone);
    await harness.openVersions(tester);

    await tester.fling(find.byKey(const Key("workspace-sheet-handle")), const Offset(0, 900), 2000);
    await tester.pumpAndSettle();

    expect(list, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("shows the sheet of a record created from the list", (tester) async {
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);

    await harness.tap(tester, find.text(tr.resourcesAddPersonAction));

    expect(list, findsNothing);
    expect(await harness.readPeople(), hasLength(1));
    expect(harness.editableFields(), findsWidgets);
  });

  testWidgets("goes back to the list once the record is deleted", (tester) async {
    await harness.seedPerson("Alice");
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);
    await harness.tap(tester, harness.inList(find.text("Alice")));

    await harness.tapScrolled(tester, find.text(tr.resourcesDeletePersonAction));
    await harness.confirmDialog(tester, tr.resourcesDeleteConfirmDeleteAction);

    expect(list, findsOneWidget);
    expect(await harness.readPeople(), isEmpty);
  });

  testWidgets("shows the sheet asked for from another mode, not the list", (tester) async {
    final personId = await harness.seedPerson("Alice");

    await harness.mount(
      tester,
      size: phone,
      mode: OcptResourcesMode(
        revealRequest: OcptResourcesRevealRequest(tab: OcptResourcesTab.people, recordId: personId),
      ),
    );

    expect(list, findsNothing);
    expect(harness.editableFields(), findsWidgets);
  });

  testWidgets("keeps what was typed in a sheet before going back to the list", (tester) async {
    await harness.seedPerson("Alice");
    await harness.mount(tester, size: phone);
    final tr = harness.trOf(tester);
    await harness.tap(tester, harness.inList(find.text("Alice")));

    await harness.type(tester, harness.fieldHinted(tr.resourcesLastNameHint), "Martin");
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(list, findsOneWidget);
    await harness.unmount(tester);

    expect((await harness.readPeople()).single.lastName, "Martin");
  });
}
