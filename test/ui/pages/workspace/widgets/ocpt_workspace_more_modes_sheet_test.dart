// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/managers/ocpt_global_manager.dart';
import 'package:open_cine_prod_tools/types/ocpt_workspace_mode.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_mode_entry.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/widgets/ocpt_workspace_more_modes_sheet.dart';

import '../../../widgets/ocpt_popup_dialog_test_doubles.dart';

/// Run the tests of [OcptWorkspaceMoreModesSheet].
void main() {
  const modes = [OcptWorkspaceMode.shotList, OcptWorkspaceMode.resources, OcptWorkspaceMode.budget];
  late PoppingRouterManager router;
  late List<OcptMoreModesAnswer?> answers;

  setUpAll(() => OcptGlobalManager.instance);

  setUp(() async {
    router = await registerPoppingRouter();
    answers = [];
  });

  Future<void> open(WidgetTester tester, Size size) => openFromButton(
    tester,
    size: size,
    router: router,
    onPressed: (context) async => answers.add(
      await OcptWorkspaceMoreModesSheet.show(
        context,
        modes: modes,
        activeMode: OcptWorkspaceMode.budget,
        openConflictCounts: const {OcptWorkspaceMode.resources: 2},
      ),
    ),
  );

  for (final size in const [Size(320, 480), phoneSize, desktopSize]) {
    testWidgets('lists the modes it is given at ${size.width.toInt()} px', (tester) async {
      await open(tester, size);

      expect(tester.takeException(), isNull);
      final tr = Tr.of(tester.element(find.byType(OcptWorkspaceMoreModesSheet)));
      expect(find.text(tr.workspaceModeOtherModesTitle), findsOneWidget);
      expect(find.byType(OcptWorkspaceModeEntry), findsNWidgets(3));
      for (final mode in modes) {
        expect(find.text(ocptWorkspaceModeLabel(tr, mode)), findsOneWidget);
      }
      expect(find.text(tr.workspaceModeChooseOrderAction), findsOneWidget);
    });
  }

  testWidgets('marks the active mode and the one holding conflicts', (tester) async {
    await open(tester, phoneSize);

    final entries = tester
        .widgetList<OcptWorkspaceModeEntry>(find.byType(OcptWorkspaceModeEntry))
        .toList();
    expect([for (final entry in entries) entry.isActive], [false, false, true]);
    expect([for (final entry in entries) entry.openConflictCount], [0, 2, 0]);
  });

  testWidgets('answers the picked mode', (tester) async {
    await open(tester, phoneSize);
    final tr = Tr.of(tester.element(find.byType(OcptWorkspaceMoreModesSheet)));

    await tester.tap(find.text(tr.workspaceModeResources));
    await tester.pumpAndSettle();

    expect(answers.single, isA<OcptMoreModesPicked>());
    expect((answers.single! as OcptMoreModesPicked).mode, OcptWorkspaceMode.resources);
  });

  testWidgets('answers that the order was asked for', (tester) async {
    await open(tester, phoneSize);
    final tr = Tr.of(tester.element(find.byType(OcptWorkspaceMoreModesSheet)));

    await tester.tap(find.text(tr.workspaceModeChooseOrderAction));
    await tester.pumpAndSettle();

    expect(answers.single, isA<OcptMoreModesOrderRequested>());
  });
}
