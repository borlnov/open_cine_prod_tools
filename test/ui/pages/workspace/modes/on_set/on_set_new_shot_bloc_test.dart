// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>
//
// SPDX-License-Identifier: Apache-2.0

import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_cine_prod_tools/managers/projects/services/ocpt_on_set_shot_ops.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_panel.dart';
import 'package:open_cine_prod_tools/types/ocpt_on_set_reload_scope.dart';
import 'package:open_cine_prod_tools/types/ocpt_shot_check_reason.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_bloc.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_event.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_new_shot_state.dart';
import 'package:open_cine_prod_tools/ui/pages/workspace/modes/on_set/on_set_state.dart';

import 'on_set_scenarios_test_doubles.dart';

/// Run the tests of [OcptOnSetNewShotBloc], event by event.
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

  /// Seed a day with [count] shots, the first being shot, then build the loaded mode bloc, its new
  /// shot view and the clock the view reads.
  Future<(OcptOnSetBloc, OcptOnSetNewShotBloc, String, List<String>, List<DateTime>)> buildLoaded({
    int count = 2,
  }) async {
    final shotIds = await harness.seedShots(count);
    final dayId = await harness.seedDayWithShots(DateTime(2099, 3), shotIds);
    await harness.designate(dayId, shotIds.first);
    final modeBloc = OcptOnSetBloc(
      projectsManager: harness.projectsManager,
      propertiesManager: harness.propertiesManager,
      routerManager: harness.routerManager,
    );
    addTearDown(modeBloc.close);
    await waitFor<OcptOnSetState>(modeBloc, (state) => !state.isLoading);
    final clock = [DateTime.utc(2099, 3, 1, 9)];
    final bloc = OcptOnSetNewShotBloc(
      modeBloc: modeBloc,
      projectsManager: harness.projectsManager,
      now: () => clock.first,
    );
    addTearDown(bloc.close);
    await waitFor<OcptOnSetNewShotState>(bloc, (state) => state.hasBaseline);

    return (modeBloc, bloc, dayId, shotIds, clock);
  }

  /// Add a shot to the first sequence as another device would, then let the mode read it.
  Future<String> addFromOtherDevice(OcptOnSetBloc modeBloc, String dayId) async {
    final sceneId = modeBloc.state.liveShot!.sceneId;
    final id = await OcptOnSetShotOps.createShotOnSet(
      deviceId: () async => "device-b",
      database: harness.database,
      sceneId: sceneId!,
      dayId: dayId,
      afterShotId: modeBloc.state.liveShot!.id,
    );
    await modeBloc.reload({OcptOnSetReloadScope.plan});

    return id!;
  }

  test("for later adds a flagged shot after the current one and keeps the current shot", () async {
    final (modeBloc, bloc, dayId, shotIds, _) = await buildLoaded();
    modeBloc.add(const OcptOnSetPanelToggledEvent(panel: OcptOnSetPanel.newShot));

    bloc.add(const OcptOnSetNewShotCreatedEvent(isShotNow: false));
    await waitFor<OcptOnSetNewShotState>(bloc, (state) => state.ownCreations.isNotEmpty);
    await waitFor<OcptOnSetState>(modeBloc, (state) => state.panel == OcptOnSetPanel.none);

    final added = (await harness.readShots()).where((shot) => !shotIds.contains(shot.id)).single;
    expect(added.needsCheck, isTrue);
    expect(added.checkReason, OcptShotCheckReason.addedOnSet);
    expect(bloc.state.shotToDesignateId, isNull);
    expect((await harness.readActiveShots())[dayId]!.shotId, shotIds.first);
  });

  test(
    "shoot now hands the new shot over to be designated and keeps the sheet to the view",
    () async {
      final (_, bloc, _, shotIds, _) = await buildLoaded();

      bloc.add(const OcptOnSetNewShotCreatedEvent(isShotNow: true));
      final state = await waitFor<OcptOnSetNewShotState>(
        bloc,
        (state) => state.shotToDesignateId != null,
      );

      expect(shotIds, isNot(contains(state.shotToDesignateId)));
      expect(state.ownCreations.keys, [state.shotToDesignateId]);
    },
  );

  test("the take-over line follows its default and the hand", () async {
    final (modeBloc, bloc, _, _, _) = await buildLoaded();
    final current = modeBloc.state.liveShot!;
    final updated = await harness.projectsManager.shotListService.updateShot(
      database: harness.database,
      shotId: current.id,
      isMos: const Value(true),
    );
    expect(updated.isSuccess, isTrue);
    await modeBloc.reload({OcptOnSetReloadScope.plan});

    bloc.add(const OcptOnSetNewShotTakeOverToggledEvent());
    await waitFor<OcptOnSetNewShotState>(bloc, (state) => state.isTakeOverChosen == false);
    bloc.add(const OcptOnSetNewShotCreatedEvent(isShotNow: false));
    await waitFor<OcptOnSetNewShotState>(bloc, (state) => state.ownCreations.isNotEmpty);

    final added = (await harness.readShots()).firstWhere(
      (shot) => shot.checkReason == OcptShotCheckReason.addedOnSet,
    );
    expect(added.isMos, isFalse);
  });

  test("a shot of another device that arrives is an arrival, one already there is not", () async {
    final (modeBloc, bloc, dayId, _, _) = await buildLoaded();
    expect(bloc.state.arrivals, isEmpty);

    final otherId = await addFromOtherDevice(modeBloc, dayId);
    final state = await waitFor<OcptOnSetNewShotState>(bloc, (state) => state.arrivals.isNotEmpty);

    expect(state.arrivals.single.shotId, otherId);
    expect(state.arrivals.single.deviceId, "device-b");
  });

  test("keeping both stops the alert, and deleting mine removes my shot", () async {
    final (modeBloc, bloc, dayId, _, _) = await buildLoaded();
    bloc.add(const OcptOnSetNewShotCreatedEvent(isShotNow: false));
    await waitFor<OcptOnSetNewShotState>(bloc, (state) => state.ownCreations.isNotEmpty);
    final ownId = bloc.state.ownCreations.keys.single;
    final otherId = await addFromOtherDevice(modeBloc, dayId);
    await waitFor<OcptOnSetNewShotState>(bloc, (state) => state.arrivals.isNotEmpty);

    bloc.add(OcptOnSetNewShotOwnDeletedEvent(ownShotId: ownId, keptShotId: otherId));
    await waitFor<OcptOnSetNewShotState>(bloc, (state) => state.ownCreations.isEmpty);

    final shots = await harness.readShots();
    expect(shots.map((shot) => shot.id), isNot(contains(ownId)));
    expect(shots.map((shot) => shot.id), contains(otherId));

    bloc.add(OcptOnSetNewShotDuplicateKeptEvent(shotId: otherId));
    final kept = await waitFor<OcptOnSetNewShotState>(
      bloc,
      (state) => state.dismissedShotIds.contains(otherId),
    );
    expect(kept.dismissedShotIds, contains(otherId));
  });
}
