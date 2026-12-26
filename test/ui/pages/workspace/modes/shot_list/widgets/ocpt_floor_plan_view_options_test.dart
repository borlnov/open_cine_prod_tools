// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_cine_prod_tools/constants/ocpt_localizations_delegates.dart';
import 'package:open_cine_prod_tools/generated/l10n.dart';
import 'package:open_cine_prod_tools/types/ocpt_floor_plan_layer.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_view_options.dart';

/// Run the tests of the floor plans view options.
void main() {
  /// Mount the options, offering the metrics and the underlay removal only when asked to.
  Future<Tr> pump(
    WidgetTester tester, {
    required bool isMetricsOffered,
    VoidCallback? onUnderlayClearRequested,
  }) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [Tr.delegate, ...ocptDesignLocalizationsDelegates],
        supportedLocales: Tr.delegate.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: OcptFloorPlanViewOptions(
              hiddenLayers: const {},
              layerElementCounts: const {OcptFloorPlanLayer.set: 1},
              sequenceCameras: const [],
              hiddenCameraSymbolIds: const {},
              isOnionSkinPreviousShown: true,
              isOnionSkinNextShown: true,
              onionSkinOpacity: 0.4,
              isMetricsOffered: isMetricsOffered,
              isShowFieldOfViewShown: true,
              isUnderlayHidden: false,
              hasUnderlay: true,
              onLayerVisibilityToggled: (_) {},
              onCameraVisibilityToggled: (_) {},
              onOnionSkinToggled: (_) {},
              onOnionSkinOpacityChanged: (_) {},
              onMetricsToggled: isMetricsOffered ? () {} : null,
              onShowFieldOfViewToggled: () {},
              onUnderlayVisibilityToggled: () {},
              onUnderlayClearRequested: onUnderlayClearRequested,
            ),
          ),
        ),
      ),
    );
    return Tr.of(tester.element(find.byType(OcptFloorPlanViewOptions)));
  }

  testWidgets("offers the metrics and the underlay removal", (tester) async {
    final tr = await pump(tester, isMetricsOffered: true, onUnderlayClearRequested: () {});

    expect(find.text(tr.shotListFloorPlanMetricsToggleLabel), findsOneWidget);
    expect(find.byTooltip(tr.shotListFloorPlanClearUnderlayAction), findsOneWidget);
  });

  testWidgets("leaves out what it is not offered", (tester) async {
    final tr = await pump(tester, isMetricsOffered: false);

    expect(find.text(tr.shotListFloorPlanMetricsToggleLabel), findsNothing);
    expect(find.byTooltip(tr.shotListFloorPlanMetricsHelpAction), findsNothing);
    expect(find.byTooltip(tr.shotListFloorPlanClearUnderlayAction), findsNothing);
    expect(find.text(tr.shotListFloorPlanFieldOfViewToggleLabel), findsOneWidget);
    expect(find.text(tr.shotListFloorPlanUnderlayRowLabel), findsOneWidget);
  });
}
