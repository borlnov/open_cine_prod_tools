// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_centre_view.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_reload_scope.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/shot_list_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_set_tabs.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_floor_plan_underlay_move_handle.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/shot_list/widgets/ocpt_shot_list_sequence_body.dart';

import '../../../../../ocpt_result_expectations.dart';
import 'shot_list_mode_scenarios_test_doubles.dart';

/// Run the tests of what the wide floor plan editor does when the set it shows changes.
void main() {
  final harness = ShotListScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Get the mode bloc of the mounted mode.
  OcptShotListBloc modeBlocOf(WidgetTester tester) =>
      tester.element(find.byType(OcptShotListSequenceBody)).read<OcptShotListBloc>();

  /// Give the set [setId] an underlay of 6 by 4 metres at the origin.
  Future<void> seedUnderlay(String setId) async => harness.projectsManager.floorPlanService
      .setSetUnderlay(
        database: harness.database,
        setId: setId,
        path: "/nowhere/plan.png",
        xM: 0,
        yM: 0,
        widthM: 6,
        heightM: 4,
      )
      .okOrFail;

  /// Seed two shots and the sets `KITCHEN` and `GARDEN`, each with an underlay, mount the wide
  /// editor and return their ids, the one it shows first first.
  Future<List<String>> seedAndMount(WidgetTester tester) async {
    await harness.seedShots(2);
    final kitchenId = await harness.seedLinkedSet("KITCHEN");
    final gardenId = await harness.seedLinkedSet("GARDEN");
    await seedUnderlay(kitchenId);
    await seedUnderlay(gardenId);
    await harness.propertiesManager.shotListLastCentreView.store(OcptShotListCentreView.floorPlans);
    await harness.mount(tester, size: const Size(1800, 1000));
    return modeBlocOf(tester).state.selectedSetId == kitchenId
        ? [kitchenId, gardenId]
        : [gardenId, kitchenId];
  }

  testWidgets("an underlay drag ends with its set, and writes nothing to the next one", (
    tester,
  ) async {
    final ids = await seedAndMount(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(OcptFloorPlanUnderlayMoveHandle)),
    );
    await gesture.moveBy(const Offset(40, 0));
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();

    await harness.projectsManager.locationsService
        .removeSceneFromSet(
          database: harness.database,
          sceneId: (await harness.sceneIds()).first,
          setId: ids.first,
        )
        .okOrFail;
    await modeBlocOf(tester).reload(OcptShotListReloadScope.values.toSet());
    await tester.pumpAndSettle();
    await gesture.moveBy(const Offset(40, 0));
    await gesture.up();
    await tester.pumpAndSettle();

    final next = (await harness.readFloorPlans()).setsById[ids.last]!;
    expect(modeBlocOf(tester).state.selectedSetId, ids.last);
    expect(
      [next.underlayXM, next.underlayYM, next.underlayWidthM, next.underlayHeightM],
      [0, 0, 6, 4],
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets("the arrow keys still walk the shots after a set is picked by its tab", (
    tester,
  ) async {
    await seedAndMount(tester);
    final name = modeBlocOf(tester).state.selectedSet!.name == "KITCHEN" ? "GARDEN" : "KITCHEN";
    await tester.tap(
      find.descendant(of: find.byType(OcptFloorPlanSetTabs), matching: find.text(name)),
    );
    await tester.pumpAndSettle();
    expect(modeBlocOf(tester).state.selectedSet!.name, name);
    final shot = modeBlocOf(tester).state.selectedShotId;

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();

    expect(modeBlocOf(tester).state.selectedShotId, isNot(shot));
  });
}
