// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_shot_ops.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_check_reason.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_list_editable_field.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_sheet_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_sheet_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_shot_sheet_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

import 'on_set_scenarios_test_doubles.dart';

/// Run the tests of [OcptOnSetShotSheetBloc], event by event.
void main() {
  final harness = OnSetScenarioHarness();

  setUpAll(harness.setUpAll);
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  /// Wait for the first state of [bloc] matching [predicate], the current one included.
  Future<S> waitFor<S>(Bloc<Object?, S> bloc, bool Function(S) predicate) async {
    if (predicate(bloc.state)) {
      return bloc.state;
    }

    return bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 5));
  }

  /// Seed a day holding a planned shot and a shot added on set, then build the loaded mode bloc and
  /// the shot sheet view. Answers the ids of the planned and of the added shot.
  Future<(OcptOnSetBloc, OcptOnSetShotSheetBloc, String, String)> buildLoaded() async {
    final shotIds = await harness.seedShots(1);
    final dayId = await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    await harness.designate(dayId, shotIds.first);
    final addedId = await OcptOnSetShotOps.createShotOnSet(
      deviceId: () async => "device-a",
      database: harness.database,
      sceneId: (await harness.readShot(shotIds.first)).sceneId!,
      dayId: dayId,
      afterShotId: shotIds.first,
    );
    final modeBloc = OcptOnSetBloc(
      projectsManager: harness.projectsManager,
      propertiesManager: harness.propertiesManager,
      routerManager: harness.routerManager,
    );
    addTearDown(modeBloc.close);
    await waitFor<OcptOnSetState>(modeBloc, (state) => !state.isLoading);
    final bloc = OcptOnSetShotSheetBloc(
      modeBloc: modeBloc,
      projectsManager: harness.projectsManager,
    );
    addTearDown(bloc.close);

    return (modeBloc, bloc, shotIds.first, addedId!);
  }

  test("opening a sheet shows the panel, and closing writes what was typed", () async {
    final (modeBloc, bloc, plannedId, _) = await buildLoaded();

    bloc.add(OcptOnSetShotSheetOpenedEvent(shotId: plannedId));
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.panel == OcptOnSetPanel.shotSheet);
    bloc.add(
      OcptOnSetShotSheetFieldChangedEvent(
        shotId: plannedId,
        field: OcptShotListEditableField.cameraMove,
        value: "Dolly in",
      ),
    );
    bloc.add(const OcptOnSetShotSheetClosedEvent());
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.panel == OcptOnSetPanel.none);

    expect((await harness.readShot(plannedId)).cameraMove, "Dolly in");
    expect(bloc.state.pendingFields, isEmpty);
  });

  test("the without sound switch is written at once", () async {
    final (modeBloc, bloc, plannedId, _) = await buildLoaded();

    bloc.add(OcptOnSetShotSheetMosToggledEvent(shotId: plannedId));
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.plan!.shotsById[plannedId]!.isMos);

    expect((await harness.readShot(plannedId)).isMos, isTrue);
  });

  test("marking a shot added on set as complete clears the flag", () async {
    final (modeBloc, bloc, _, addedId) = await buildLoaded();
    expect((await harness.readShot(addedId)).checkReason, OcptShotCheckReason.addedOnSet);

    bloc.add(OcptOnSetShotSheetCompletedEvent(shotId: addedId));
    await waitFor<OcptOnSetState>(modeBloc, (state) => !state.plan!.shotsById[addedId]!.needsCheck);

    final shot = await harness.readShot(addedId);
    expect(shot.needsCheck, isFalse);
    expect(shot.checkReason, isNull);
  });

  test("a planned shot is not completed, since it carries no flag", () async {
    final (_, bloc, plannedId, _) = await buildLoaded();

    bloc.add(OcptOnSetShotSheetCompletedEvent(shotId: plannedId));
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(bloc.state.hasWriteError, isFalse);
    expect((await harness.readShot(plannedId)).needsCheck, isFalse);
  });

  test("the sheet closes when its shot is deleted", () async {
    final (modeBloc, bloc, _, addedId) = await buildLoaded();
    bloc.add(OcptOnSetShotSheetOpenedEvent(shotId: addedId));
    await waitFor<OcptOnSetShotSheetState>(bloc, (state) => state.openedShotId == addedId);
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.panel == OcptOnSetPanel.shotSheet);

    final deleted = await harness.projectsManager.shotListService.deleteShot(
      database: harness.database,
      shotId: addedId,
    );
    expect(deleted.isSuccess, isTrue);
    await modeBloc.reload({OcptOnSetReloadScope.plan});
    await waitFor<OcptOnSetShotSheetState>(bloc, (state) => state.openedShotId == null);

    await waitFor<OcptOnSetState>(modeBloc, (state) => state.panel == OcptOnSetPanel.none);
  });
}
