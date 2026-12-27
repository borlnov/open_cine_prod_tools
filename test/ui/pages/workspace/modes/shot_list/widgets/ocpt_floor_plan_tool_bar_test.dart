// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_tool.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_tool_bar.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_viewport_controller.dart';
import 'package:open_cine_prod_tools/ui/widgets/ocpt_import_progress.dart';

/// Run the tests of [OcptFloorPlanToolBar].
void main() {
  testWidgets("while an underlay is imported, its action shows it and does nothing", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final viewport = OcptFloorPlanViewportController(zoom: 1);
    addTearDown(viewport.dispose);
    var imports = 0;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
        supportedLocales: Tr.delegate.supportedLocales,
        home: Scaffold(
          body: OcptFloorPlanToolBar(
            activeTool: OcptFloorPlanTool.select,
            viewportController: viewport,
            isReadOnly: false,
            hasUnderlay: false,
            onToolSelected: (_) {},
            onUnderlayImportRequested: () => imports++,
            isUnderlayImporting: true,
            onZoomSettled: (_) {},
            onRecenterRequested: () {},
          ),
        ),
      ),
    );

    expect(find.byType(OcptImportProgress), findsOneWidget);
    expect(find.byIcon(Icons.image_outlined), findsNothing);
    await tester.tap(find.byType(OcptImportProgress), warnIfMissed: false);
    await tester.pump();

    expect(imports, 0);
  });
}
